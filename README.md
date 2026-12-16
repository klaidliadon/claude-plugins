# klaidliadon/claude-plugins

Personal Claude Code plugin marketplace.

## Plugins

- **codex-review**: run a Codex code review against a GitHub PR, specific files, or the local working tree.
- **design-proposal**: structure a decision-ready engineering design proposal.
- **fleet**: one manager session runs spec-gated Orca workers, one per PR, with independent review and confirmed cleanup. Slash command: `/fleet:checkpoint` moves the manager to a fresh session.
- **gh-stack**: GitHub-native stacked pull requests via the `gh-stack` CLI extension: create, sync, navigate, and atomically merge PR stacks.
- **gh-workflow**: authoring GitHub PRs and issues, the gated review pipeline, chained-PR merge order, and code-review output.
- **git-cleanup**: audit local branches and worktrees against GitHub PR state, auto-clean safe ones, prompt on the rest, with `--all` sweep across `~/Workspace` and `--dry-run`. Slash command: `/git-cleanup`.
- **go-style**: Go style conventions.
- **gopls-lsp**: Go language server shared across sessions through one `gopls -remote=auto` daemon, instead of one gopls per session. Replaces `gopls-lsp@claude-plugins-official`; disable that one.
- **land-pr**: drive an open GitHub PR until it is actually merged: rebase, green CI, address human and bot reviews, poll, merge. Slash command: `/land-pr`.
- **ridl-lsp**: RIDL language server for `.ridl` schema files.
- **self-review**: periodic review of your own Claude Code transcripts: find repeated asks, corrections and friction, and propose rule, hook and skill fixes.
- **service-skeleton**: Go backend service layout and where new code belongs.
- **subagents**: a tiered subagent chain. A haiku `scout` maps the code, an opus planner writes the plan, an opus `critic` attacks it, sonnet implements the well-specified tasks, and the run stops at a reviewed diff. Slash command: `/subagents:implement`.
- **writing-for-humans**: the house standard for human-facing prose, on two axes: readability and voice.

## Install

In Claude Code:

```
/plugin marketplace add klaidliadon/claude-plugins
/plugin install git-cleanup@klaidliadon
/plugin install ridl-lsp@klaidliadon
/plugin install self-review@klaidliadon
```

Updates: `/plugin marketplace update klaidliadon`.

## Layout

```
.claude-plugin/marketplace.json   # marketplace manifest
plugins/<name>/
  .claude-plugin/plugin.json      # plugin manifest
  commands/<cmd>.md               # slash commands (optional)
  skills/<skill>/SKILL.md         # skills (optional)
```
