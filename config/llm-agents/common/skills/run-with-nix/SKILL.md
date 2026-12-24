---
name: run-with-nix
description: Run an unavailable program temporarily with Nix. Use a known nixpkgs package directly; otherwise look up the executable with command-not-found without installing it into a user profile.
---

# Run programs with Nix

Use Nix only after confirming that a required command is unavailable. `nix` is available in this environment. Do not install packages into a user profile.

## Known package

When the nixpkgs package is known, run it directly:

```bash
nix run nixpkgs#jq -- --help
nix run nixpkgs#ripgrep -- -i 'pattern' ./src
nix shell nixpkgs#python3 --command python -c "print('hello')"
```

`nix run` starts the package's configured main program. Use `nix shell … --command` when a specific executable is needed.

## Unknown package

`command-not-found` lists the nixpkgs packages that provide an executable. It always exits with 127, even when it finds a match.

```bash
command-not-found rg
```

A result such as `nix-shell -p ripgrep` maps to `nixpkgs#ripgrep`. Prefer the package whose name matches the command.

If it reports only `command not found`, no indexed package provides the executable. Use the known-package workflow when the package name is clear; do not build an index or run a broad nixpkgs search.

If lookup or evaluation fails, report the error. Do not fall back to a profile installation.
