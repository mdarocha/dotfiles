{
  whatsnew.apply = {
    enable = true;
    target = "home-manager";
    script = ''
      source "$PRJ_ROOT/scripts/lib.sh"

      echo "⚙️  Applying new configuration for $CONFIGURATION..."
      export HOME_MANAGER_BACKUP_EXT="backup"
      nix run --accept-flake-config "$PRJ_ROOT#homeConfigurations.$CONFIGURATION.activationPackage"

      if [ "$CONFIGURATION" != "nixos" ]; then
        echo "🧹 Cleaning up..."
        nix-collect-garbage -d
      fi
    '';
  };
}
