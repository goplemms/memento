# The TL;DR Convention

## Why

Decision points bury the decision. An audit's findings, a merge call, a
backlog review — each arrives as a wall of correct, dense text,
and the one thing the reader actually has to do (choose) is somewhere inside it.
The volume is not the problem; the *ordering* is. This convention puts a fixed,
visually distinct, jargon-free summary where the reader hits it first.

One convention, two surfaces: an in-session **TL;DR block**, and the
PR-description lead in `memento:land`.

## The injected rule

Everything between the markers below is what the plugin's hooks inject into
every session, in every repo, whether or not a kit skill is running
(`hooks/tldr-context.sh` extracts this range verbatim). It is the operative
short form; the rest of this file is the reasoning behind it. Edit it here —
there is no second copy.

Injected twice over, on a floor-plus-refresh shape:

- **`SessionStart`** (`startup|resume|clear|compact`) always injects. Every
  session gets the convention at least once, and compaction re-arms it at the
  moment the previous copy is discarded.
- **`UserPromptSubmit`** injects for ~19% of turns, which pulls it back down
  next to the decision points that arrive deep in a long session, where the
  session-start copy has scrolled far up-context.

The sampling is stateless: `prompt_id` is a per-prompt UUID, so the hook keys
off its last hex digit (`0|1|2` of 16) — no counter file to clean up and no
transcript parsing against an undocumented format. It deliberately does not key
off wall-clock time, which would track how fast you type rather than how far
into a session you are, and could miss a short session entirely.

Sampling is not cosmetic. Injected context is retained per turn rather than
replaced, so an unsampled per-turn hook costs ~235 tokens on *every* turn and
accumulates — about 23,500 tokens by turn 100, spent hardest on exactly the long
sessions the convention exists to serve. Floor + 19% sampling costs ~235 per
session plus ~46/turn amortized, roughly 4,600 tokens over the same 100 turns.

<!-- inject:start -->
**TL;DR convention.** When a reply hands the user something to DECIDE — a merge
call, an audit's findings, a plan hand-off, a backlog review,
or any other fork where they must choose — open it with this block:

---

> **TL;DR**
> - plain-language bullet, 10 words or less
> - what it costs them, 10 words or less
> - the call you need, 10 words or less

---

At most 5 bullets. No jargon, file paths, or symbol names — those belong below
the block, where the full detail still lives. Nothing is omitted, only moved.
Put the block at the TOP when a decision is pending, at the BOTTOM when it
recaps work just finished. Do NOT use it on ordinary replies: it works by being
rare, and on every message it is just formatting.
If this session has a decision-card tool (a Claude Projects thread), ask the
call on the card, recommended option marked, instead of as a question in text.

The same shape answers a request for a quick, tweet-length, or beginner
explanation: plain words, bullets of about 10 words, and offer to dig deeper.
<!-- inject:end -->

## The block

Always the same shape, so it can be recognized without being read — a rule, a
blockquote, a rule:

```text
---

> **TL;DR**
> - Cache keeps stale entries after a delete.
> - Fix is one file, no migration.
> - Your call: ship now or batch it?

---
```

## Rules

- **≤10 words a bullet, ≤5 bullets.** If it does not fit, the summary is doing
  the detail's job.
- **No jargon, no file paths, no symbol names.** Those live below the fold. The
  detail is never omitted — only moved.
- **Nothing new.** Every bullet restates something the detail says. The TL;DR is
  a lens on the message, not a second source of truth.
- **Say what it costs and what you need.** A summary that only reports what
  happened does not help anyone decide. End on the ask when there is one.
- **Top when a decision is pending; bottom when it is a readout** of work just
  finished. The first is read-then-expand, the second is a recap.

## When it fires

At the named decision points:

| Skill | Moment |
|---|---|
| `discussion-to-plan` | the plan hand-off |
| `orchestrate` | a change of goal, and the merge call |
| `implement` | handing a milestone back at its user-testable gate |
| `challenge` | what broke and what survived |
| `codebase-audit` | the findings report, ahead of triage |
| `decompose-to-issues` | the review-gate report |
| `land` | the PR description (the prose surface, below) |

...and **any time the user is being asked to choose** — a fork mid-flow counts
even when it is not a formal gate.

Do not fire it on ordinary short answers. The block earns its distinctiveness by
being rare; on every message it is just formatting.

## Bullets stay bare and capped

Cap the block at 5 bullets when the full detail sits directly below it. (The
red-team readout used to be an uncapped exception; the red-team was removed in
ADR-0004.)

## The PR surface

`memento:land` step 2 applies the same convention where the surface is prose
rather than a chat block: a ≤280-char plain-language lead saying what the change
gets the reader and whose work it eases, ~10-word bullets only where they earn
it, and the technical detail below its own heading. Worked before/after in
`examples/land.md`.

## In Claude Projects

Project threads can post a decision card: one question, two to four options
with a one-line consequence each, one recommended, answered with a tap. When a
session has that tool, the call goes on the card and the reply does not repeat
it. The TL;DR block still leads the reply, so the card's question is the only
place the ask appears and the block says why it matters. Sessions without the
tool (local, plain web) keep asking in text, exactly as before.

## The test

Could someone who has not read the detail say what is being decided and what it
costs them? If the bullets only parse for someone who already read below the
fold, they are at file-list altitude — raise them.
