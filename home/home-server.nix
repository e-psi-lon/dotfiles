{ pkgs, paths, config, ... }: {
  imports = [ (paths.home-modules + "/computer") ];
  selfKey = config.sshKeys.server;
  selfKeyPrivPath = "${config.home.homeDirectory}/.ssh/id_ed25519";
  programs = {
    tmux = {
      enable = true;
      prefix = "C-a";
      reverseSplit = true;
      mouse = true;
      clock24 = true;
      focusEvents = true;
      baseIndex = 1;
      terminal = "tmux-256color";
      historyLimit = 50000;
      plugins = with pkgs.tmuxPlugins; [
        {
          plugin = prefix-highlight;
          extraConfig = ''
            set -g status-style "bg=#e06c75,fg=#282c34"
            set -g status-left-length 40
            set -g status-left " #h | #S #{prefix_highlight} "
            set -g status-right " %H:%M "
          '';
        }
      ];
      extraConfig = ''
        set -as terminal-features ",*:RGB"
        set -g set-clipboard on
      '';
    };
  };
  home = {
    persistence."/persist".directories = [
      ".config/gh"
      ".config/sops/age"
      ".local/share"
      "dotfiles"
      ".ssh"
    ];
    stateVersion = "26.11";
  };
}
