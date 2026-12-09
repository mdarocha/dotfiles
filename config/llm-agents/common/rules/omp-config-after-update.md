---
name: omp-config-after-update
description: "Offer the omp-config skill after updating the llm-agents flake input"
condition:
  - "nix\\s+flake\\s+(?:update|lock)\\b(?![^\\n]*--help)"
scope: ["tool:bash"]
interruptMode: never
---

This updates flake inputs. When `llm-agents` moved and the pinned omp version changed (`git diff flake.lock`, or the `omp-config` skill's `scripts/baseline.sh`), new, renamed or removed omp settings may need attention. Once the update is done, offer to run the `omp-config` skill. Do not start the audit unasked.
