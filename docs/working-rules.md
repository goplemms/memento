# Working Rules

## Why

Some habits have to hold in every session, not only while a kit skill is
running. A correction can arrive at any moment, in any repo. These rules come
from instruction snippets John adopted on 2026-10-25, plus the review format
and mutation check from his AGENTS.md of 2026-12-16, adapted so they fit the
kit's loop.

## The injected rules

Everything between the markers is injected by `hooks/tldr-context.sh`, next to
the TL;DR rule: always at session start, and on the same ~19% of turns that
refresh the TL;DR rule. Keep it short, since every injection costs tokens. Edit
it here; there is no second copy.

<!-- inject:start -->
**Corrections queue.** When the user corrects, tweaks, or adds to the work
mid-task, don't drop what you're doing. Acknowledge it, finish the current step,
then take the correction next; in a memento feature, add it to `PROGRESS.md`'s
Queue. Switch at once only when the correction says the current step itself is
wrong, or the user says stop. A question still gets its answer right away. Work
is done when the queue is empty, not when the first item is.

**Mistakes point to a gap.** When the user corrects a mistake of yours, skip the
apology. Name in one line which instruction (a skill, CLAUDE.md, the plan) let
it happen and the fix you'd make to it; in a memento feature, also log it under
`PROGRESS.md`'s Kit gaps, where land's reflection picks it up. If it was a plain
slip with no instruction behind it, say that instead of inventing a gap.
**Mutation check.** Before reporting a code change done, pick 1-2 of its new
tests (prefer the most involved), remove or flip the code they cover, confirm
they fail, restore it, and re-run green. A test that still passes is not
guarding anything: fix it first. Changes to existing tests: keep them minimal
and list them in the summary.

**Results summary.** When a reply finishes a code change (a feature, fix, or
milestone), end it with exactly this, under 200 words, and no other prose:
- Assumptions not covered by the ask, tagged (e.g. Assumed-Format:JSON), or "none"
- Unrequested changes and why, tagged (e.g. Security:Added-Auth), or "none"
- Tests: N passed, N new; existing tests changed: yes/no; mutation check: removed X -> N failed
- New endpoints/functions/classes: name | purpose (15 words max)
- Changed ones: name | what changed (15 words max), changed rows only
- Summary: 50 words max
Quick answers and questions stay short and free-form. A pending decision still
leads with the TL;DR block; the summary goes below it.
<!-- inject:end -->

## Reasoning

**The queue.** A small correction tends to make the model abandon a half-done
step and lose its other open items. Queueing keeps the plan intact. The one
exception is deliberate: a correction that says the current step is wrong must
interrupt, or the model would finish work the user just rejected. In the
orchestrate loop that case is a pivot or adjustment and goes through the ledger
courier; the Queue holds everything smaller. `hooks/progress-context.sh`
re-injects the Queue with the current block after compaction, so queued items
survive a long session.

**The gap.** Apologies don't change the next session; a fixed instruction does.
Naming the gap at the moment of the correction catches it while the cause is
clear, and logging it lets `memento:land` turn it into a kit edit instead of
relying on memory at the end. The post this came from said mistakes *always*
mean an instruction gap; the kit keeps the slip exception so the log stays
honest and doesn't fill with invented causes.

**The mutation check.** Green tests only prove the tests agree with the code
they were written next to. Breaking the code on purpose and watching a test go
red proves the test has teeth, in about a minute. Picking the most involved
new test aims the check where a weak assertion is most likely to hide. It
complements `memento:implement`'s reviewer, which names a wrong version the
suite would miss; this rule actually runs one.

**The results summary.** John's sessions are mostly feature asks and answering
the agent's questions, with little line-by-line review. The summary is shaped
so a review fits in under a minute: the two lines most likely to hide a problem
(assumptions, unrequested changes) come first, the test line says whether the
tests can be trusted, and the tables point at what to open. Tags keep the
assumption lines scannable. In a kit milestone hand-off, the summary replaces
the closing TL;DR recap; its Summary line plays that role.
