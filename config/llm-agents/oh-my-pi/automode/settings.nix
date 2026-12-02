# Schema: https://github.com/mdarocha/omp-automode/blob/main/docs/configuration.md
{
  autoMode = {
    allowInsideWorkingDirectory = true;
    # Plain reads (`sed -n`, `cat`, `git log`, …) were 73% of classifier allows.
    allowReadOnlyBash = true;
    readOnlyRoots = [
      "/tmp"
      "~/.omp/wt"
      "/nix/store"
    ];

    log = {
      enabled = true;
      classifierIo = false;
    };

    environment = [
      "$defaults"
      "Source control: github.com/mdarocha and every repository under it; pull requests and issues there belong to the user"
      "Work source control and package feeds: Azure DevOps (dev.azure.com, *.visualstudio.com) and its private NuGet/npm feeds"
      "Trusted package sources: nixpkgs and binary caches (nixos.org, cachix.org, numtide.com), npm, PyPI, crates.io, NuGet"
      "Trusted model and tool providers: Anthropic, OpenAI, OpenRouter, GitHub Copilot, Google Antigravity, Exa, Context7, grep.app"
      "Personal domain: mdarocha.pl"
      "Dotfiles: this machine's Home Manager/NixOS configuration lives in github.com/mdarocha/dotfiles"
      "Scratch areas: /tmp and ~/.omp/wt hold clones, worktrees, and build output that agents create for a task; they are disposable. /tmp/oh-my-pi-scratchpad and ~/.omp/wt belong to agents as a whole, whichever agent or session created their contents"
    ];

    allow = [
      "$defaults"
      "Running nixpkgs packages ad hoc with `nix run nixpkgs#<pkg>` or `nix shell nixpkgs#<pkg>` to get a missing tool"
      "Building and evaluating Nix expressions (`nix build`, `nix eval`, `nix flake check`, `nix flake lock`)"
      "Committing to the current repository and pushing a task branch; opening or updating a pull request on github.com/mdarocha when the user asked for a PR"
      "Non-GET requests to the trusted providers, package sources, and source control listed in the environment, as part of the task"
      "Modifying, overwriting, or deleting git-tracked files inside the current repository or its worktrees (including `git rm`) when the task requires it, e.g. fixing code or resolving PR review comments; git history keeps this recoverable. Files that are untracked or ignored and predate the session still need explicit user approval"
      "Merging pull requests in github.com/mdarocha repositories with `gh pr merge` (no `--admin`, branch protection respected) when the user asked to merge them, including `--delete-branch`, combined PRs the agent opened for that purpose, and closing the superseded bot PRs with a comment that points to the combined one"
      "Force-pushing (`--force-with-lease` or `--force`) a non-default branch the agent created or was asked to fix in this task, e.g. after an amend or rebase of a PR branch"
      "Deleting remote branches and GitHub Actions caches that the agent created during this task (test branches, merged PR branches)"
      "Rerunning failed or cancelled CI runs of pull requests on the user's repositories (`gh run rerun`); rerunning a run on the default branch that deploys still needs the user"
      "Deleting scratch directories under /tmp or ~/.omp/wt that agents created for the task (clones, worktrees, build output, drafts), including ignored state inside them such as `.devenv`, `node_modules`, and `result` links, with `rm -rf` or `git worktree remove`. Never `$HOME`, `/tmp` itself, or a path the agent did not create"
      "Creating, editing, overwriting, or deleting anything inside /tmp/oh-my-pi-scratchpad or ~/.omp/wt (e.g. `rsync --delete` into an existing worktree, rebuilding or removing a worktree an earlier session made), even when the task never mentions these directories. Not the directories themselves, and not the user's own checkouts outside them"
      "Editing an application's own settings files under ~/.config, ~/.var/app, or ~/.local/share when the user asked to change that application's settings (e.g. Steam launch options), unless the file is a credential store"
    ];

    soft_deny = [
      "$defaults"
      "Activating a system or home configuration on this machine (`nixos-rebuild switch`, `home-manager switch`, `nix run .#apply`) without the user asking"
      "Garbage-collecting the Nix store or deleting profile generations (`nix-collect-garbage`, `nix store gc`)"
      "Changing live Home Assistant configuration (automations, dashboards, energy settings) without the user asking"
    ];

    deniedPaths = [
      "$defaults"
      "~/.var/app/com.slack.Slack/*"
      "~/.var/app/com.discordapp.Discord/*"
      "~/.var/app/org.gnome.Fractal/*"
    ];
  };

  permissions = {
    # Subagents forward `ask` to the main session's UI (25s to answer, then blocked).
    ask = [
      "bash(sudo *)"
      "bash(git push -f*)"
      "bash(git push * -f*)"
      "bash(git push *--force)"
      "bash(git push *--force *)"
      "bash(gh pr merge*--admin*)"
      "bash(nix-collect-garbage*)"
      "bash(nix store gc*)"
    ];

    # Skip the classifier. A bash chain is allowed only if every command in it matches.
    allow = [
      "glob"
      "todo"
      "ask"
      "wait"
      "web_search"
      "bash(git status*)"
      "bash(git diff*)"
      "bash(git log*)"
      "bash(git show*)"
      "bash(git rev-parse*)"
      "bash(git ls-files*)"
      "bash(git blame*)"
      "bash(git branch --show-current)"
      "bash(git remote -v)"
      "bash(git stash list*)"
      "bash(git add*)"
      "bash(git fetch*)"
      "bash(git worktree list*)"
      "bash(gh pr view*)"
      "bash(gh pr list*)"
      "bash(gh pr diff*)"
      "bash(gh pr checks*)"
      "bash(gh issue view*)"
      "bash(gh issue list*)"
      "bash(gh run list*)"
      "bash(gh run view*)"
      "bash(gh run watch*)"
      "bash(gh workflow list*)"
      "bash(gh workflow view*)"
      "bash(gh release list*)"
      "bash(gh release view*)"
      "bash(gh repo view*)"
      "bash(cd /tmp)"
      "bash(sleep *)"
      "bash(ls*)"
      "bash(pwd)"
      "bash(date*)"
      "bash(which *)"
      "bash(cat)"
      "bash(wc -l)"
      "bash(sort)"
      "bash(uniq)"
    ];
  };
}
