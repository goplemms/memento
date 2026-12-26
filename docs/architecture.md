# Architecture

This repo treats each asset type as a simple markdown building block.

## Relationships

- A `persona` shapes how the agent behaves. Personas live in `agents/` and
  propagate as Claude Code subagents (`memento:<name>`).
- A `skill` helps the agent do one focused job well (`skills/`, `memento:<name>`).
- A `workflow` combines skills and personas into a repeatable sequence. It is
  authored AS a skill (a plugin has no separate `workflows/` channel), so
  workflows also live in `skills/` — `orchestrate` and `iterate-on-asset` are
  the two today.
- A `practice-area` provides a small place to test the workflow.
- An `example` shows how to invoke the asset in Claude Code.
- An `eval` records a simple way to check whether the asset was useful.

## Current Shape

The current structure is intentionally small:

- one example skill
- one example workflow
- one example persona
- one small practice area
- one example prompt file
- one sample eval

## Workflow kit

On top of the asset library, memento is the single source of truth for a lean
planning workflow.

### The core loop

Brief goal → back-and-forth to an MVP contract → build in user-testable
milestones → graduate the durable record → archive → GC. Driven by the
`orchestrate` skill, which composes `discussion-to-plan`, `implement`, and
`land`.

### Workflow templates (`templates/workflow/`)

- `plan.md` — north-star goal · rigor level · non-scope · ordered milestones,
  each with an inline user-testable gate.
- `PROGRESS.md` — resume/survival file: status table, current block, queue of
  waiting corrections, kit gaps, review ledger, closeout.
- `decisions.md` (opt-in) — ledger for contested work; supersede, never delete.
- `agents.md` (opt-in) — per-subagent scope for the current milestone.

### Structure scripts (`bin/`)

Three scripts, justified because they automate STRUCTURE (scaffolding,
date-math GC), not judgment. Each resolves the consuming repo via
`git rev-parse --show-toplevel`, so one copy works from any repo's cwd, and
asks `workspace-root.sh` where that repo's workspaces live:
`/mnt/project-files/memento/<repo>/` in a Claude Projects thread (shared by
every thread and kept after the container is gone), `$MEMENTO_WORKSPACE_ROOT/<repo>/`
when set, else `scratchpad/`. See `docs/projects.md`.

- `new-feature.sh <name> [--with-agents] [--with-decisions]` — scaffold.
- `archive-feature.sh <dir>` — date-prefixed move to `<workspace root>/archive/`;
  refuses without a complete Closeout.
- `sweep-archive.sh [--older-than N] [--delete]` — dry-run GC of old archives;
  flags stale active dirs but never auto-deletes them.

### Install layer (`install.sh`)

- `--user` (default): SYMLINK `skills/`, `agents/`, `templates/` into
  `~/.claude` and put scripts on PATH (`~/.local/bin`). Existing targets are
  backed up first (reversible via `--uninstall`); re-runs are idempotent.
  Because the live files are symlinks into memento, editing them IS editing
  memento — commit here, no backport.
- `--vendor <repo>`: COPY version-pinned assets into a repo with a
  `# sourced from memento@<commit>` provenance header. The only path that
  creates forks; for team/CI, not the daily single-machine path.

### Plugin packaging (`.claude-plugin/`)

memento is also a self-hosting Claude Code plugin: `.claude-plugin/plugin.json`
(the plugin manifest) and `.claude-plugin/marketplace.json` (a one-entry
marketplace pointing at this repo root). Installed as a plugin, `skills/` and
`agents/` load namespaced (`memento:<name>`), `bin/` goes on PATH, and scripts
resolve the kit root via `CLAUDE_PLUGIN_ROOT`. A plugin propagates only these
channels (skills, agents, commands, hooks, MCP servers) — there is no
`workflows/` or `personas/` channel, which is why personas live in `agents/`
and workflows are authored as skills. This is also the channel for
cloud sessions, where the `--user` symlinks don't exist: there the environment
setup script installs it (ADR-0001, ADR-0003).

The plugin also ships hooks (`hooks/hooks.json` → `hooks/tldr-context.sh`) that
inject the TL;DR convention and the working rules (`docs/working-rules.md`, such
as queueing mid-task corrections). This is the one behavior the kit needs *outside* a
skill invocation: a decision point can arrive at any moment, including in a
session where no kit skill ever fired, so a skill-scoped instruction would never
be loaded to see it.

The shape is floor-plus-refresh. `SessionStart` (`startup|resume|clear|compact`)
always injects, so every session has it once and compaction re-arms it as the old
copy is dropped. `UserPromptSubmit` injects for ~19% of turns, keeping it near
the decision points that arrive deep in a long session. The sampling is stateless
— it keys off the last hex digit of the per-prompt `prompt_id` UUID, so there is
no counter file to GC and no parsing of Claude Code's internal transcript format.

`hooks/progress-context.sh` runs on `SessionStart` (`resume|compact`) and puts
the active feature's `PROGRESS.md` "Current block", and any queued corrections,
back in context, since
compaction summarizes away exactly the milestone, last green commit and next
step a long orchestrate run needs. It reads at most the two newest workspaces
touched in the last 14 days and emits nothing when there are none.

`hooks/on-you-context.sh` runs on `SessionStart` (`startup|resume|clear|compact`)
and injects the open items of the pinned "On you" list, kept by `bin/on-you.sh`,
with a short rule for adding and ticking them. The list belongs to the project,
not a thread (`/mnt/project-files/memento/on-you.md` in a Claude Project,
`~/.claude/memento/on-you.md` elsewhere), because a resolved thread drops off
the user's waiting view while its ask, such as an unmerged PR, is still open.

`hooks/ship-reminder.sh` runs on `PostToolUse` after a successful call that
opens or merges a pull request, and puts `memento:ship`'s must-do steps in
context at that moment. Sessions kept opening PRs by hand without invoking
ship (memento #65), so the steps ride on the PR event instead of on a skill
call. It only adds context and never blocks; a call it doesn't recognise
costs nothing.

Sampling is load-bearing, not tidiness: injected context is retained per turn
rather than replaced, so an unsampled per-turn hook costs ~235 tokens every turn
and accumulates to ~23,500 by turn 100 — worst in the long sessions it is meant
to help, and it accelerates the compaction it was trying to survive. The floor
plus 19% sampling lands near 4,600 over the same span.

The hook extracts its text from the marked range in `docs/tldr-convention.md`
rather than holding a copy, and exits 0 emitting nothing if anything is missing —
it can never fail a turn. Note this rides the plugin channel only: a `--user`
symlink install links `skills/`, `agents/`, and `templates/`, not hooks, so the
symlink path does not get it.

### Identity guarantee and the shadow landmine

On a single dev machine, `--user` symlinks make the workflow byte-identical
across every repo: each `/orchestrate`, template, and script resolves to the
same canonical memento file. The one thing that silently breaks this is Claude
Code's precedence — a PROJECT-scope `.claude/skills/<name>` shadows the
user-scope copy. `install.sh`, `workflow-init`, and `workflow-sync` scan for
such shadows and warn so identity doesn't rot.

### Reverse-drift capture

The primary fix is structural: symlinks mean improvements land in memento
directly, captured during the `land` reflection. For vendored repos,
`workflow-sync` diffs each kit-sourced asset against canonical and reconciles
bidirectionally (repo-ahead → upstream, kit-ahead → refresh). Run it as part of
graduation / `land` so improvements are captured the moment a feature finishes.

## Future Extension

If this grows beyond Claude Code, keep the core directories the same and add agent-specific notes inside assets or under a future `platforms/` or `adapters/` area. Do not introduce a larger abstraction layer until repeated friction makes it necessary.
