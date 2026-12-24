{ inputs, ... }:
{
  perSystem.devshells.default.imports = [
    inputs.nix-whatsnew.devshellModules.default
    ./config
  ];
}
