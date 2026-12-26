# ADR-0004: Cut the rules usage didn't support

- **Status:** Accepted
- **Date:** 2026-12-21
- **Supersedes:** ADR-0002 (red-team before a decision graduates)

## Context

On 2026-12-20 John asked to be talked out of any rule his usage didn't
support. The evidence came from three monthly mining reports, six weekly
pulses, all memento issues and PRs, and every project thread from September to
December 2026:

- **Per-commit approval.** On every one of the 11 decision cards in the
  record, John picked the recommended option. The approval step still stranded
  finished work: the ds-stock-screener CLAUDE.md split was never committed and
  sat only in the shared folder for six weeks, and on 2026-12-20 three threads
  finished their builds and stopped on identical "commit and open a draft PR?"
  cards within six minutes of each other.
- **Review steps written only in prose.** The discussion-to-plan red-team ran
  0 of 2 times and orchestrate's default commit-gate challenge 0 of 3 times,
  three months running. The hook-enforced reviewer ran 3 of 3 and found 7, 12
  and 8 real issues.
- **Ceremony.** No session ever invoked a kit skill by name; the loop ran from
  the always-loaded project instructions. land never ran and every Closeout
  was empty.
- **Weekly pulse.** Five of the last six pulses found nothing new.

## Decision

John chose all four cuts (decision card, 2026-12-21):

1. Commit each green, reviewed milestone to the feature branch and keep a
   draft PR up to date without asking. Merge stays on the user's word.
2. Remove the discussion-to-plan red-team and the default commit-gate
   challenge. `memento:challenge` stays as an on-demand skill.
3. Shrink orchestrate and land to short checklists.
4. Run the skills-mining routine monthly only, with no weekly pulse.

## Alternatives considered

- **Only drop the per-commit approval.** Fixes the stalls but leaves rules on
  the books that never run, which teaches sessions that kit rules are optional.
- **Enforce the red-team and challenge with hooks.** The reviewer already
  catches real defects at a fraction of the cost; adding two more gates would
  add stops without evidence they'd find more.

## Consequences

- Fewer stops: a thread goes from plan to draft PR without waiting on John.
- Merge is now the one step that always waits for him, so it is the step to
  keep visible (the pinned On-you list, memento #36).
- Revisit if a merged change turns out to have a flaw that a plan red-team or
  a challenge would plausibly have caught and the reviewer missed.
