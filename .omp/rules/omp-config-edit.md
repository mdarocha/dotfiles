---
name: omp-config-edit
description: "Load the omp-config skill when editing the omp settings files"
condition: ["(?m)\\S"]
scope: ["tool:edit", "tool:write", "tool:ast_edit"]
interruptMode: never
repeatMode: once
globs:
  - "**/llm-agents/oh-my-pi/config.nix"
  - "**/.omp/agent/config.yml"
---

You are editing omp's settings: `config.nix` in the dotfiles repo or the live `~/.omp/agent/config.yml`. Load the `omp-config` skill (skip if already loaded this session) and follow it. It covers where each setting belongs, the audit-decision comment block at the bottom of `config.nix` (preserve it; add lines only with the user's consent), and how to ask the user: one setting per question, options described by behaviour.

A plain one-setting change the user dictated needs no audit. Apply it and keep the existing structure.
