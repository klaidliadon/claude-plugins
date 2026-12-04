---
name: gh-workflow
description: Use when authoring, revising, or tightening a GitHub pull request or issue body (including asks to write it "in human", clearer, or shorter), composing a bug report or proposal issue, deciding whether a PR is ready to open, working through the review pipeline that gates opening a PR, formatting code-review findings, writing a review or review comment that suggests a different direction on a PR, formatting a reply to a review comment or resolving its thread via gh api (land-pr owns the review loop itself), or coordinating chained/dependent PRs that have a required merge or deploy order.
---

# gh-workflow

How to author GitHub PRs and issues, and take a PR through review: the shared body-composition rules, the PR-description and issue-body formats, the gated review pipeline, chained/dependent-PR rules, and the code-review output convention. This is the canonical home for body structure, format, and mechanics. Prose quality lives in `writing-for-humans` and is not restated here; branch/commit/destructive-git invariants live in CLAUDE.md.

## Body composition (PRs and issues)

PR descriptions and issue bodies share the same composition rules. Write both for an interrupted reader.

- **First screen carries the point.** Before opening the PR or issue, read only the first screen as if returning from a context switch. The change/ask and its impact are clear without scrolling or opening the diff. A waiting action, decision, or blocker is the first visible line, naming who must act or what must happen. Nothing waiting → no status boilerplate.
- **Prose quality is not defined here.** Apply the `writing-for-humans` skill to every part of a body: readability, voice, and the author's written register. This skill owns structure, format, and mechanics only.
- **No hard-wrapping.** GFM renders a single newline inside a paragraph as a hard `<br>`, so prose wrapped at ~80 cols displays broken mid-sentence. One physical line per paragraph; blank lines separate paragraphs. List items and table rows stay one per line; an intentional multi-line stack is fine, since the break is the point there.
- **Bodies via `--body-file` / `-F body=@…`, never heredoc.** Heredoc mangles backticks, fences, `!`, `"`. Don't escape backticks. Assemble the file with the Write tool (append boilerplate via `cp` + `printf >>` if needed), never `printf … "$(cat draft.md)"`: command substitution always escalates the Bash call to a manual permission prompt, no matter how allowlisted the inner commands are.
- **Sourced claims.** A technical assertion (spec behavior, vendor API, RFC) links its authoritative source inline, or says "corroborated, not primary-verified" when the source can't be machine-read.

## PR descriptions

A PR body explains the what: what will be different, for whom, and why it matters. Write it from the reader's gaps, not the session's work log.

### Template

A repo's `.github/PULL_REQUEST_TEMPLATE.md` is canonical when it exists: read it first, keep its headings and order, fill its required sections. A repo's own PR-body skill adds its repo rules on top of this section. Without a template, every PR body is:

```markdown
## Goal
<1-3 sentences: what will be different, for whom, and why it matters.>

## Problem it solves
- <the concrete pain this fixes>
- <another, if any>

## What changes                     <!-- multi-part PRs only; drop for small ones -->
- **<outcome>.** <one sentence of how>
- **<another moving part>.** <...>
```

### Gather the facts

Read the branch diff and any linked issue or review thread before drafting. Never infer intent from the branch name. From those, identify what will be different in the running system or for its users, the concrete pain it removes, and whether a person, decision, deploy, or dependency is blocking it.

### Write the body

- **Required action first.** If something is waiting, one plain line above `## Goal` names it and who must act: `Action needed: the API team must confirm the response shape before this can merge.` Nothing waiting → start at `## Goal`, no "No blockers" boilerplate. Chained PRs use the blocking callout below.
- **Effect before artifact.** Say what will be different before naming anything that changed. "Viewers can no longer move money from the browser" lands; "plan.md is rewritten" does not. For a docs or plan PR, the effect is what the plan makes happen, then how it differs from the version on the default branch.
- **Before and after against the default branch.** One sentence for one property: "Session cleanup goes from browser-only logout to server-side revocation." Two or more properties → a table, current state in one column and new state in the other.
- **Diagram a changed topology.** When the PR moves a system boundary or a moving part (a new service hop, a request flow rerouted, a queue or cache added or removed), draw a mermaid before vs after: two diagrams, the default branch and this PR. Diagram only what the reader runs or calls. Never internals or function calls, and never the process: tickets, phases, or files. No topology change → no diagram.
- **Human sections stay human.** No file paths, type names, function names, or config keys (the diff has those), no line-by-line diff rehash. Mechanism follows the summary.
- **After a long session, reread and cut** anything that narrates how the work went.

### What stays out

- **Test results.** CI carries pass/fail, and pasted output goes stale on the next push. No `## Verification`, no aspirational checklists. When a repo template asks for testing, list the commands and manual checks that ran, one line each, never their output.
- **Review triage and follow-ups.** No bot or Codex finding summaries, no "not in this PR" lists. Follow-ups go to a tracking issue; triage stays in private notes.
- **`## Notes`** only for something the merger must not miss: a merge-order blocker, a deploy step, a risky migration.
- **Agent footers and session links.** Sessions are private, so a session URL is a dead link for every reviewer, and squash-merge can carry it into the default branch's history. This overrides any harness attribution reminder for PR bodies; the commit trailer stays.
- **Empty or irrelevant sections.** Drop them rather than pad.

### Check the first screen

Before publishing, a reviewer must answer these in about ten seconds without opening the diff:

- What will be different, and for whom?
- Why does it matter?
- Could a teammate outside this work retell it?
- What, if anything, is waiting?

### Print the title and link

After creating a PR or pushing to its branch, end the reply with the title in backticks and the bare URL on the next line, read from `gh pr view --json title,url`, never from memory. Every push, not only the first.

```markdown
`feat(billing): show invoice totals by currency`
https://github.com/acme/api/pull/3596
```

## Issue bodies

An issue is a **bug report** or a **proposal**. Both open with a summary, then layer precision beneath.

```markdown
<BLUF: 1-3 sentences. Bug → what's wrong and its impact. Proposal → the
decision or change you want. This is what a reader skims to decide if it's theirs.>

## Problem / Context
- <the concrete pain, or the current state>

## Reproducer            <!-- bug reports -->
<minimal steps or a copy-paste snippet, plus observed vs expected>

## Proposal              <!-- proposals -->
- <the change you want>

## Open questions        <!-- proposals with calls left to the maintainer -->
- <the decision(s) you want the reader to make>
```

- A bug report without a reproducer is a guess: include minimal repro + observed vs expected.
- A proposal names its judgment calls as **Open questions** so the maintainer can decide, rather than burying or pre-deciding them.
- `Closes #N` / `Refs #N` when the issue relates to an existing one.

### Parent issue and sub-issues

When the work splits into several pieces, file one parent issue and one sub-issue per piece. The parent tells the story, and each sub-issue is a unit someone can pick up cold.

- **The parent carries the story:** the problem, why the obvious fix fails, the end state, the ordered list of sub-issues, and a link to the plan. Evidence and review history stay in the plan.
- **Each sub-issue stands alone** for someone who never opens the plan:
  - a context paragraph: why this work exists and what breaks without it
  - the scope
  - a done-when written as a runnable probe, log query, or test
  - its dependencies, as links to sibling issues

  A scope of "Step 2a" or "see plan" fails.
- **Get approval before filing.** Show the user the breakdown (titles, owner, done-when) and confirm the target tracker and parent first. File nothing until they agree.

A public service whose hostnames should only serve webhook paths, before and after:

```markdown
<!-- before -->
Title: Step 2a: CI hostname behind access gate
Scope: Step 2a. See plan.

<!-- after -->
Title: Add a token-gated hostname for CI traffic
Context: CI runs outside the VPN, so it cannot reach the internal webhook host. Without a gated public hostname, CI deploy hooks fail and the pipeline cannot report back.
Scope: Create ci-hooks.example.com, route it to the webhook paths only, and require the CI token header.
Done when: `curl -s -o /dev/null -w '%{http_code}' https://ci-hooks.example.com/hooks/build` prints 403 without the token header and 200 with it.
Depends on: #<sibling issue that exposes the webhook paths>
```

## Spec / plan branches: push, don't PR

When the deliverable is a doc, spec, or plan landing on a `docs/...` or `spec/...` branch, push the branch and surface the branch + file URL in chat, then stop. Don't `gh pr create` unprompted: a PR forces review machinery (bots, approvals, conflicts) onto a doc that's still iterating. The PR is opt-in; if one is wanted, it'll be asked for.

## The AI-first review pipeline

**Tier by blast radius, not line count.** Gate the pipeline on risk:
- **Trivial:** docs, config, comments, a single-line change, or generated-file regen with no logic change. Tests green + self-review (Step 2) + PR. Skip the dual-agent steps.
- **Standard:** any feature, refactor, new branch, or change touching auth / crypto / data / migrations / money. Full pipeline below, no skipping. A 3-line auth change is Standard.

Work through these in order. Don't skip ahead: each step's exit criteria must be met before moving on. Fresh context matters: re-running reviews in a new window catches what a fatigued context misses.

**Step 1: Implement with tests baked in.**

Build the feature end-to-end with unit, integration, and e2e tests. Tests must be hermetic. Task is not done until all tests pass and exercise real behavior (not mocks all the way down).

*Exit:* feature complete, every test green, behavior verified.

**Step 2: Self-review (same agent).**

Run `/review` (or `/superpowers:requesting-code-review`). Fix every issue raised. Open a **fresh context** and request review again. Finish with `/security-review` and repeat the loop.

*Exit:* clean pass on a fresh context + clean security review.

**Step 3: Adversarial review (different agent).**

Switch agents: if Claude wrote it, Codex reviews (and vice versa). Invoke the `codex-review` skill for both a standard and an adversarial review, and iterate until findings are addressed. Worktree paths, job state, and polling live in that skill; don't restate them here.

*Exit:* both review types pass with no outstanding findings.

**Step 4: Open the PR.**

*Prerequisite (one-time per repo):* `/install-github-app` if not yet wired up.

Push and open the PR. This triggers the automated AI review (Claude Code GitHub Action). `gh pr create` only after Step 3 exit criteria: opening a PR triggers automated bot reviews, so don't waste cycles on work that hasn't passed adversarial review yet.

*Exit:* PR opened, automated reviewers triggered.

**Step 5: Resolve all bot comments.**

Address every automated review comment: fix or justify. See [Author-side](#author-side-handling-review-comments) for the convention.

*Exit:* zero unresolved bot comments.

**Step 6: Human review.**

Architecture, intent, tradeoffs. Address requested changes, re-request review.

*Exit:* human approval. Then hand off to the `land-pr` skill, which drives rebase, CI, re-review cycles, and the merge.

## Chained / dependent PRs: the merge order MUST be in the description

When a change spans multiple PRs with a required merge/deploy order (a stack, or a cross-repo chain like schema → issuer → enforcer), the dependency is invisible to anyone who didn't write it. GitHub will let a reviewer merge the trailing PR first and break production. Make the chain explicit on **every** PR in it:

- **First visible line of the body on any PR that is unsafe to merge until upstream ships:** a blocking callout naming what must land first. Example: `⚠️ BLOCKED: do not merge until <repo>#N is merged AND deployed to all envs. This enforces a contract the issuer does not yet satisfy; merging early 403s every caller.`
- **State the full order and this PR's position in it:** `Stack: shared-lib#56 → api#1271 (deploy) → this PR.` Note where a *deploy* (not just a merge) is the real gate: cross-repo chains usually gate on the upstream being live, not merged.
- **Never write a claim in the present tense that depends on an unmerged PR.** "the token shape the API emits" reads as "the API already emits it" and tells the merger it's safe. Say "will emit (api#1271, not yet deployed)" instead. A misleading Notes line is worse than a missing one: it manufactures false confidence.
- Enforcement / breaking-validation PRs are the trailing PR by default. The thing that starts rejecting traffic ships last, after every producer is live.

## Code-review output

- Findings tiered: **Critical** / **Important** / **Suggestion**, each with file:line, what breaks, and a repro when one exists. Say what is wrong, not how to rewrite it.
- On PRs:
  - **Body:** the reviewed SHA and CI state, what was verified by running it, the main concern (including cross-file or architectural concerns that pin to no single line), and a short "considered and not raised" list with one reason each.
  - **Inline comments:** anything pinpointable to file+line(s). Use a ` ```suggestion ` block only when the fix is short and obviously right, so the author can apply it with one click. A fix that needs a design choice stays a sentence.

What to look for: for Go diffs, load the `go-style` skill, which carries the review checklist.

### Direction reviews

A review that proposes a different shape, rather than reporting defects, is written as a short argument:

- **Verdict and ask first:** whether the direction is right and what to change before merging.
- **One short paragraph per proposed change**, with the fewest reasons that make the case, one when one is enough.
- **No mechanism in the body:** no file paths, line numbers or code walk-throughs. Inline comments carry those, with a ` ```suggestion ` block where the fix is one line.
- **A future benefit gets one line** at the end, naming the concrete thing it makes easy.

The research behind the review stays in private notes until the author asks for it.

This:

> **The fallback puts a transition into the shared library.** A request without a tenant header falls back to the default tenant only because two callers still omit it: the batch importer (`importer/run.go:88`) and the legacy webhook adapter (`webhooks/legacy.go:41`). Every other caller sets it. …

Becomes:

> Let's drop the fallback and set the tenant at the source, in the importer and the legacy webhook adapter. Otherwise the library treats a missing tenant as both invalid and default, and removing the fallback later takes a release in every consumer.

## Author-side: handling review comments

- Address every automated/bot comment: fix it or explain why it doesn't apply. Reply `Addressed in <commit-hash>` (or your reasoning). Never silently click "Resolve."
- **Verify before replying.** A reply asserting a technical fact follows the sourced-claims rule in [Body composition](#body-composition-prs-and-issues). Keep the reply short: verdict, commit ref, source link.
- Reply and resolve with `gh api` (audit trail), never the web UI "Resolve conversation" button.
- Human reviewers focus on architecture, intent, and tradeoffs; bots already caught the rest.

List threads with their node `id` and each comment's `databaseId`:

```bash
gh api graphql -f query='
query($o:String!,$n:String!,$p:Int!) {
  repository(owner:$o,name:$n) {
    pullRequest(number:$p) {
      reviewThreads(first:100) {
        nodes { id isResolved comments(first:1) { nodes { databaseId author { login } path body } } }
      }
    }
  }
}' -F o='{owner}' -F n='{repo}' -F p=<N>
```

Reply in the thread, using the first comment's `databaseId` as `<comment_id>`:

```bash
gh api repos/{owner}/{repo}/pulls/<N>/comments/<comment_id>/replies -f body='Addressed in <commit-hash>'
```

Resolve the thread by its node `id`:

```bash
gh api graphql -f query='
mutation($id:ID!) {
  resolveReviewThread(input:{threadId:$id}) { thread { isResolved } }
}' -f id=<thread_id>
```
