{
  pkgs,
  lib,
  config,
  inputs,
  ...
}:

{
  imports = [
    inputs.nix-whatsnew.homeModules.default
    ./git
    ./ghostty
    ./llm-agents
    ./zsh
    ./neovim
  ];

  targets.genericLinux.enable = lib.mkDefault true;

  home.stateVersion = "24.05";

  # NixOS pins nixpkgs itself, and the user registry would override it.
  nix.registry = lib.mkIf config.targets.genericLinux.enable {
    nixpkgs.flake = inputs.nixpkgs;
  };

  whatsnew = {
    enable = true;
    flake = inputs.self;
  };

  systemd.user.sessionVariables = lib.optionalAttrs config.targets.genericLinux.enable {
    # synchronize NIX_PATH with the dotfiles' nixpkgs (for <nixpkgs> angle-bracket lookups)
    NIX_PATH = lib.mkForce "nixpkgs=${inputs.nixpkgs}";
    LD_LIBRARY_PATH = "$HOME/.nix-profile/lib:\${LD_LIBRARY_PATH:-}";
  };

  news.display = "silent";

  xdg.enable = true;
  xdg.mime.enable = true;

  programs.man = {
    enable = lib.mkDefault true;
    generateCaches = lib.mkDefault true;
  };

  home.enableNixpkgsReleaseCheck = false;

  home.packages = [
    pkgs.devenv
    pkgs.cachix
    pkgs.jq
    pkgs.yq
  ];
}
