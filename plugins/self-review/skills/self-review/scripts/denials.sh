#!/usr/bin/env bash
# Count hook denials in Claude Code transcripts over a time window, with no model.
#   denials.sh [--since T] [--until T]
# Same window rules as extract.sh (no gap check). Prints "count text", most frequent
# first, where text is the first 120 chars of the denial line from "PreToolUse" on.
# Env: SELF_REVIEW_DIR (ledger dir), SELF_REVIEW_PROJECTS (transcripts dir).
set -uo pipefail
command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }
dir="${SELF_REVIEW_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/self-review}"
projects="${SELF_REVIEW_PROJECTS:-$HOME/.claude/projects}"
ledger="$dir/runs.jsonl"
since="" until=""

norm() {
  [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && { echo "${1}T00:00:00Z"; return; }
  echo "$1"
}

while (($#)); do
  case "$1" in
    --since) since="$(norm "${2:-}")"; shift 2 ;;
    --until) until="$(norm "${2:-}")"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 64 ;;
  esac
done

[[ -z $since && -s $ledger ]] && since="$(tail -n1 "$ledger" | jq -r .until)"
[[ -z $since ]] && { echo "first run: pass --since" >&2; exit 2; }
[[ -z $until ]] && until="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

# a day of slack keeps the prefilter safe in any local timezone; BSD find cannot parse a trailing Z
floor="$(jq -nr --arg s "$since" '($s | fromdateiso8601 - 86400) | strftime("%Y-%m-%d")')" || exit 64
find "$projects" -name '*.jsonl' -newermt "$floor" -not -path '*/subagents/*' -print0 |
  while IFS= read -r -d '' f; do
    jq -r --arg since "${since:0:19}" --arg until "${until:0:19}" '
    select(.timestamp != null and .timestamp[0:19] >= $since and .timestamp[0:19] < $until)
    | select(.type == "user" and (.message.content | type) == "array")
    | .message.content[] | select(.type == "tool_result")
    | (.content | if type == "array" then (map(.text? // "") | join("")) else tostring end)
    | select(contains("hook error:"))
    | split("\n")[] | select(contains("PreToolUse"))
    | .[index("PreToolUse"):][0:120]
  ' "$f" 2>/dev/null
  done | sort | uniq -c | sort -rn
