{
  lib,
  pkgs,
  ...
}:

let
  inherit (lib) mkOption types;

  python = import ./environment/python.nix { inherit pkgs; };
  node = import ./environment/node.nix { inherit pkgs; };
  chromium = import ./environment/chromium.nix { inherit pkgs; };
  tools = import ./environment/packages.nix {
    inherit pkgs lib chromium;
    pythonEnv = python.env;
  };

  inlineNames = names: lib.concatMapStringsSep ", " (n: "`${n}`") names;

  instructions =
    builtins.replaceStrings
      [ "@packages@" "@pythonPackages@" "@nodePackages@" ]
      [
        (inlineNames tools.names)
        (inlineNames python.packageNames)
        (inlineNames (lib.attrNames node.packages))
      ]
      (builtins.readFile ./environment/toolset.md);
in
{
  options.mdarocha.llm-agents.environment = {
    path = mkOption {
      type = types.listOf types.package;
      default = tools.list;
      description = "Packages placed on PATH for every configured coding agent.";
    };

    extraPath = mkOption {
      type = types.listOf types.package;
      default = [ ];
      description = "Additional packages appended to `path` on PATH, for per-host additions (`path` itself cannot be extended).";
    };

    env = mkOption {
      type = types.attrsOf types.str;
      default = {
        # Tools that respect $VIRTUAL_ENV (editors, venv-detection, and
        # OMP's own runtime PATH-prepending) pick up the Nix-built env.
        VIRTUAL_ENV = "${python.env}";
        NODE_PATH = "${node.nodePath}";
        CHROME_BIN = "${chromium}/bin/chromium";
        PUPPETEER_EXECUTABLE_PATH = "${chromium}/bin/chromium";
        PUPPETEER_SKIP_DOWNLOAD = "true";
        JS_DEBUG_DAP_SERVER = "${pkgs.vscode-js-debug}/lib/node_modules/js-debug/dist/src/dapDebugServer.js";
        # pyghidra can't locate Ghidra or a JDK by itself, and omp's Ghidra
        # backend downloads Temurin when JAVA_HOME is unset.
        GHIDRA_INSTALL_DIR = "${pkgs.ghidra}/lib/ghidra";
        JAVA_HOME = "${pkgs.openjdk25}/lib/openjdk";
      };
      description = "Environment variables exported alongside `path` for every configured coding agent.";
    };

    instructions = mkOption {
      type = types.str;
      default = instructions;
      description = "Toolset instructions describing `path`'s provisioned binaries and Python packages.";
    };
  };
}
