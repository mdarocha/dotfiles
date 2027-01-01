#!/usr/bin/env bash
# shellcheck disable=SC2016 # jq programs must stay unexpanded in single quotes.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ci-failures.sh [-R owner/repo] [-n lines] [--pr <number> | <run-id> | <run-or-job-url>]

For each failed GitHub Actions job (first 5; else cancelled jobs): the failed
steps, error annotations and a log excerpt of up to <lines> lines (default 60)
around the error, preceded by up to 30 other lines that look like errors. Echoed
scripts, env/with blocks, colors and composite action markers are removed. A
finished job's log is available while the rest of its run is still going.
A job URL limits the report to that job.
Without a target, uses the newest failed run on the current branch.
EOF
}

repo=""
lines=60
pr=""
run=""
only_job=""
while (($#)); do
  case $1 in
    -R | --repo)
      repo=$2
      shift 2
      ;;
    -n | --lines)
      lines=$2
      shift 2
      ;;
    --pr)
      pr=$2
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      run=$1
      shift
      ;;
  esac
done

if [[ $run =~ github\.com/([^/]+/[^/]+)/actions/runs/([0-9]+)(/attempts/[0-9]+)?(/job/([0-9]+))? ]]; then
  repo=${BASH_REMATCH[1]}
  run=${BASH_REMATCH[2]}
  only_job=${BASH_REMATCH[5]}
fi
[[ -n $repo ]] || repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)

# After reading a PR, gh tells agents about `gh event listen` on stderr. Keep only errors.
pr_view() {
  gh pr view "$@" 2> >(sed '/^hint: /,/gh event listen --help/d' >&2)
}

# Reads a raw job log on stdin and prints the excerpt.
excerpt() {
  LC_ALL=C awk -v max="$lines" '
    {
      sub(/^\357\273\277/, "")
      sub(/\r$/, "")
      sub(/^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]T[0-9:.]+Z ?/, "")
      gsub(/\033\[[0-9;?]*[ -\/]*[@-~]/, "")
    }
    function errorish(text) {
      return tolower(text) ~ /(^|[^a-z0-9_.\/-])(errors?|fatal|failed|failure|panic|panicked|exception|traceback)([^a-z0-9_.\/-]|$)|command not found|no such file/
    }
    # The body of a "Run" group is the echoed script and its env/with blocks.
    echoed { if ($0 == "##[endgroup]") echoed = 0; next }
    /^(Download action repository |Getting action download info$|Cleaning up orphan processes$)/ { next }
    /^##\[start-action / {
      pending = $0
      sub(/^##\[start-action display=/, "", pending)
      sub(/;id=.*/, "", pending)
      next
    }
    /^##\[end-action / { pending = ""; next }
    $0 == "##[endgroup]" || $0 == "" { next }
    {
      title = sub(/^##\[group\]Run /, "$ ")
      if (title) echoed = 1
      else sub(/^##\[group\]/, "")
      if ($0 == "Post job cleanup." && !cleanup) cleanup = n + 1
      # Only composite steps that printed something get a header.
      if (pending != "") { line[++n] = "-- action step: " pending; pending = "" }
      if (length($0) > 400) $0 = substr($0, 1, 400) " [cut]"
      line[++n] = $0
      if (title) step[n] = 1
    }
    END {
      for (i = 1; i <= n; i++)
        if (line[i] ~ /^##\[error\]/) {
          last = i
          if (!cleanup || i < cleanup) anchor = i
        }
      if (!anchor) anchor = last ? last : (cleanup ? cleanup - 1 : n)

      end = anchor
      for (i = anchor + 1; i <= n && i <= anchor + 5; i++) {
        if (line[i] ~ /^(\$ |-- action step: )/ || line[i] == "Post job cleanup.") break
        end = i
      }

      # Start at the failing step, but keep at least 10 lines.
      start = end - max + 1
      for (s = anchor; s > 0; s--) if (s in step) break
      first = s > 0 ? s : 1
      if (s > 0) {
        if (line[s - 1] ~ /^-- action step: /) s--
        if (end - 9 < s) s = end - 9
        if (s > start) start = s
      }
      if (start < 1) start = 1

      # Other steps are searched only when the failing one names no error.
      from = 1
      for (i = first; i <= anchor; i++)
        if (!(i in step) && line[i] !~ /^##\[error\]/ && errorish(line[i])) { from = first; break }

      for (i = 1; i <= n && shown < 30; i++) {
        if ((i >= start && i <= end) || (i in step) || (line[i] in seen)) continue
        if (line[i] ~ /^##\[error\]/ || (i >= from && i <= anchor && errorish(line[i]))) {
          if (!shown++) print "-- other error lines"
          seen[line[i]] = 1
          print line[i]
        }
      }
      if (shown) print "-- excerpt"
      for (i = start; i <= end; i++) print line[i]
    }'
}

job_report() {
  local job=$1 id log annotations
  id=$(jq -r .id <<<"$job")
  jq -r '"\n== \(.name): \(.conclusion // "still running")"
    + ([.steps[]? | select(.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timed_out")
      | "\(.number) \"\(.name)\""] | if length > 0 then " at step " + join(", ") else "" end),
    "   \(.html_url)"' <<<"$job"
  annotations=$(gh api "repos/$repo/check-runs/$id/annotations" --jq '
    [.[] | select(.annotation_level == "failure")
      | select(.message | test("^Process completed with exit code") | not)
      | "annotation: "
        + (if .path == ".github" then "" else "\(.path):\(.start_line): " end)
        + (.message | gsub("\n"; "\n  "))]
    | unique | .[:20][]')
  [[ -z $annotations ]] || printf '%s\n' "$annotations"
  # A job that never started has no steps and no log.
  [[ $(jq '.steps | length' <<<"$job") != 0 ]] || return 0
  # A cancelled job's log explains nothing unless it hit its time limit.
  [[ -n $only_job || $(jq -r .conclusion <<<"$job") != cancelled || $annotations == *"maximum execution time"* ]] || return 0
  if log=$(gh api --allow-escape-sequences "repos/$repo/actions/jobs/$id/logs" 2>&1); then
    excerpt <<<"$log"
  else
    echo "log unavailable: $(grep -m1 '^gh:' <<<"$log" || echo "gh failed")"
  fi
}

run_report() {
  local id=$1 info jobs failed cancelled
  info=$(gh api "repos/$repo/actions/runs/$id")
  jq -r '"# \(.display_title) (\(.head_branch)) \(.html_url) [\(.conclusion // .status)]"' <<<"$info"
  jobs=$(gh api --paginate "repos/$repo/actions/runs/$id/jobs?per_page=100" --jq '.jobs[]' | jq -s .)

  if [[ -n $only_job ]]; then
    failed=$(jq -c --argjson job "$only_job" '.[] | select(.id == $job)' <<<"$jobs")
    cancelled=""
  else
    failed=$(jq -c '.[] | select(.conclusion == "failure" or .conclusion == "timed_out"
      or (.conclusion == null and any(.steps[]?; .conclusion == "failure")))' <<<"$jobs")
    cancelled=$(jq -c '.[] | select(.conclusion == "cancelled")' <<<"$jobs")
  fi
  # Cancelled jobs are usually fallout from a failure; detail them only without one.
  if [[ -z $failed ]]; then
    failed=$cancelled
  elif [[ -n $cancelled ]]; then
    jq -rs '"also cancelled: " + (map(.name) | join(", "))' <<<"$cancelled"
  fi

  if [[ -z $failed ]]; then
    if [[ $jobs != "[]" ]]; then
      echo "No failed jobs."
      return 0
    fi
    case $(jq -r .conclusion <<<"$info") in
      startup_failure) echo "No jobs started: invalid workflow file, or blocked by Actions policy or the lockfile. The run page has the reason." ;;
      cancelled) echo "Cancelled before any job started: replaced by a newer run in its concurrency group, or cancelled by hand." ;;
      *) echo "No jobs." ;;
    esac
    return 0
  fi

  local shown=0 job
  while IFS= read -r job; do
    if ((shown++ < 5)); then
      job_report "$job"
    else
      jq -r '"not shown: \(.name) \(.html_url)"' <<<"$job"
    fi
  done <<<"$failed"
}

runs=()
if [[ -n $pr ]]; then
  info=$(pr_view "$pr" --repo "$repo" --json headRefOid,statusCheckRollup)
  # Failed (else cancelled) check runs and statuses, as "name<TAB>url".
  checks=$(jq -r '[.statusCheckRollup[] | {name: (.name // .context), url: (.detailsUrl // .targetUrl // ""), result: (.conclusion // .state)}]
    | map(select(.result | IN("FAILURE", "ERROR", "TIMED_OUT", "STARTUP_FAILURE", "ACTION_REQUIRED"))) as $failed
    | (if $failed == [] then map(select(.result == "CANCELLED")) else $failed end)[]
    | [.name, .url] | @tsv' <<<"$info")
  awk -F'\t' 'NF && $2 !~ /\/actions\/runs\// { print "failed check: " $1 " " $2 }' <<<"$checks"
  mapfile -t runs < <(
    {
      sed -n 's#.*/actions/runs/\([0-9]*\).*#\1#p' <<<"$checks"
      # Runs that failed without creating a check run.
      gh api "repos/$repo/actions/runs?head_sha=$(jq -r .headRefOid <<<"$info")&per_page=100" \
        --jq '.workflow_runs[] | select(.conclusion == "failure" or .conclusion == "startup_failure" or .conclusion == "timed_out") | .id'
    } | sort -u
  )
  if ((${#runs[@]} == 0)) && [[ -n $checks ]]; then
    exit 0
  fi
elif [[ -n $run ]]; then
  runs=("$run")
else
  branch=$(git branch --show-current)
  if [[ -n $branch ]]; then
    filter=(--branch "$branch")
  else
    filter=(--commit "$(git rev-parse HEAD)")
  fi
  candidates=$(gh run list --repo "$repo" "${filter[@]}" --limit 20 --json databaseId,status,conclusion \
    --jq '.[] | "\(.databaseId) \(.status) \(.conclusion)"')
  while read -r id status conclusion; do
    [[ -n $id ]] || continue
    if [[ $status != completed ]]; then
      [[ -n $(gh api "repos/$repo/actions/runs/$id/jobs?per_page=100" \
        --jq '.jobs[] | select(.conclusion == "failure" or any(.steps[]?; .conclusion == "failure")) | .id') ]] || continue
    elif [[ $conclusion != @(failure|timed_out|startup_failure) ]]; then
      continue
    fi
    runs=("$id")
    break
  done <<<"$candidates"
fi

if ((${#runs[@]} == 0)); then
  echo "No failed runs found." >&2
  exit 1
fi

for id in "${runs[@]}"; do
  run_report "$id"
done
