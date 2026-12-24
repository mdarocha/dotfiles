{ self, inputs, ... }:
{
  perSystem =
    { pkgs, system, ... }:
    {
      checks = {
        formatting = self.formatter.${system}.check self;

        shellcheck =
          let
            inherit (pkgs.lib.fileset) toSource unions;
          in
          pkgs.testers.shellcheck {
            name = "shellcheck";
            src = toSource {
              root = ../.;
              fileset = unions [
                ../install.sh
                ../scripts/lib.sh
                ../scripts/claude-code-web-nix.sh
                ../scripts/nix-daemon.initd
              ];
            };
          };

        homeConfigurations =
          let
            inherit (pkgs.lib) attrValues map;
            paths = map (config: config.activationPackage) (attrValues self.homeConfigurations);
          in
          pkgs.symlinkJoin {
            name = "home-configurations";
            inherit paths;
          };

        neovim = self.homeConfigurations.nixos.config.programs.nixvim.build.test;

        apps =
          let
            inherit (pkgs.lib) attrValues concatMapStringsSep;
            paths = concatMapStringsSep "\n" (app: app.program) (attrValues self.apps.${system});
          in
          pkgs.writeText "apps-check" paths;

        devshell = self.devShells.${system}.default;

        "run-packages" =
          let
            homePath =
              (inputs.home-manager.lib.homeManagerConfiguration {
                extraSpecialArgs = { inherit inputs; };
                pkgs = self.homeConfigurations.wsl.pkgs;
                modules = [
                  inputs.nixvim.homeModules.nixvim
                  ../config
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
                  {
                    mdarocha.llm-agents = {
                      copilot-cli.enable = true;
                      claude-code.enable = true;
                      cursor-agent.enable = true;
                      oh-my-pi.enable = true;
                    };
                  }
                ];
              }).config.home.path;
          in
          pkgs.runCommand "run-packages" { } ''
            export HOME="$TMPDIR/home"
            mkdir -p "$HOME"

            for cmd in git zsh gh copilot claude cursor-agent omp; do
              if [ ! -x "${homePath}/bin/$cmd" ]; then
                echo "missing executable in Home Manager profile: $cmd" >&2
                exit 1
              fi

              "${homePath}/bin/$cmd" --version
            done

            touch "$out"
          '';
      };
    };
}
