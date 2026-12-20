{ config, pkgs, ... }: {
  programs = {
    atuin = {
      enable = true;
      enableZshIntegration = true;
      settings = {
        enter_accept = true;
        db_path = "${config.xdg.dataHome}/atuin/history.db";
        key_path = "${config.xdg.dataHome}/atuin/key";
        session_path = "${config.xdg.dataHome}/atuin/session";
        logs.dir = "${config.xdg.stateHome}/atuin/logs";
      };
    };
    oh-my-posh = {
      enable = true;
      enableZshIntegration = true;
      settings = builtins.fromJSON (
        builtins.unsafeDiscardStringContext (
          builtins.readFile (config.paths.resources + "/oh-my-posh/theme.json")
        )
      );
    };
    fzf = {
      enable = true;
      enableZshIntegration = true;
      historyWidget.command = "";
    };
    zoxide = {
      enable = true;
      enableZshIntegration = true;
      options = [
        "--cmd"
        "cd"
      ];
    };
    gh = {
      enable = true;
      extensions = with pkgs; [ gh-contribs ];
    };
  };
  home.sessionVariables.ATUIN_CONFIG_DIR = "${config.xdg.configHome}/atuin";
}
