---
name: github
description: Work with GitHub repositories, issues, pull requests, attachments, issue and pull request artifacts, reviews, Actions, and stacked PRs. Use for GitHub resources, CI checks, `gh` commands, or requests to create, link, update, sync, or merge a PR stack.
user-invocable: false
---

# GitHub

Prefer a session's structured GitHub tool for supported operations; use `gh` for gaps such as review-thread mutations, releases, and `gh stack`. Use `gh` rather than raw HTTP or browser automation for CLI-supported operations. Read existing state before changing it. A request to create or link PRs authorizes those actions, not a merge; follow the session's permission policy for other remote changes. Do not assume a command will prompt for approval.

Outside the checkout, or for another repository, pass `--repo owner/repo` (`gh stack` takes `GH_REPO=owner/repo` instead). Avoid interactive selectors and editors. `gh <command> --help` is the source for flags not covered here.

## Pull requests and issues

- Honor the repository's worktree/branch convention when checking out a PR; don't replace the user's working tree merely to read it.
- `gh pr diff` takes no path arguments. Read one file with `pr://<N>/diff/<i>`, or filter with `--exclude <glob>` or `--name-only`.
- Sub-issues, dependencies and types have flags: `gh issue create --parent/--blocked-by/--blocking/--type`, `gh issue edit --add-sub-issue/--add-blocked-by`, and `--json parent,subIssues,blockedBy,blocking,issueType`.

### Images and videos

`gh issue create/edit/comment`, `gh pr create/edit/comment/review`, and `gh issue artifact create/edit` take `--attach <file>`, repeatable up to 50. It takes images and videos only; Markdown and HTML documents go up as artifacts.

```bash
gh issue create --title "Login fails" --body 'Screenshot: ![error state](./login.png)' --attach ./login.png
gh issue edit 123 --attach './after.png#Updated login screen'
```

A `![alt](./file)` reference in the body is rewritten to the uploaded URL; otherwise the file is appended, with alt text from `#...` (default: the filename; videos take none). `edit --attach` without a body flag keeps the existing body, one issue or PR at a time. On a partial upload failure the command exits nonzero but may still have created or updated the resource: check before retrying.

### Issue statuses

An issue has its own status, shown in the badge under its title ([public preview](https://github.blog/changelog/2026-11-23-issue-statuses-and-repository-boards-are-in-public-preview/)). When the user talks about moving an issue to "backlog" or "in progress", they mean this status unless they name a project. It is separate from the Status field of GitHub Projects and doesn't need the `project` token scope. `gh issue` has no flag for it in 2.108, and `gh issue status` is unrelated, so use the API:

```bash
gh api -X PATCH repos/OWNER/REPO/issues/123 -f status="In progress"
gh api repos/OWNER/REPO/issues -f title="Bug" -f body="Reproduction" -f status="Todo"
gh api --paginate 'repos/OWNER/REPO/issues?state=open' \
  --jq '.[] | select(.pull_request | not) | "\(.number)\t\(.status.name)\t\(.title)"'
```

- `Draft`, `Backlog` (the default for new issues), `Todo`, `In progress` and `In review` keep the issue open. `Done`, `Not planned` and `Duplicate` close it; `Duplicate` also needs `-F duplicate_issue_id=ID`.
- Issues from before the preview can have a `null` status.
- GitHub changes the status itself: linking a draft PR sets `In progress`, linking an open PR or marking a draft ready sets `In review`, and assigning a user sets `Todo`.
- In issue searches, filter with `status:"in progress"`.

### Artifacts

Markdown and HTML documents can be attached to issues (`gh issue artifact`) and to pull requests (REST API). Read `references/artifacts.md` before creating, reading, or deleting either kind.

### Reviews

Copilot review requests and effort are in `references/reviews.md`. Review threads are handled by `scripts/pr-threads.sh` (see "Getting a PR green").

## Getting a PR green

Green means two things: the latest CI run for the pushed head passes, and every review thread is answered and either resolved or left open with a stated reason. Repeat until neither has open items.

1. Wait for CI: `scripts/ci-wait.sh --pr 123`. Exit 0 all passed; 1 a check failed (the failure excerpt is printed); 2 timeout; 3 no checks appeared; 4 `gh` or the API failed. The default timeout is 1800 s, so give the tool call a longer one or run it in the background. `--fail-fast` returns at the first failure so you can start fixing while other jobs run. A `github` tool `run_watch` also works, but it watches only Actions runs, so checks and statuses from other apps go unseen.
2. On failure, fix the cause, verify locally when that is cheaper than another push, commit, and push.
3. List review threads: `scripts/pr-threads.sh list 123`. It prints unresolved threads (outdated ones too: a push does not answer a thread) and non-empty review summaries; `--all` adds resolved threads. A `pr://123` read shows the comments without thread IDs or resolved state.
4. For each thread, read the full comment, then either fix the code or decide not to change it. Push the fix first, so the reply can cite a commit that exists.
5. Reply with the commit short SHA and what changed, or with the reason for not changing: `scripts/pr-threads.sh reply PRRT_ID "text"`. For text with backticks or `$`, pass `-` and a quoted heredoc.
6. Resolve only threads that have a reply: `scripts/pr-threads.sh resolve PRRT_ID [PRRT_ID...]`. Leave a thread open when the reviewer should decide.
7. A review summary with no thread needs a PR comment, not a thread reply: `gh pr comment 123 --body "..."`.
8. Return to step 1 for the new head.

Bot reviewers, including Copilot, post threads the same way.

To wait for a human review or a merge, use `gh event listen` (Event Streams preview; `gh` prints a hint about it only for accounts that have it). It reports only events after it attaches, so read the PR state once it is listening, and set `--timeout` (exit 8). It does not replace `ci-wait.sh`: it sends one event per check suite.

## Stacked pull requests

Read `references/stacks.md` before creating, linking, retargeting, or merging a stack.

## Actions

`scripts/ci-failures.sh` (in this skill's directory) reports failed jobs: failed steps, error annotations, and a log excerpt around the error. Pass `--pr 123`, a run ID, a run or job URL (a job URL shows only that job), or nothing for the newest failed run on the current branch; `-n` sets the excerpt length. It works as soon as a job finishes, while `gh run view --log*` waits for the whole run.

```bash
gh api --allow-escape-sequences repos/OWNER/REPO/actions/jobs/JOB_ID/logs > job.log  # full log; gh api refuses colored output without the flag
gh api repos/OWNER/REPO/check-runs/JOB_ID/annotations                                # job ID = check run ID
gh api repos/OWNER/REPO/actions/concurrency_groups                                   # add /NAME (URL-encoded) for the holder and the pending run
```

- Concurrency: by default a group holds one pending run, and a newer one cancels it. `queue: max` keeps up to 100 pending; it can't be combined with `cancel-in-progress: true`.
- Lockfile: in a repository with `.github/workflows/actions.lock`, run `gh actions-lock` after changing a `uses:` ref and commit the result (`--verify` checks without writing). A locked workflow needs every dependency listed.
- Cache: PR runs save under `refs/pull/N/merge`, which other branches can't restore. To clear one PR's caches: `gh cache delete --all --ref refs/pull/N/merge --succeed-on-no-caches`. A repository gets 10 GB by default; `gh cache list --sort size_in_bytes` shows what fills it.
- `cache-mode: read|write|write-only|none`, on a workflow or job, limits what it can do with the cache.
- Public repositories with no event policy of their own block `pull_request_target` by default since 2026-12-02.

Use `gh api` for operations missing from native tools and `gh` subcommands; GET and GraphQL queries read state, while POST/PATCH/PUT/DELETE and GraphQL mutations change it. Don't classify every `gh api` call as mutating.
