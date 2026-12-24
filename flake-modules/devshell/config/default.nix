{ pkgs, ... }:
{
  imports = [ ./commands.nix ];

  packages = [ pkgs.figlet ];

  motd = ''
    $(figlet -f small dotfiles)

    $(menu)
  '';
}
