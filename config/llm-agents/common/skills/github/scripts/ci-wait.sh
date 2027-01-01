#!/usr/bin/env bash
# shellcheck disable=SC2016 # jq programs must stay unexpanded in single quotes.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ci-wait.sh [-R owner/repo] [--pr <number> | --sha <commit>] [options]

Waits until every check run, commit status and Actions run on a commit finishes.
While waiting it only reports runs held by a concurrency group or an approval.
Then prints one line per check and, for failed Actions runs, the ci-failures.sh
excerpt. Default commit: the current branch's PR head, else local HEAD.

Options:
  --timeout <s>   give up after this many seconds (default 1800)
  --interval <s>  seconds between polls (default 30)
  --grace <s>     how long to wait for the first check to appear (default 120)
  --fail-fast     stop at the first failed check, without waiting for the rest
  --no-logs       skip the failure log excerpt

Exit status: 0 all passed, 1 a check failed, 2 timed out, 3 no checks appeared,
4 gh or the GitHub API failed.
EOF
}

repo=""
pr=""
sha=""
timeout=1800
interval=30
grace=120
fail_fast=0
logs=1
while (($#)); do
  case $1 in
    -R | --repo)
      repo=$2
      shift 2
      ;;
    --pr)
      pr=$2
      shift 2
      ;;
    --sha)
      sha=$2
      shift 2
      ;;
    --timeout)
      timeout=$2
      shift 2
      ;;
    --interval)
      interval=$2
      shift 2
      ;;
    --grace)
      grace=$2
      shift 2
      ;;
    --fail-fast)
      fail_fast=1
      shift
      ;;
    --no-logs)
      logs=0
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 64
      ;;
  esac
done

# After reading a PR, gh tells agents about `gh event listen` on stderr. Keep only errors.
pr_view() {
  gh pr view "$@" 2> >(sed '/^hint: /,/gh event listen --help/d' >&2)
}

repo_flag=()
if [[ -n $repo ]]; then
  repo_flag=(--repo "$repo")
else
  repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner) || exit 4
  if [[ -z $sha && -z $pr ]]; then
    pr=$(gh pr view --json number --jq .number 2>/dev/null) || pr=""
  fi
fi

if [[ -z $sha && -n $pr ]]; then
  sha=$(pr_view "$pr" "${repo_flag[@]}" --json headRefOid --jq .headRefOid) || exit 4
  pr_head=$sha
else
  pr=""
  [[ -n $sha ]] || sha=$(gh pr view --json headRefOid --jq .headRefOid 2>/dev/null || git rev-parse HEAD)
fi
# The Actions API matches full SHAs only.
sha=$(gh api "repos/$repo/commits/$sha" --jq .sha) || exit 4

# One row per check: name, status, conclusion, details URL. Rows for whole
# workflow runs have a fifth field, "run": a run has no check run while it waits
# for a concurrency group, or when it fails before starting a job.
snapshot() {
  gh api --paginate "repos/$repo/commits/$sha/check-runs?per_page=100" \
    --jq '.check_runs[] | [.name, .status, (.conclusion // ""), (.details_url // "")] | @tsv' || return
  gh api --paginate "repos/$repo/commits/$sha/status?per_page=100" \
    --jq '.statuses[] | [.context, (if .state == "pending" then "in_progress" else "completed" end), .state, (.target_url // "")] | @tsv' || return
  # Of the finished runs, only the latest per workflow and event counts.
  gh api --paginate "repos/$repo/actions/runs?head_sha=$sha&per_page=100" --jq '.workflow_runs[]' |
    jq -rs '(group_by([.workflow_id, .event]) | map(max_by(.run_number).id)) as $latest
      | .[] | select(.status != "completed" or (.id as $id | $latest | index($id)))
      | ["workflow " + .name, .status, (.conclusion // ""), .html_url, "run"] | @tsv'
}

pending() {
  awk -F'\t' '$2 != "completed"' <<<"$1"
}

failures() {
  awk -F'\t' '$2 == "completed" && $3 !~ /^(success|neutral|skipped)$/' <<<"$1"
}

# Drops workflow run rows whose jobs are already listed as check runs.
visible() {
  awk -F'\t' '
    { id = match($4, /\/actions\/runs\/[0-9]+/) ? substr($4, RSTART, RLENGTH) : "" }
    $5 != "run" { if (id) listed[id] = 1; print; next }
    !(id in listed)' <<<"$1"
}

# Says once why a run that is not executing is held.
declare -A reported
report_held() {
  local status id url group holders
  while IFS=$'\t' read -r status id url; do
    [[ -n $id && -z ${reported[$id]:-} ]] || continue
    reported[$id]=1
    if [[ $status == waiting ]]; then
      echo "Run $id is waiting for a deployment approval: $url"
      continue
    fi
    holders=$(
      gh api --paginate "repos/$repo/actions/concurrency_groups" --jq '.concurrency_groups[].group_url' 2>/dev/null |
        while read -r group; do
          gh api "$group" --jq "select(any(.group_members[]; .run_id == $id and .status == \"pending\"))
            | \"\\(.group_name), held by \" + ([.group_members[] | select(.status == \"in_progress\") | .run_html_url] | join(\" \"))" 2>/dev/null || true
        done
    ) || holders=""
    echo "Run $id is pending behind concurrency group ${holders:-(not listed)}. A newer pending run in the group replaces it unless it sets \`queue: max\`."
  done < <(awk -F'\t' '($2 == "pending" || $2 == "waiting") && match($4, /\/actions\/runs\/[0-9]+/) {
    print $2 "\t" substr($4, RSTART + 14, RLENGTH - 14) "\t" $4 }' <<<"$1")
}

start=$SECONDS
settled=""
rows=""
errors=0
while :; do
  if next=$(snapshot); then
    rows=$next
    errors=0
  elif ((++errors >= 5)); then
    echo "Giving up: 5 polls in a row failed." >&2
    exit 4
  fi
  elapsed=$((SECONDS - start))

  if ((errors == 0)); then
    report_held "$rows"
    if [[ -z $rows ]]; then
      if ((elapsed >= grace)); then
        echo "No checks reported for ${sha:0:7} in $repo after ${grace}s."
        if [[ -n $pr && $(pr_view "$pr" "${repo_flag[@]}" --json mergeable --jq .mergeable) == CONFLICTING ]]; then
          echo "PR $pr has merge conflicts, so pull_request workflows do not run."
        fi
        exit 3
      fi
    elif ((fail_fast)) && [[ -n $(failures "$rows") ]]; then
      break
    elif [[ -z $(pending "$rows") ]]; then
      # Other apps can add checks late, so require two settled polls with the same checks.
      [[ $rows != "$settled" ]] || break
      settled=$rows
    else
      settled=""
    fi
  fi

  if ((elapsed >= timeout)); then
    echo "Timed out after ${timeout}s on ${sha:0:7}. Still running:"
    pending "$rows" | cut -f1,2
    failed=$(failures "$(visible "$rows")")
    [[ -z $failed ]] || printf 'Already failed:\n%s\n' "$(cut -f1,4 <<<"$failed")"
    exit 2
  fi
  sleep "$interval"
done

shown=$(visible "$rows")
failed=$(failures "$shown")

echo "Checks for ${sha:0:7} in $repo:"
{
  printf '%s\n' "$failed"
  awk -F'\t' '!($2 == "completed" && $3 !~ /^(success|neutral|skipped)$/)' <<<"$shown"
} | awk -F'\t' 'NF { printf "%-16s %s\n", ($2 == "completed" ? $3 : $2), $1 }'

if [[ -n $pr ]]; then
  head=$(pr_view "$pr" "${repo_flag[@]}" --json headRefOid --jq .headRefOid) || head=$pr_head
  [[ $head == "$pr_head" ]] || echo "PR $pr head moved to ${head:0:7} while waiting; these results are stale."
fi

if [[ -z $failed ]]; then
  exit 0
fi

awk -F'\t' '$4 !~ /\/actions\/runs\// { print "details: " $1 " " $4 }' <<<"$failed"
if ((logs)); then
  script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
  sed -n 's#.*/actions/runs/\([0-9]*\).*#\1#p' <<<"$failed" | sort -u | while read -r run; do
    "$script_dir/ci-failures.sh" -R "$repo" "$run" || true
  done
fi
exit 1
