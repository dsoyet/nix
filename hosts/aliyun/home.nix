{ config, pkgs, lib, ... }:
{
  home.username = "share";
  home.homeDirectory = "/home/share";
  home.stateVersion = "26.05";
  home.packages = with pkgs; [
    git
    go
    rustup
  ];

  xdg.enable = true;
  xdg.configFile."helix/config.toml".text = ''
    theme = "base16_transparent"

    [editor]
    gutters = []
  '';

  programs.git = {
    enable = true;
    settings = {
      user.name = "Lattice Sum";
      user.email = "dsoyet@foxmail.com";
      init.defaultBranch = "main";
    };
  };

  home.activation.createBashState = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.coreutils}/bin/mkdir -p -m 0700 ${lib.escapeShellArg "${config.xdg.stateHome}/bash"}
  '';

  programs.bash = {
    enable = true;
    enableCompletion = true;
    historyFile = "${config.xdg.stateHome}/bash/history";
    historySize = 10000;
    historyFileSize = 100000;
    bashrcExtra = ''
      export RUSTUP_HOME=${lib.escapeShellArg "${config.xdg.dataHome}/rustup"}
      export GOPATH=${lib.escapeShellArg "${config.xdg.dataHome}/go"}
      export CARGO_HOME=${lib.escapeShellArg "${config.xdg.dataHome}/cargo"}
      export PATH="$HOME/.local/bin:$GOPATH/bin:$CARGO_HOME/bin:$PATH"
    '';
    shellAliases = {
      xdg = "lsd --tree --depth 1 -A ${lib.escapeShellArgs [ config.xdg.cacheHome config.xdg.configHome config.xdg.dataHome config.xdg.stateHome ]}";
      lsblk = "lsblk -n -o NAME,SIZE,FSTYPE,MOUNTPOINT";
      ex = "nh os switch -H ";
      grep = "grep --color=auto";
      ll = "lsd -lA";
      ls = "lsd -1A";
      less = "moor";
      tree = "lsd --tree --depth 2 -A";
      htop = "btm -b";
    };
  };

  programs.home-manager.enable = true;
}
