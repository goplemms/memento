---
name: land
description: Close out a finished feature — merge it on the user's word, note what in the kit helped or got in the way, graduate the durable record, and archive the workspace. Use when a feature's milestones are all done and it's time to merge and wrap up.
when_to_use: A feature is finished (all milestones green and gates met) and needs merging, reflection, graduation, and archival.
---

# Land

A short checklist for closing a feature.

1. **Check it's done.** Every milestone is green with its gate met, and
   `PROGRESS.md`'s Queue is empty.
2. **Merge on the user's word** through `memento:ship`. The PR description
   leads with a tweet-length (≤280 characters), plain-language summary of what
   the change gets the reader; technical detail goes below it
   (`examples/land.md`).
3. **Reflect in one line.** What in the kit helped, and what got in the way?
   Start from the PR body's `Kit reflection:` line (`memento:ship` step 8).
   Read the Review ledger and Kit gaps too. Each real gap becomes an edit to
   the instruction it names (a kit asset in memento, a repo's CLAUDE.md), or an
   `idea` issue in the repo it belongs to. Leftover work also becomes issues.
4. **Graduate.** Propose where the durable record goes (see
   `memento:orchestrate`'s graduation list) and let the user confirm, on a
   decision card when the session has one.
5. **Close out.** Fill `PROGRESS.md`'s Closeout, then run
   `${CLAUDE_PLUGIN_ROOT}/bin/archive-feature.sh <dir>` (it refuses an
   incomplete Closeout) and `${CLAUDE_PLUGIN_ROOT}/bin/sweep-archive.sh`.

If a repo carries vendored copies of kit skills, run `memento:workflow-sync`
to reconcile them.
