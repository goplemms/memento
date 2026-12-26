---
name: orchestrate
description: Drive a feature from a fuzzy goal to a merged, durable result through a lean loop — brief the goal, converge on an MVP contract, build in user-testable milestones, commit and open a draft PR as you go, merge on the user's word, graduate the record, and archive. The kit's top-level workflow; composes discussion-to-plan, implement, and land. Use when starting or driving a feature end-to-end.
when_to_use: Driving a feature start to finish; the user asks to plan and build something end-to-end, or to run the full memento loop.
---

# Orchestrate

A short checklist. The detail lives in the skills it names; read them only
when a step needs more than this.

## Before you start

- Workspace: `${CLAUDE_PLUGIN_ROOT}/bin/workspace-root.sh` says where feature
  workspaces live. If one exists for this feature, resume from its
  `PROGRESS.md`. Otherwise run `${CLAUDE_PLUGIN_ROOT}/bin/new-feature.sh <name>`.

## The loop

1. **Brief.** Restate the goal in one sentence. Confirm the repo.
2. **Plan.** Write `plan.md` (`memento:discussion-to-plan` when the idea is
   fuzzy): goal, rigor level (quick, internal, production), non-scope, and
   milestones, each with a user-testable gate (web → page or button, CLI →
   command and output, lib → a runner).
3. **Build a milestone** with `memento:implement`. Keep `PROGRESS.md`'s current
   block up to date.
4. **Review.** implement's fresh reviewer runs on every milestone; add its row
   to the Review ledger (or `skipped: <why>` for a purely mechanical change).
   `hooks/review-gate.sh` refuses `git commit` until the row exists.
   At rigor `production`, also run `/code-review high` (and `/security-review`
   when the change touches input, auth or stored data). Run `memento:challenge`
   only when the user asks or the stakes clearly call for it.
5. **Commit and push.** When tests are green and the review row is in, commit
   by name to the feature branch, push, and open or update a **draft** PR
   (`memento:ship`). No approval card for this: a branch commit and a draft PR
   are easy to undo. Mark the milestone `done` in `PROGRESS.md` with the
   commit as its last-green sha, and tell the user in one line what landed.
6. **Corrections and decisions.** A tweak or extra ask goes on `PROGRESS.md`'s
   Queue; finish the step in hand, then work the queue. A change of goal is the
   user's call: ask it on a decision card (with a TL;DR block in text-only
   sessions) and record it in `decisions.md` if the feature keeps one. A
   domain judgment (an accounting rule, a business rule) goes to the user
   through `memento:domain-decisions`.
7. **Repeat** until the plan is done. If the session must stop first, write
   the pickup with `memento:handoff-prompt`.
8. **Merge only on the user's word.** Ask once, on a decision card where the
   session has one, when the PR is green. Add the ask to the pinned "On you"
   list (`${CLAUDE_PLUGIN_ROOT}/bin/on-you.sh add`) and tick it once the user
   answers, so an unanswered ask outlives its thread. Never merge on a card's
   recommendation alone.
9. **Land.** `memento:land`: reflect, graduate the record, archive.

## Graduation (agent proposes, user confirms)

- Commit body: the default home.
- Lasting design decision: the repo's architecture or decision doc.
- User-facing change: README or guides.
- Spike: nothing.
- Improved a kit asset: upstream to memento (`memento:workflow-sync`).

## Doc refresh

After a commit that changes a public API, storage layout, data model, config
surface, or a workflow the docs describe, fire a background agent to fix only
the doc passages (diagrams included) that the change made wrong. Don't block on it.

## Why it is this short

Rules written only in skill prose were skipped (December 2026 usage review,
ADR-0004): no session invoked a kit skill by name, the plan red-team and the
default commit-gate challenge never ran, and a per-commit approval card
stranded finished work while every card was answered with the recommended
option. What ran was the always-loaded rules and the hook-enforced reviewer,
so this checklist keeps those and drops the rest.
