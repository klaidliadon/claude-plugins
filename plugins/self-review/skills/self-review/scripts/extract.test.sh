#!/usr/bin/env bash
# Tests for extract.sh and denials.sh against fixture transcripts in a temp dir.
# Run: bash extract.test.sh
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
EXTRACT="$HERE/extract.sh"
DENIALS="$HERE/denials.sh"
T="$(mktemp -d "${TMPDIR:-/tmp}/self-review-test.XXXXXX")"
trap 'rm -rf "$T"' EXIT
export SELF_REVIEW_DIR="$T/sr" SELF_REVIEW_PROJECTS="$T/projects"
PASS=0
FAIL=0

check() {
  local name="$1" want="$2" got="$3"
  if [[ "$want" == "$got" ]]; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1)); printf 'FAIL %s\n  want: %s\n  got:  %s\n' "$name" "$want" "$got"
  fi
}

has() { grep -qF -- "$2" <<<"$1" && echo yes || echo no; }

prompt() { jq -nc --arg ts "$1" --arg t "$2" '{type:"user",timestamp:$ts,origin:{kind:"human"},message:{content:$t}}'; }
denial() { jq -nc --arg ts "$1" --arg t "$2" '{type:"user",timestamp:$ts,message:{content:[{type:"tool_result",content:$t}]}}'; }

mkdir -p "$T/projects/-proj/s1/subagents" "$T/sr"
{
  prompt 2020-01-09T23:59:59.900Z "OLD prompt"
  prompt 2020-01-10T00:00:00.100Z "INSIDE prompt <system-reminder>SECRET reminder</system-reminder>"
  prompt 2020-01-20T00:00:00.000Z "AT-UNTIL prompt"
  prompt 2020-01-21T00:00:00.000Z "AFTER prompt"
  denial 2020-01-12T00:00:00.000Z "PreToolUse:Bash hook error: [x]: Edit, not scripts"
  denial 2020-01-13T00:00:00.000Z "PreToolUse:Bash hook error: [x]: Edit, not scripts"
  denial 2020-01-14T00:00:00.000Z "PreToolUse:Write hook error: [y]: machine room"
  denial 2020-01-05T00:00:00.000Z "PreToolUse:Bash hook error: [x]: BEFORE window"
  denial 2020-01-15T00:00:00.000Z "plain tool output, no denial"
} >"$T/projects/-proj/s1.jsonl"
prompt 2020-01-15T00:00:00.000Z "SUBAGENT prompt" >"$T/projects/-proj/s1/subagents/a.jsonl"

out="$(bash "$EXTRACT" --since 2020-01-10 --until 2020-01-20)"
check "exit ok" 0 "$(bash "$EXTRACT" --since 2020-01-10 --until 2020-01-20 >/dev/null; echo $?)"
check "header" "# window 2020-01-10T00:00:00Z 2020-01-20T00:00:00Z" "$(head -n1 <<<"$out")"
check "session header" "=== -proj s1 ===" "$(sed -n 2p <<<"$out")"
check "before since excluded" no "$(has "$out" "OLD prompt")"
check "inside kept" yes "$(has "$out" "USER: INSIDE prompt")"
check "at until excluded" no "$(has "$out" "AT-UNTIL prompt")"
check "after until excluded" no "$(has "$out" "AFTER prompt")"
check "system-reminder stripped" no "$(has "$out" "SECRET")"
check "subagent skipped" no "$(has "$out" "SUBAGENT prompt")"

printf '%s\n' '{"since":"2019-12-01T00:00:00Z","until":"2019-12-10T00:00:00Z"}' \
  '{"since":"2019-12-10T00:00:00Z","until":"2020-01-10T00:00:00Z"}' >"$T/sr/runs.jsonl"
out="$(bash "$EXTRACT" --until 2020-01-20)"
check "since from last ledger line" "# window 2020-01-10T00:00:00Z 2020-01-20T00:00:00Z" "$(head -n1 <<<"$out")"
check "ledger default keeps inside" yes "$(has "$out" "INSIDE prompt")"

rm "$T/sr/runs.jsonl"
bash "$EXTRACT" --until 2020-01-20 >/dev/null 2>"$T/err"
check "no ledger, no since exits 2" 2 "$(bash "$EXTRACT" --until 2020-01-20 >/dev/null 2>&1; echo $?)"
check "no ledger message" "first run: pass --since" "$(cat "$T/err")"

check "3-day window exits 3" 3 "$(bash "$EXTRACT" --since 2020-01-10 --until 2020-01-13 >/dev/null 2>&1; echo $?)"
check "3-day window with --force exits 0" 0 "$(bash "$EXTRACT" --since 2020-01-10 --until 2020-01-13 --force >/dev/null 2>&1; echo $?)"

dn="$(bash "$DENIALS" --since 2020-01-10 --until 2020-01-20)"
check "denials top is the most frequent" "2 PreToolUse:Bash hook error: [x]: Edit, not scripts" "$(head -n1 <<<"$dn" | sed 's/^ *//')"
check "denials second" "1 PreToolUse:Write hook error: [y]: machine room" "$(sed -n 2p <<<"$dn" | sed 's/^ *//')"
check "denials outside window excluded" no "$(has "$dn" "BEFORE window")"
check "denials line count" 2 "$(wc -l <<<"$dn" | tr -d ' ')"

printf '== %d passed, %d failed ==\n' "$PASS" "$FAIL"
((FAIL == 0)) || exit 1
