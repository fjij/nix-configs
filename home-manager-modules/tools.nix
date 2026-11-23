{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.fjij.tools;
in
{
  options.fjij.tools.enable = lib.mkEnableOption "Terminal Tools";

  config = lib.mkIf cfg.enable {
    fjij.git.enable = true;
    fjij.tmux.enable = true;

    home.packages = with pkgs; [
      fish
      ripgrep
      jq
      rsync
      gnupg
      just
      bat
      gum
      gh
      tldr
      zoxide
      fzf
      nethack
      nodejs_22
      curl
      fd # better find
      eza # better ls
      (symlinkJoin {
        # http client
        name = "xh";
        paths = [ xh ];
        nativeBuildInputs = [ makeWrapper ];
        postBuild = "wrapProgram $out/bin/xh --add-flags --verify=${cacert}/etc/ssl/certs/ca-bundle.crt";
      })
      tree
      xan # csv viewer
      zig
      uv
      devbox # flake-free development environment manager
      dnsutils # nslookup
      github-copilot-cli
      kubectl
      kubernetes-helm
      watch
      jwt-cli
    ];

    programs.direnv = {
      enable = true;
      nix-direnv.enable = true; # https://github.com/nix-community/nix-direnv
      enableFishIntegration = true;
      silent = true;
    };

    home.file = {
      ".ssh/rc".source = ../dotfiles/ssh/rc;
      "scripts" = {
        source = ../dotfiles/scripts;
        recursive = true;
      };
    };

    xdg.configFile = {
      fish = {
        source = ../dotfiles/fish;
        recursive = true;
      };
    };
  };
}
