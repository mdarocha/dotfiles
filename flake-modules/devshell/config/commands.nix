{ pkgs, ... }:
let
  changelog = pkgs.writers.writePython3Bin "changelog" {
    libraries = [ pkgs.python3Packages.rich ];
    flakeIgnore = [ "E501" ];
  } (builtins.readFile ./changelog.py);
in
{
  commands = [
    {
      name = "apply";
      help = "Activate the current flake checkout on this machine and show what changed";
      command = ''
        source "$PRJ_ROOT/scripts/lib.sh"

        GENERATION="''${XDG_STATE_HOME:-$HOME/.local/state}/home-manager/gcroots/current-home"

        # Garbage collection below removes the previous generation.
        PREVIOUS="$(mktemp -d)"
        trap 'rm -rf "$PREVIOUS"' EXIT
        if [ -e "$GENERATION/changelog.json" ]; then
          cp "$GENERATION/changelog.json" "$PREVIOUS/"
        fi

        echo "⚙️  Applying new configuration for $CONFIGURATION..."
        export HOME_MANAGER_BACKUP_EXT="backup"
        nix run --accept-flake-config "$PRJ_ROOT#homeConfigurations.$CONFIGURATION.activationPackage"

        if [ "$CONFIGURATION" != "nixos" ]; then
          echo "🧹 Cleaning up..."
          nix-collect-garbage -d
        fi

        # The configuration is already active, so a broken changelog is not a failed apply.
        ${changelog}/bin/changelog "$PREVIOUS/changelog.json" "$GENERATION/changelog.json" \
          || echo "⚠️  Failed to show the changelog." >&2
      '';
    }
  ];
}
