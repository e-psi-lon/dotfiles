{
  services.redis = {
    servers = {
      "epsi-bot-dev" = {
        enable = true;
        port = 6381;
        bind = "127.0.0.1";
        requirePassFile = null; # TODO: Add the sops secret for the password
      };
      "epsi-bot" = {
        enable = true;
        port = 6380;
        bind = "127.0.0.1";
        requirePassFile = null; # TODO: Add the sops secret for the password
      };
    };
  };
}
