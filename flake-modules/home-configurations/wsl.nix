{ pkgs, ... }:

{
  mdarocha.llm-agents.enabledAgents = [
    "claude"
    "omp"
    "cursor"
    "copilot"
  ];
  mdarocha.llm-agents.oh-my-pi.settings.title.icons = "emoji";
  mdarocha.llm-agents.environment.extraPath = [ pkgs.fuse-overlayfs ];
  mdarocha.neovim.enable = true;
}
