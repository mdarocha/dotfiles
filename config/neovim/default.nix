# Home Manager entry point for the Neovim workbench. nixvim builds Neovim from
# the feature modules below; each subdirectory is a nixvim module that owns one
# feature's plugins, packages, keymaps, and Lua. Modules add tools through
# extraPackagesAfter so project direnv tools take precedence on PATH.
{
  config,
  pkgs,
  lib,
  ...
}:

let
  inherit (lib) mkEnableOption mkIf;

  cfg = config.mdarocha.neovim;

  # One Python runtime serves Neovim's provider (core), Molten's kernel
  # (notebook), and the debugpy adapter (debug).
  pythonEnv = pkgs.python3.withPackages (
    ps: with ps; [
      pynvim
      jupyter-client
      ipykernel
      debugpy

      # Molten's optional output renderers (SVG, LaTeX, plots, clipboard).
      cairosvg
      pnglatex
      plotly
      kaleido
      pyperclip
      pillow
    ]
  );
in
{
  options.mdarocha.neovim = {
    enable = mkEnableOption "neovim editor configuration";
  };

  config = mkIf cfg.enable {
    warnings = lib.optional (config.programs.nixvim.version.release == lib.trivial.release) ''
      nixvim and nixpkgs are both on release ${lib.trivial.release}; remove
      `version.enableNixpkgsReleaseCheck = false` from config/neovim/default.nix.
    '';

    programs.nixvim = {
      enable = true;

      # nixpkgs-unstable moves to the next release before nixvim main does,
      # and the nixvim check fails on the resulting version warning.
      version.enableNixpkgsReleaseCheck = false;

      # Import order is the order of each module's Lua in init.lua.
      imports = [
        ./core
        ./theme
        ./snacks
        ./filetree
        ./outline
        ./tabs
        ./statusline
        ./hints
        ./session
        ./treesitter
        ./completion
        ./lsp
        ./copilot
        ./git
        ./notebook
        ./debug
        ./test
      ];

      _module.args = { inherit pythonEnv; };
    };
  };
}
