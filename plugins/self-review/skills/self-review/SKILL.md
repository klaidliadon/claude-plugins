---
name: self-review
description: Use when the user asks to review their own Claude Code sessions, runs a self-review, asks "what do I keep asking for", or wants to "review my sessions". Mines the user's transcripts for repeats, corrections and manual asks, then proposes rule, hook and skill fixes. The user picks; nothing is applied unasked.
---

# self-review

A periodic review of the user's own transcripts. It finds where the user had to repeat an instruction, correct Claude or ask by hand for something that should have happened on its own, and proposes fixes. Scripts are in `scripts/` next to this file. `$SELF_REVIEW_DIR` defaults to `~/.claude/self-review`, and `<until>` below is the window's end date.

## 1. Window

Run `extract.sh > $SELF_REVIEW_DIR/<until>/excerpts.txt` (create the directory first), then `denials.sh > $SELF_REVIEW_DIR/<until>/denials.txt`. Both take `--since` and `--until`, as an ISO-8601 UTC time or a date. Since defaults to the last run's end.

- Exit 2: no earlier run exists. Ask the user for a start date.
- Exit 3: the window is under 7 days, too short for themes to recur. Tell the user the length and ask whether to rerun with `--force`.

## 2. Previous run

Read the last line of `$SELF_REVIEW_DIR/runs.jsonl`. For each fix in its `shipped` list, the report must say whether that theme still recurs after the fix date. A theme that keeps coming back means the fix is not working, and that matters more than any new proposal.

## 3. Tag

Split `excerpts.txt` on session boundaries (`=== ` lines) into slices of about 400 lines. Start one haiku Agent per slice, at most 16, in parallel. Each reads its slice and writes one JSON object per line to its own file in `$SELF_REVIEW_DIR/<until>/tags/`:

```json
{"tag":"repeat","session":"<id>","project":"<dir>","quote":"<verbatim>","context":"<one line>","pattern":"<one line, reusable theme>"}
```

Give the taggers the schema and these meanings:

- `repeat`: the user restated an instruction they had given before.
- `correction`: the user fixed something Claude did or assumed wrongly.
- `ask`: the user requested by hand a step that should have been automatic.
- `friction`: tooling or environment got in the way, regardless of what Claude did.

The quote must be copied verbatim from a `USER:` line. Skip prompts that are ordinary new work.

## 4. Verify

Drop every tag whose quote is not found verbatim in `excerpts.txt` (`grep -F`). Report how many were kept out of the total. Haiku invents quotes, and one invented quote can carry a whole theme.

## 5. Cluster

Group the kept tags into themes and count distinct sessions per theme, not tags. Read the quotes of each theme to check it is one theme. A regex or keyword cluster alone merges unrelated complaints.

## 6. Report

Write `$SELF_REVIEW_DIR/<until>/report.md` with:

- A table of proposals ranked by sessions: Theme, Sessions, Target (`CLAUDE.md`, hook, skill or house style), Proposal.
- Friction that no rule can fix, with counts.
- The tool side, from `denials.txt`: which hooks deny most.
- The previous-fix check from step 2.
- What was not done.

Prefer a mechanism over a rule when the rule already exists and is being ignored. Show the report to the user and let them pick. Never apply a fix unasked.

## 7. Ledger

After the user picks, append one line to `$SELF_REVIEW_DIR/runs.jsonl`:

```bash
jq -nc --arg since "$since" --arg until "$until" --arg report "$report" \
  --argjson sessions "$sessions" --argjson prompts "$prompts" --argjson shipped "$shipped" \
  '{since:$since,until:$until,sessions:$sessions,prompts:$prompts,report:$report,shipped:$shipped}' \
  >> "$SELF_REVIEW_DIR/runs.jsonl"
```

`shipped` is a list of `{"theme","fix","date"}`, where `fix` names the commit or change. The `until` is the window's `# window` header value. When a fix ships later in the same session, rewrite that last line with the new entry instead of appending another.
