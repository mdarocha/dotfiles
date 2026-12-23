{
  config,
  lib,
  ...
}:
let
  cfg = config.mdarocha.llm-agents;
in
{
  imports = [
    ./common
    ./copilot-cli
    ./oh-my-pi
    ./claude-code
    ./cursor-agent
  ];

  options.mdarocha.llm-agents.enabledAgents = lib.mkOption {
    type = lib.types.listOf (
      lib.types.enum [
        "claude"
        "copilot"
        "cursor"
        "omp"
      ]
    );
    default = [ ];
  };

  config.mdarocha = {
    llm-agents = {
      claude-code.enable = lib.mkDefault (lib.elem "claude" cfg.enabledAgents);
      copilot-cli.enable = lib.mkDefault (lib.elem "copilot" cfg.enabledAgents);
      cursor-agent.enable = lib.mkDefault (lib.elem "cursor" cfg.enabledAgents);
      oh-my-pi.enable = lib.mkDefault (lib.elem "omp" cfg.enabledAgents);
    };

    # The toolset is installed only as part of a wrapped agent.
    changelog.packages = lib.optionals (
      (cfg.claude-code.enable && cfg.claude-code.package != null)
      || cfg.copilot-cli.enable
      || cfg.cursor-agent.enable
      || cfg.oh-my-pi.enable
    ) (cfg.environment.path ++ cfg.environment.extraPath);
  };
}
