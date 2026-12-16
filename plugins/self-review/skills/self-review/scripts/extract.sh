#!/usr/bin/env bash
# Print the human side of Claude Code sessions in a time window, one block per session.
#   extract.sh [--since T] [--until T] [--force]
# T is ISO-8601 UTC (2026-12-16T05:00:00Z) or a date (2026-12-16). --since defaults to
# the last ledger run's until. Keeps typed prompts, rejected tool calls, interrupts and
# Claude's last reply before each prompt. Drops tool output, reminders and subagents.
# Env: SELF_REVIEW_DIR (ledger dir), SELF_REVIEW_PROJECTS (transcripts dir).
set -uo pipefail
command -v jq >/dev/null || { echo "jq is required" >&2; exit 1; }
dir="${SELF_REVIEW_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/self-review}"
projects="${SELF_REVIEW_PROJECTS:-$HOME/.claude/projects}"
ledger="$dir/runs.jsonl"
since="" until="" force=0

norm() {
  [[ $1 =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] && { echo "${1}T00:00:00Z"; return; }
  echo "$1"
}

while (($#)); do
  case "$1" in
    --since) since="$(norm "${2:-}")"; shift 2 ;;
    --until) until="$(norm "${2:-}")"; shift 2 ;;
    --force) force=1; shift ;;
    *) echo "unknown argument: $1" >&2; exit 64 ;;
  esac
done

[[ -z $since && -s $ledger ]] && since="$(tail -n1 "$ledger" | jq -r .until)"
[[ -z $since ]] && { echo "first run: pass --since" >&2; exit 2; }
[[ -z $until ]] && until="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

days="$(jq -n --arg s "$since" --arg u "$until" '((($u | fromdateiso8601) - ($s | fromdateiso8601)) / 86400) | floor')" || exit 64
if ((days < 7 && !force)); then
  echo "window is $days days (under 7): too short for themes to recur. Pass --force to run anyway." >&2
  exit 3
fi

# a day of slack keeps the prefilter safe in any local timezone; BSD find cannot parse a trailing Z
floor="$(jq -nr --arg s "$since" '($s | fromdateiso8601 - 86400) | strftime("%Y-%m-%d")')" || exit 64
echo "# window $since $until"
find "$projects" -name '*.jsonl' -newermt "$floor" -not -path '*/subagents/*' -print0 |
  while IFS= read -r -d '' f; do
    jq -rs --arg since "$since" --arg until "$until" --arg proj "$(basename "$(dirname "$f")")" --arg sess "$(basename "$f" .jsonl)" '
      def clean: gsub("<system-reminder>[\\s\\S]*?</system-reminder>"; "")
        | gsub("<pasted_content[^>]*>(?<p>[\\s\\S]{0,300})[\\s\\S]*?</pasted_content[^>]*>"; "[paste: \(.p)...]")
        | gsub("<command-message>[\\s\\S]*?</command-message>"; "")
        | gsub("<command-name>(?<n>[^<]*)</command-name>"; "\(.n) ")
        | gsub("<command-args>(?<a>[\\s\\S]*?)</command-args>"; "\(.a)")
        | gsub("<local-command-stdout>[\\s\\S]*?</local-command-stdout>"; "")
        | gsub("\\n{3,}"; "\n\n") | ltrimstr("\n") | rtrimstr("\n");
      def txt: if type == "string" then . else (map(select(.type == "text") | .text) | join("\n")) end;
      # first 19 chars drop fractional seconds, which would sort before a bare "Z"
      ($since[0:19]) as $lo | ($until[0:19]) as $hi
      | [ .[] | select(.timestamp != null and .timestamp[0:19] >= $lo and .timestamp[0:19] < $hi) |
        if .type == "user" and (.origin.kind? == "human") and (.isMeta != true) then
          (.message.content | txt | clean) as $t
          | if ($t | length) > 0 then {k: "USER", t: ($t | .[0:1200])} else empty end
        elif .type == "user" and (.message.content | type) == "array" then
          .message.content[] | select(.type == "tool_result") | (.content | if type == "array" then (map(.text? // "") | join("")) else tostring end) as $c
          | if ($c | test("^The user doesn.t want to proceed")) then {k: "EVENT", t: "[the user rejected a tool call] \($c | capture("said:\\n(?<r>[\\s\\S]*)").r? // "" | .[0:300])"}
            elif ($c | test("Request interrupted by user")) then {k: "EVENT", t: "[the user interrupted]"} else empty end
        elif .type == "user" and ((.message.content | txt) | test("^\\[Request interrupted by user")) then {k: "EVENT", t: "[the user interrupted]"}
        elif .type == "assistant" then
          (.message.content | txt) as $t | if ($t | length) > 0 then {k: "CLAUDE", t: ($t | .[0:500])} else empty end
        else empty end ]
      # keep only the last CLAUDE reply before each USER prompt or EVENT
      | . as $ev | [ range(0; length) as $i | $ev[$i]
          | select(.k != "CLAUDE" or ($i + 1 == ($ev | length)) or ($ev[$i + 1].k != "CLAUDE")) ]
      | select(any(.[]; .k == "USER"))
      | "=== \($proj) \($sess) ===\n" + (map("\(.k): \(.t)") | join("\n\n")) + "\n"
    ' "$f" 2>/dev/null
  done
