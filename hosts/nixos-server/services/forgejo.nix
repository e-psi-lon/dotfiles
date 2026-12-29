{
  config,
  lib,
  pkgs,
  ...
}:
let
  domain = "git.${config.mainDomain}";
  sshPort = 2222;
  localAddress = "${config.services.forgejo.settings.server.HTTP_ADDR}:${toString config.services.forgejo.settings.server.HTTP_PORT}";
  runners = {
    main = {
      uuid = "38666264-3364-3135-3630-653631363136";
      labels = [
        "docker:docker://node:current"
        "ubuntu-latest:docker://ghcr.io/catthehacker/ubuntu:act-22.04"
      ];
      options = null;
    };
    nix = {
      uuid = "66306535-3965-6564-6363-383465616432";
      labels = [ "nix:docker://ghcr.io/catthehacker/ubuntu:act-22.04" ];
      options = "--security-opt unmask=ALL --security-opt seccomp=unconfined";
    };
  };

  unit = name: "forgejo-runner-${name}";
  uidOf = name: toString config.users.users.${unit name}.uid;
  sockOf = name: "/run/user/${uidOf name}/podman/podman.sock";
in
{
  sops.secrets = lib.mapAttrs' (
    name: _:
    lib.nameValuePair "forgejo-runner/${name}/token" { restartUnits = [ "${unit name}.service" ]; }
  ) runners;
  users = {
    users = lib.mapAttrs' (
      name: _:
      lib.nameValuePair (unit name) {
        isSystemUser = true;
        home = "/var/lib/forgejo-runner/${name}";
        group = unit name;
        deterministicSubUidGidRange = true;
        linger = true;
      }
    ) runners;
    groups = lib.mapAttrs' (name: _: lib.nameValuePair (unit name) { }) runners;
  };
  services = {
    openssh = {
      ports = [ sshPort ];
      extraConfig = ''
        Match LocalPort ${toString sshPort}
          AllowUsers ${config.services.forgejo.user}
          AuthenticationMethods publickey
          AllowTcpForwarding no
          AllowAgentForwarding no
          X11Forwarding no
          PermitTTY no
      '';
    };
    forgejo = {
      enable = true;
      database = {
        type = "postgres";
        createDatabase = true;
      };
      lfs.enable = true;

      settings = {
        server = {
          DOMAIN = domain;
          ROOT_URL = "https://${domain}/";
          HTTP_ADDR = "127.0.0.1";
          HTTP_PORT = 3000;
          SSH_PORT = sshPort;
          SSH_DOMAIN = domain;
          DISABLE_SSH = false;
        };
        service.DISABLE_REGISTRATION = true;
        session.COOKIE_SECURE = true;
        actions.ENABLED = true;

        mailer = {
          ENABLED = true;
          PROTOCOL = "smtp+starttls";
          SMTP_ADDR = config.mailing.host;
          SMTP_PORT = config.mailing.port;
          USER = config.mailing.username;
          FROM = "Forgejo <forgejo@${config.mailing.domain}>";
        };
      };

      secrets.mailer.PASSWD = config.sops.secrets."mail/smtp-password".path;
    };
    nginx = {
      upstreams.forgejo.servers."${localAddress}" = { };
      appendHttpConfig = ''
        geo $is_local {
          default 0;
          127.0.0.1 1;
          ::1 1;
        }
      '';
      virtualHosts.${domain} = {
        useACMEHost = config.mainDomain;
        forceSSL = true;
        locations = {
          "/" = {
            proxyPass = "http://forgejo";
            extraConfig = ''
              client_max_body_size 300m;
              proxy_request_buffering off;
            '';
          };
          "^~ /api/actions/" = {
            proxyPass = "http://forgejo";
            extraConfig = ''
              error_page 418 = @forgejo_404;
              if ($is_local = 0) {
                return 418;
              }
            '';
          };
          "@forgejo_404" = {
            proxyPass = "http://forgejo";
            extraConfig = ''
              rewrite ^ /api/nonexistent/ break;
            '';
          };
        };
      };
    };
    forgejo-runner.instances = lib.mapAttrs (name: r: {
      enable = true;
      settings = {
        container = {
          docker_host = "unix://${sockOf name}";
          valid_volumes = [ (sockOf name) ];
        }
        // lib.optionalAttrs (r.options != null) { options = r.options; };
        runner.labels = r.labels;
        server.connections.default = {
          url = "https://${domain}";
          uuid = r.uuid;
        };
      };
      secrets.server.connections.default.token_url =
        config.sops.secrets."forgejo-runner/${name}/token".path;
    }) runners;
  };
  systemd = {
    tmpfiles.rules = lib.mapAttrsToList (
      name: _: "d /var/lib/forgejo-runner/${name} 0750 ${unit name} ${unit name} -"
    ) runners;
    user = {
      sockets.podman.wantedBy = [ "sockets.target" ];
      settings.Manager.DefaultOOMScoreAdjust = 0;
    };
    services =
      lib.mapAttrs' (
        name: _:
        lib.nameValuePair (unit name) {
          after = [
            "forgejo.service"
            "user@${uidOf name}.service"
          ];
          wants = [
            "forgejo.service"
            "user@${uidOf name}.service"
          ];
          environment.DOCKER_HOST = "unix://${sockOf name}";
          serviceConfig = {
            DynamicUser = lib.mkForce false;
            User = unit name;
            SupplementaryGroups = lib.mkForce [ ];
            NoNewPrivileges = true;
            PrivateTmp = true;
            PrivateDevices = true;
            ProtectSystem = "strict";
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectControlGroups = true;
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_INET"
              "AF_INET6"
            ];
            RestrictNamespaces = true;
            LockPersonality = true;
          };
        }
      ) runners
      // lib.mapAttrs' (
        name: _:
        lib.nameValuePair "user@${uidOf name}" {
          overrideStrategy = "asDropin";
          serviceConfig.OOMScoreAdjust = 0;
        }
      ) runners;
  };
  networking = {
    hosts = {
      "127.0.0.1" = [ "git.e-psi-lon.dev" ];
      "::1" = [ "git.e-psi-lon.dev" ];
    };
    firewall.allowedTCPPorts = [ sshPort ];
  };

  environment.systemPackages = [
    (pkgs.writeShellScriptBin "forgejo-admin" ''
      exec sudo -u ${config.services.forgejo.user} env \
        FORGEJO_WORK_DIR=${config.services.forgejo.stateDir} \
        FORGEJO_CUSTOM=${config.services.forgejo.customDir} \
        ${lib.getExe config.services.forgejo.package} "$@"
    '')
  ];
}
