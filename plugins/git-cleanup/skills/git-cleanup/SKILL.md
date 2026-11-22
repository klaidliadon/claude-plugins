---
name: git-cleanup
description: Audit local branches and worktrees against GitHub PR state, auto-clean unambiguously safe branches, prompt on the rest. Conservative, with `--all` sweep across ~/Workspace and `--dry-run`. Use when user types `/git-cleanup` or asks to audit branches, clean up branches or PRs, prune stale branches, check what branches can be deleted, or tidy a repo.
argument-hint: "[--all] [--dry-run]"
---

# git-cleanup

Audit local branches and worktrees against GitHub PR state. Auto-clean the unambiguously safe set. Prompt on the ambiguous set. Never touch the current branch, default branch, branches with open or draft PRs, or worktrees with uncommitted changes.

## Modes

| Invocation | Scope | Destructive? |
|---|---|---|
| `/git-cleanup` | Current repo at `$PWD` | Yes (auto-clean + prompted) |
| `/git-cleanup --all` | Every repo under `~/Workspace/<owner>/<repo>` | Yes (auto-clean + prompted, batched) |
| `/git-cleanup --dry-run` | Audit only, prints plan, exits | No |
| `/git-cleanup --all --dry-run` | Audit sweep across `~/Workspace`, prints plan, exits | No |

Conservative posture only. There is no `--aggressive` flag.

## Helper scripts

Two read-only Node helpers ship in `scripts/` next to this file. Use them instead of hand-writing per-run classification: they do the whole truth table in one call with no permission prompts, because the plugin lives under `~/.claude/plugins/` and the `node <plugins-path>/*` invocation is allowlisted. Both are **read-only** (no deletes, no ref writes, no fetch) so the destructive-git guardrail keeps gating actual removals.

Invoke by absolute path to this skill's `scripts/` dir (call it `SKILL_SCRIPTS`), e.g. `node "$SKILL_SCRIPTS/audit.mjs" …` where `$SKILL_SCRIPTS` is the directory containing this SKILL.md plus `/scripts`.

- **`audit.mjs`**: the whole Classify phase in one pass. Enumerates branches (`git for-each-ref`), worktrees with dirty state and ignored files (`git worktree list --porcelain` + `git status --ignored`), pulls `gh pr list`, applies the truth table and worktree guards below, prints the grouped AUTO/PROMPT/NEVER plan. `--json` for machine output; skips the PR rows if `gh` is unavailable. Does **not** fetch: run `git fetch --prune` first.

  ```
  node "$SKILL_SCRIPTS/audit.mjs" [--repo owner/repo] [--cwd DIR] [--json]
  ```

Everything it wraps (`git *`, `gh *`, `jq *`) is independently allowlisted, so any step can also be run inline. Never reach for `python3`, standalone `VAR=`, `$(…)`, or a heredoc piped into `gh`: all of those escalate to a permission prompt.

## Always-on behavior

Run unconditionally before classification, in this order:

1. `git fetch --prune` (refreshes `[gone]` markers and merge state).
2. `git worktree prune` (clears orphaned `.git/worktrees/<name>` metadata).

In `--dry-run`, run `git fetch --prune` only. Skip `git worktree prune` (it deletes worktree metadata) and all destructive actions.

## Classification

For each local branch, evaluate the rules **top-down** and stop at the first match. Action is one of `AUTO`, `PROMPT`, `NEVER`.

**PR match takes precedence over upstream tracking state.** A merged PR proves the work landed on master regardless of where the local branch's upstream points. A closed-not-merged PR proves the work was abandoned, regardless of whether `[gone]` was set on the upstream.

**"PR match" means:** the cached PR list contains a PR whose `headRefName` equals the local branch name **or**, when the local branch's upstream is `[gone]`, equals the gone-upstream's branch name parsed from `git branch -vv` (e.g., for `[origin/api-gateway-v0-envelope: gone]` the candidate name is `api-gateway-v0-envelope`). Match by local name takes precedence; fall back to upstream name. The reason printed cites the matched name, e.g., `PR #917 closed (was tracking origin/api-gateway-v0-envelope)`.

| # | Condition | Action | Reason printed |
|---|---|---|---|
| 1 | Branch checked out in the audited (`$PWD`) worktree | NEVER | current branch |
| 2 | `main`, `master`, or the resolved default branch | NEVER | default branch |
| 3 | Worktree's `git -C <wt> status --porcelain` returns non-empty | NEVER | uncommitted changes in worktree |
| 4 | PR matches by `headRefName` AND PR state is OPEN or DRAFT | NEVER | PR #N open/draft |
| 5 | PR matches, state MERGED or CLOSED, AND the local tip is neither the PR's `headRefOid` nor an ancestor of it (`git merge-base --is-ancestor`) | PROMPT | PR #N merged/closed, local tip not in PR head |
| 6 | PR matches AND PR state is MERGED | AUTO local; PROMPT remote-delete if `git ls-remote --heads origin <branch>` returns a ref | PR #N merged |
| 7 | PR matches AND PR state is CLOSED (not merged) | PROMPT | PR #N closed |
| 8 | No PR match (neither local name nor gone-upstream name) AND upstream is `[gone]` AND `git rev-list <branch> --not --remotes` is empty | AUTO | upstream gone, no PR |
| 9 | No PR match AND upstream is `[gone]` AND the branch has commits on no remote ref | PROMPT | upstream gone, no PR, N commits on no remote |
| 10 | No PR match AND branch has unpushed commits (ahead of `origin/<this-branch>`) | PROMPT | N unpushed commits |
| 11 | No PR match AND no upstream (never pushed) | PROMPT | no PR, never pushed |
| 12 | No PR match AND upstream tracks a ref that is not `origin/<this-branch>` | PROMPT | no PR, tracks `<ref>` |
| 13 | No PR match AND in sync with or behind `origin/<this-branch>` | PROMPT | no PR, in sync with origin (or the track state, e.g. `[behind 2]`) |

Resolved default branch: the `origin/HEAD` target; if `origin/HEAD` is unset, `origin/main` or `origin/master` when that ref exists; otherwise `git config init.defaultBranch`, else `main`. Row 2 protects `main` and `master` regardless of what resolves.

Row 5 catches a branch name reused for new work after an old PR on that name was merged or closed. A branch force-pushed by a rebase can also land here (its local tip is a pre-rebase state); PROMPT is the intended outcome.

Tie-break: if a branch matches multiple PRs (rare; closed-then-reopened), pick the most recent by `updatedAt`.

Row 6 detail: the remote-delete prompt fires per-branch at the end of the AUTO sweep, batched (see step 8 of the single-repo flow). Probe with `git ls-remote --heads origin <branch>` rather than relying on `git branch -vv` markers, because the local tracking ref may be stale or absent.

### Worktree handling derived from branch classification

After the truth table, two worktree guards run on any branch a worktree holds (NEVER results are left alone):

- Worktree path missing on disk: demote to PROMPT, reason suffixed `; worktree path missing (prunable)`. On confirm, run `git worktree prune` instead of `worktree remove`, then `git branch -D`.
- AUTO with ignored files in the worktree (`git -C <wt> status --ignored --porcelain`, `!!` lines): demote to PROMPT, reason suffixed `; worktree has N ignored paths (...)`, because `git worktree remove --force` deletes ignored files such as gitignored `tmp/` notes. Paths under `node_modules`, `.turbo`, `.next`, `.cache`, `dist`, or `bin` count as regenerable build caches and are not counted. Neither does a `*.local.conf` whose first line is a `# Managed by ... do not edit` marker, such as the per-worktree database overlays a repo's `scripts/worktree-setup.sh` writes; an unmarked `*.local.conf` may hold hand edits and still counts.

Then:

- Branch resolves to AUTO delete (or PROMPT accepted): remove its worktree first (`git worktree remove --force <path>`), then `git branch -D <name>`.
- Worktree points to a NEVER branch: leave it.
- Worktree has detached HEAD or an already-deleted branch: collect into the stale-worktree prompt batch.

### PR query mechanics

- One `gh pr list --state all --limit 1000 --json number,state,headRefName,headRefOid,updatedAt --repo <owner/repo>` per repo. Cache results for the run.
- Do **not** filter by `--author @me`. Match by `headRefName` client-side so co-authored branches are covered.
- If the bulk list returns the full 1000 (truncated), each branch with no match falls back to a per-branch `gh pr list --head <ref> --state all --json number,state,headRefName,headRefOid,updatedAt` query, for the local name and then the gone-upstream name. A failed per-branch query classifies the branch PROMPT (`per-branch PR lookup failed`).
- If `gh` is unavailable or unauthenticated, or there is no `origin` remote to derive `owner/repo` from: skip rows 4-7 (they depend on PR match) and apply rows 1-3 and 8-13. Print one-line notice.

## Single-repo execution flow (`/git-cleanup`)

1. **Preflight.**
   - Verify `$PWD` is a git repo: `git -C "$PWD" rev-parse --is-inside-work-tree`.
   - Capture current branch: `git -C "$PWD" branch --show-current`.
   - Capture default branch: `git -C "$PWD" symbolic-ref refs/remotes/origin/HEAD | sed 's|^refs/remotes/origin/||'`, with the fallbacks under the truth table when `origin/HEAD` is unset.
   - Capture worktree list: `git -C "$PWD" worktree list --porcelain`. Note which branch each worktree holds.
   - Run `git -C "$PWD" worktree prune` (skipped in `--dry-run`).
2. **Refresh state.** `git -C "$PWD" fetch --prune`.
3. **Enumerate + Classify.** Run `node "$SKILL_SCRIPTS/audit.mjs" --cwd "$PWD" --json` (see [Helper scripts](#helper-scripts)). One call enumerates branches, worktrees with dirty state and ignored files, pulls `gh pr list`, applies the truth table and worktree guards, and returns `rows[]` with `action`, `reason`, `worktree` path, and `ignored` paths per branch. Fall back to the inline commands below only if the script is unavailable:
   - `git -C "$PWD" for-each-ref --format='%(refname:short)\t%(upstream:short)\t%(upstream:track)' refs/heads/`.
   - `git -C "$PWD" worktree list --porcelain` (cross-reference worktree paths).
   - `gh pr list --state all --limit 1000 --json number,state,headRefName,headRefOid,updatedAt --repo <owner/repo>` once; cache by `headRefName`.
4. **Bucket the PROMPT set** by reason for step 7: `closed PR` (row 7), `PR head mismatch` (row 5), `unpushed commits` (rows 9-10), `no PR` (rows 11 and 13), `non-origin tracked` (row 12), `worktree guard` (missing path or ignored files), `PR lookup failed`.
5. **Print the plan.** Always, before executing any destructive action:

   ```
   git-cleanup audit: <repo-name>
   ================================
   AUTO   (N): branch-a [reason]  |  branch-b [reason]  |  ...
   PROMPT (N): branch-c [reason]  |  branch-d [reason]  |  ...
   NEVER  (N): branch-e [reason]  |  branch-f [reason]  |  ...
   ```

6. **Execute AUTO set.** For each AUTO branch, in order:
   - If a worktree holds it: `git -C "$PWD" worktree remove --force <worktree-path>`.
   - Then `git -C "$PWD" branch -D <branch>`.
   - Print one status line per action: `[AUTO] deleted <branch> (and worktree at <path>)`.
7. **Walk PROMPT set, one batch per reason bucket.** For each bucket with N items:
   - Print the bucket header and list each branch with its context.
   - For the "unpushed commits" bucket: show the count and the last commit subject per branch.
   - Ask: `<N> <bucket-reason>: delete all? [y/N/i]ndividual`.
   - `y`: delete all in the bucket (worktree-remove first, then `branch -D`).
   - `N`: skip the entire bucket.
   - `i`: fall through to per-branch `[y/N/s]kip` prompts.
8. **Remote-deletion sub-prompt** (only for branches deleted via row 6, merged PR, whose `origin/<branch>` still exists). After the main loop:
   - For each row-6 AUTO branch, probe `git ls-remote --heads origin <branch>`. Collect those that return a non-empty result.
   - Ask: `Push-delete <N> merged remote branches on origin? [y/N/i]`.
   - On confirm: `git -C "$PWD" push origin --delete <branch>` per branch.
   - Hard rail: refuse to push-delete if the target is the default branch (defense in depth on row 2).
9. **Stale-worktree sub-prompt.** Collect worktrees with detached HEAD, missing on-disk paths, or already-deleted branches. Ask: `Prune <N> stale worktree paths? [y/N/i]`. On confirm: `git -C "$PWD" worktree remove --force <path>` for paths that exist; `git -C "$PWD" worktree prune` to clean metadata for missing paths.
10. **Final summary.** Print counts: deleted (AUTO), deleted (PROMPT-confirmed), kept (PROMPT-declined), never-touched, errors.

## Dry-run flow (`/git-cleanup --dry-run`)

Behaves like the single-repo flow with these differences:

- Runs `git fetch --prune` and `gh pr list`. Does not run `git worktree prune`.
- Prints the full plan exactly as in step 5 of the single-repo flow.
- Exits before steps 6-10 with the message:

  ```
  dry-run: nothing changed. Re-run without --dry-run to execute.
  ```

`--dry-run` composes with `--all`.

## Sweep flow (`/git-cleanup --all`)

Walks every directory matching `~/Workspace/<owner>/<repo>` exactly two levels deep.

### Repo discovery

```bash
find ~/Workspace -mindepth 2 -maxdepth 2 -type d
```

For each candidate path:

- Skip if `<path>/.git` does not exist.
- Skip if `<path>/.git` is a file (git submodule checkout).
- Skip `.worktree/` subdirs (handled by their parent repo, never enumerated as a top-level repo).

### Pass 1: silent auto-clean across all repos

For each discovered repo, in sequence:

- Run preflight + fetch + classify + execute the AUTO set silently.
- Print one compact line per repo when done: `<repo>: AUTO <n>, PROMPT <n>, NEVER <n>` or `<repo>: skipped (<reason>)`.
- Collect PROMPT items into a global queue, each tagged with `<repo>: <branch> [reason]`.
- Skip-reasons for the compact line: `fetch failed`, `no origin remote`, `gh unavailable`.

### Pass 2: batch-prompt globally, grouped by reason bucket

After Pass 1 completes for all repos, walk the global PROMPT queue once, grouped by reason bucket (not by repo):

- "Across all repos: <N> closed-PR branches, delete all? [y/N/i]"
- "Across all repos: <N> branches whose tip is not in their PR head, delete? [y/N/i]"
- "Across all repos: <N> branches with unpushed commits, delete? [y/N/i]"
- "Across all repos: <N> branches with no PR, delete? [y/N/i]"
- "Across all repos: <N> non-origin tracked branches, delete? [y/N/i]"
- "Across all repos: <N> branches held by guarded worktrees (missing path or ignored files), delete? [y/N/i]"
- "Across all repos: <N> branches whose PR lookup failed, delete? [y/N/i]"

`i` falls through to per-item prompts in the form `<repo>: <branch> [reason], delete? [y/N/s]kip`.

### Pass 3: remote-deletion batch

After all branch deletions across all repos:

- "Across all repos: push-delete <N> merged remote branches on origin? [y/N/i]"

### Pass 4: stale-worktree batch

- "Across all repos: prune <N> stale worktree paths? [y/N/i]"

### Final summary

Print a table grouped by repo:

```
repo            AUTO   PROMPT-yes   PROMPT-no   NEVER   errors
acme/api        3      2            1           5       0
webrpc          1      0            0           3       0
...
```

## Output style

- Prefix tags: `[AUTO]`, `[PROMPT]`, `[NEVER]`, `[SKIP]`, `[ERROR]`. No emoji.
- Reasons in brackets after branch name, e.g. `feat-x [PR #918 merged, local == remote]`.
- Single-repo audit print: grouped by action.
- Sweep summary: grouped by repo.
- Prompt responses are case-insensitive: `y` / `n` / `i` / `s`.

## Error handling

| Failure | Behavior |
|---|---|
| Not in a git repo (single mode) | Abort with message |
| `gh` not installed or not authenticated | Skip rows 4-7 (they depend on PR match); apply rows 1-3 and 8-13. One-line notice. |
| `git fetch` network failure | Abort (classification depends on fresh state). Single mode: exit. Sweep mode: skip the repo with reason `fetch failed`. |
| Worktree path no longer on disk | Branch demoted to PROMPT by the worktree guard; a detached one goes to the stale-worktree prompt. Not an error. |
| Currently inside a worktree on an otherwise-deletable branch | Mark NEVER. Print: `cd to main repo at <path> and re-run to delete <branch>`. |
| Repo with no `origin` remote | No `owner/repo` to query, so handled as `gh` unavailable: skip rows 4-7. |
| `gh pr list` returns the full 1000 PRs | Per-branch `gh pr list --head <branch>` for unmatched branches; a failed lookup classifies PROMPT. |

## Hard "never do this" rails

1. Never push-delete a remote branch whose target is the repo's default branch.
2. Never act on the branch checked out in the audited `$PWD` worktree. A branch checked out in another clean worktree is eligible; its worktree is removed first (rail 3).
3. Never `git branch -D` before removing the worktree pointing at it.
4. Never act in `--all` sweep without classifying first; no "delete first, ask later".

## Out of scope

The skill does **not**:

- Touch tags or stashes.
- Update `TODO.local.md` or `~/TODO.md`.
- Manage non-`origin` remotes beyond classifying their branches as PROMPT.
- Support fork-based PR workflows (where `origin` is a fork and PRs live on upstream). PR matching will miss; affected branches degrade to the no-PR rows (8-13).
- Descend into submodule checkouts during `--all` sweep.
