{ inputs, ... }:
let
  inherit (inputs)
    nixpkgs
    home-manager
    llm-agents
    nixvim
    ;
  inherit (home-manager.lib) homeManagerConfiguration;

  pkgs = import nixpkgs {
    system = "x86_64-linux";
    config.allowUnfree = true;
    overlays = [
      llm-agents.overlays.shared-nixpkgs
      (import ../../overlays/nixpkgs/default.nix)
    ];
  };

  mkHomeManagerConfiguration =
    additionalConfig:
    homeManagerConfiguration {
      extraSpecialArgs = { inherit inputs; };
      inherit pkgs;

      modules = [
        nixvim.homeModules.nixvim
        ../../config
        (
          { lib, ... }:
          let
            inherit (lib) mkDefault;
          in
          {
            home = {
              username = mkDefault "marek";
              homeDirectory = mkDefault "/home/marek";
            };
          }
        )
        additionalConfig
      ];
    };
in
{
  flake.homeConfigurations = {
    nixos = mkHomeManagerConfiguration ./nixos.nix;
    wsl = mkHomeManagerConfiguration ./wsl.nix;
    codespace = mkHomeManagerConfiguration ./codespace.nix;
    claude = mkHomeManagerConfiguration ./claude.nix;
  };
}
