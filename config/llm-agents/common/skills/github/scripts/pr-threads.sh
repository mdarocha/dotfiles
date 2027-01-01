#!/usr/bin/env bash
# shellcheck disable=SC2016 # GraphQL and jq programs must stay unexpanded in single quotes.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage:
  pr-threads.sh list <pr-number | pr-url> [-R owner/repo] [--all] [--raw]
  pr-threads.sh reply <thread-id> <body | -> [-R owner/repo]
  pr-threads.sh resolve <thread-id>... [-R owner/repo]

list     unresolved review threads (outdated ones included) with their full
         comments, plus non-empty review summaries; --all adds resolved
         threads; --raw keeps the markup that is stripped from bot comments
reply    post a reply in an existing review thread; "-" reads it from stdin
resolve  mark review threads resolved
EOF
}

GRAPHQL_PAGE=100

threads_query='
query($owner:String!, $repo:String!, $pr:Int!, $cursor:String) {
  repository(owner:$owner, name:$repo) {
    pullRequest(number:$pr) {
      reviewThreads(first:100, after:$cursor) {
        pageInfo { hasNextPage endCursor }
        nodes {
          id isResolved isOutdated path line originalLine
          comments(first:100) { totalCount nodes { author { __typename login } body url } }
        }
      }
      reviews(last:100) {
        totalCount
        nodes { author { __typename login } state body url }
      }
    }
  }
}'

reply_mutation='
mutation($thread:ID!, $body:String!) {
  addPullRequestReviewThreadReply(input:{pullRequestReviewThreadId:$thread, body:$body}) {
    comment { url }
  }
}'

resolve_mutation='
mutation($id:ID!) {
  resolveReviewThread(input:{threadId:$id}) { thread { id isResolved } }
}'

list_filter='
# Review bots wrap findings in hidden markers, badges, and collapsed run
# details and agent prompts.
def strip_details:
  gsub("<details>\\s*<summary>(?:(?!</summary>)[\\s\\S])*?(?:Prompt|Analysis chain|Review info|Run configuration|Commits|Files selected|Tools|Autofix|Finishing Touches)(?:(?!</summary>)[\\s\\S])*?</summary>(?:(?!<details)[\\s\\S])*?</details>"; "") as $next
  | if $next == . then . else $next | strip_details end;
# Code fences keep their markup.
def untag:
  split("```")
  | [to_entries[]
      | if .key % 2 == 1 then .value
        else .value
          | gsub("</?(a|summary|details|dl|dd|h6|br|sub|sup|div|blockquote|ol|ul|li|strong|code)(\\s[^>]*)?>"; "")
          | gsub("&nbsp;"; "") | gsub("&apos;"; "\u0027") | gsub("&quot;"; "\"") | gsub("&amp;"; "&")
          | gsub("\n([ \t]*\n)+"; "\n\n")
        end]
  | join("```");
def text:
  (.body | gsub("\r"; "")) as $body
  | if $raw == 1 or .author.__typename != "Bot" then $body
    else $body
      | gsub("<!-- ai-agent-prompt:start -->[\\s\\S]*?<!-- ai-agent-prompt:end -->"; "")
      | gsub("<!--[\\s\\S]*?-->"; "")
      # Badges become their alt text, which carries the severity.
      | gsub("<picture>(?:(?!</picture>)[\\s\\S])*?alt=\"(?<alt>[^\"]*)\"[\\s\\S]*?</picture>"; .alt)
      | gsub("<picture>[\\s\\S]*?</picture>|<img [^>]*>"; "")
      | strip_details | untag | sub("^\\s+"; "") | sub("\\s+$"; "")
    end;
def quoted: text | split("\n")[] | "  | " + .;
def who: "@\(.author.login // "ghost")";

.[0].reviews as $reviews
| ([.[].reviewThreads.nodes[] | select($all == 1 or (.isResolved | not))]) as $threads
| [$reviews.nodes[] | select(.body != "")] as $summaries
| ($summaries[] | "== review \(who) \(.state) \(.url)", quoted),
  (if $reviews.totalCount > $page then "(\($reviews.totalCount) reviews; only the last \($page) read)" else empty end),
  ($threads[]
    | "== thread \(.id) \(if .isResolved then "[resolved]" else "" end)\(if .isOutdated then "[outdated]" else "" end) \(.path // "-"):\(.line // .originalLine // "-")",
      (.comments.nodes[] | "  \(who) \(.url)", quoted),
      (if .comments.totalCount > $page then "  (\(.comments.totalCount) comments; only the first \($page) shown)" else empty end)),
  (if ($threads | length) == 0 then (if $all == 1 then "No review threads." else "No unresolved review threads." end) else empty end)'

repo=""
all=0
raw=0
args=()
while (($#)); do
  case $1 in
    -R | --repo)
      repo=$2
      shift 2
      ;;
    --all)
      all=1
      shift
      ;;
    --raw)
      raw=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      args+=("$1")
      shift
      ;;
  esac
done

list() {
  local pr=${args[1]:?PR number required}
  local slug=$repo cursor=null page
  if [[ $pr =~ github\.com/([^/]+/[^/]+)/pull/([0-9]+) ]]; then
    slug=${BASH_REMATCH[1]}
    pr=${BASH_REMATCH[2]}
  fi
  [[ -n $slug ]] || slug=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
  local threads=()
  while :; do
    page=$(gh api graphql -f query="$threads_query" -f owner="${slug%%/*}" -f repo="${slug#*/}" \
      -F pr="$pr" -F cursor="$cursor")
    threads+=("$(jq -c '.data.repository.pullRequest' <<<"$page")")
    [[ $(jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.hasNextPage' <<<"$page") == true ]] || break
    cursor=$(jq -r '.data.repository.pullRequest.reviewThreads.pageInfo.endCursor' <<<"$page")
  done

  printf '%s\n' "${threads[@]}" |
    jq -rs --argjson all "$all" --argjson raw "$raw" --argjson page "$GRAPHQL_PAGE" "$list_filter"
}

reply() {
  local thread=${args[1]:?thread ID required} body=${args[2]:?reply body required}
  [[ $body != - ]] || body=$(cat)
  gh api graphql -f query="$reply_mutation" -f thread="$thread" -f body="$body" \
    --jq '.data.addPullRequestReviewThreadReply.comment.url'
}

resolve() {
  local id status=0
  for id in "${args[@]:1}"; do
    gh api graphql -f query="$resolve_mutation" -f id="$id" \
      --jq '"\(.data.resolveReviewThread.thread.id) resolved=\(.data.resolveReviewThread.thread.isResolved)"' ||
      status=1
  done
  return "$status"
}

case ${args[0]:-} in
  list) list ;;
  reply) reply ;;
  resolve) resolve ;;
  *)
    usage >&2
    exit 64
    ;;
esac
