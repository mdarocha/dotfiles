{
  config,
  lib,
  pkgs,
  ...
}:

let
  tokenFile = "access-tokens.conf";

  writeToken = pkgs.writeShellApplication {
    name = "nix-github-auth";
    runtimeInputs = [ config.programs.gh.package ];
    text = ''
      # The runtime directory is a tmpfs, so the token reaches neither the disk nor backups.
      token_file="$XDG_RUNTIME_DIR/nix-${tokenFile}"
      rm -f "$token_file"
      ln -sfn "$token_file" "${config.xdg.configHome}/nix/${tokenFile}"

      token=$(gh auth token --hostname github.com)
      umask 077
      echo "access-tokens = github.com=$token" > "$token_file"
    '';
  };
in
{
  options.mdarocha.nix-github-auth.enable = lib.mkEnableOption "Nix fetching from GitHub with gh's token, which avoids the anonymous rate limit";

  config = lib.mkIf config.mdarocha.nix-github-auth.enable {
    # Written directly because `nix.extraOptions` requires `nix.package`, and Nix comes from the host.
    xdg.configFile."nix/nix.conf".text = ''
      !include ${tokenFile}
    '';

    systemd.user = {
      services.nix-github-auth = {
        Unit = {
          Description = "Give Nix the GitHub token from gh";
          # gh reads the token from the keyring, which the graphical login unlocks.
          After = [ "graphical-session.target" ];
        };
        Service = {
          Type = "oneshot";
          ExecStart = lib.getExe writeToken;
        };
        Install.WantedBy = [ "graphical-session.target" ];
      };

      paths.nix-github-auth = {
        Unit.Description = "Watch for gh logins and logouts";
        Path.PathChanged = "${config.xdg.configHome}/gh/hosts.yml";
        Install.WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
