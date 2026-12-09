#!/usr/bin/env bash
# Prints the omp version config.nix was last touched against, the version the
# flake pins now, and the installed one. Run from inside the dotfiles repo.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

CONFIG=config/llm-agents/oh-my-pi/config.nix
LLM_AGENTS_RAW=https://raw.githubusercontent.com/numtide/llm-agents.nix

version_from_lock() {
  local rev
  rev=$(jq -r '.nodes["llm-agents"].locked.rev')
  curl -fsSL "$LLM_AGENTS_RAW/$rev/packages/omp/hashes.json" | jq -r .version
}

base=$(git log -1 --format=%H -- "$CONFIG")

echo "baseline commit: $(git log -1 --format='%h %cs %s' "$base")"
echo "baseline omp:    $(git show "$base:flake.lock" | version_from_lock)"
echo "pinned omp:      $(version_from_lock <flake.lock)"
echo "installed omp:   $(omp --version | sed 's|.*/||')"

if ! git diff --quiet -- "$CONFIG"; then
  echo "note: $CONFIG has uncommitted changes; the baseline is its last commit"
fi
