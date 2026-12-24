{
  config,
  inputs,
  lib,
  pkgs,
  ...
}:
let
  agents = config.mdarocha.llm-agents;
  neovim = config.programs.nixvim;

  # Wrappers in `home.packages` hide the versions of what they run.
  agentPackages =
    lib.optional (
      agents.claude-code.enable && agents.claude-code.package != null
    ) agents.claude-code.package
    ++ lib.optional agents.copilot-cli.enable pkgs.llm-agents.copilot-cli
    ++ lib.optional agents.cursor-agent.enable pkgs.llm-agents.cursor-agent
    ++ lib.optionals agents.oh-my-pi.enable [
      pkgs.llm-agents.omp
      pkgs.yt-dlp
    ];
in
{
  imports = [ inputs.nix-whatsnew.homeModules.default ];

  whatsnew = {
    enable = true;
    flake = inputs.self;

    packages =
      agentPackages
      ++ lib.optionals (agentPackages != [ ]) (agents.environment.path ++ agents.environment.extraPath)
      ++ lib.optionals neovim.enable (
        [ neovim.package ]
        ++ map (plugin: plugin.plugin or plugin) neovim.extraPlugins
        ++ neovim.extraPackagesAfter
      );
  };
}
