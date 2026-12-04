# Why our review missed the PR #134 findings, and how to strengthen it (opus-xrepo, 2026-11-27)

Method: the 12 inline comments Aditya Poddar left (one comment can hold several findings) on the 2.7.8 dev to main PR (saved copy `/tmp/pr134_inline.md`), each checked against the tree on plato; the reviewer's own prompt (`scripts/local/adversarial_review.sh`, the `PROMPT` block); the review transcripts of 2.7.8 and 2.7.9. Nothing was run against a provider.

## What the reviewer is told to do

The prompt reads the diff for defects "you can point at in this diff" and says "No praise, no summary, no style opinions, no suggestions to add documentation". It weights input-boundary defects, claims in comments, exception handling, swallowed errors, hardcoded paths, one-member-of-a-family fixes, and file placement. It has no instruction about what the diff removes, what a default changes for a caller, how a host calls the code, or what a rule change stops showing. Large ranges are also sliced (up to 8 slices) with exclusions, so a reviewer rarely sees the whole change at once.

## The 12 comments by class

| Class | Findings (PR #134) | Why a diff-local defect review misses it |
|---|---|---|
| Public-surface removals and moves, with no alias or release note | `estimate_cost` removed from four providers (base answers 0.0); 83 modules moved without aliases; `RetryConfig` and `RetryStrategy` dropped from `jazzx_sdk.llm`; private provider slots removed; a Fireworks id with no provider now refused | "Nothing in the repo calls it" is true, so no defect is visible in the diff; the cost is on consumers the diff cannot show. The prompt forbids the documentation suggestion that would have caught it. |
| A default or semantics changed for callers | `usage()["cost_usd"]` priced per request; the Gemini default now points at an unsigned card | The new behavior is correct; the harm is a number that changes under a host that prices totals, and a default nobody confirmed. |
| Host-context behavior | The settle wait (5 s) runs inside a host's own cancellation grace window (jazzx-assistant drains with 5 s); Temporal `status()` pays an extra query on every poll | Needs how hosts call it (cancel windows, poll cadence). Only a consumer's maintainer holds that knowledge. |
| A rule widened without a look at what it now hides | The credential suffix rule scrubs `continuation_token` and `page_token` | The review tested for leaks (under-redaction), not for over-redaction. |
| Same-defect family | The negative request `input_tokens` clamp (one site of several) | Our own 2.7.9 rounds found six more sites of the same family, one per round: the family was never enumerated. |
| Provenance | The Gemini default card has `reviewed_by` empty | No check ties a default to a reviewed card. |

Six findings are removals or renames of public names; two are host-context; none was a classic logic bug. The review is built for that kind of bug, so it did not see these.

## Timing

Aditya's approval came at 10:41 UTC, the inline comments at 10:44, and the PR merged at 10:43. His review reached the PR as it merged, so there was no window to act on it before main. Part of the gap is process, not the reviewer.

## What to add (sized in `plans/plan_2_8_0_scope.md`)

1. **A public-surface lens.** A script computes what the range removes or renames among public names (`__all__`, module paths, public methods and their defaults) and the reviewer must account for each: alias, deprecation, upgrade-guide line, or an `accepted.md` reason. The prompt's ban on documentation suggestions gets an exception for this lens.
2. **A consumer import check in the push check.** The AST pass the consumer survey used (every `jazzx_sdk` name the sibling repos import, resolved against plato) becomes `scripts/local/check_consumer_imports.py`: a name a sibling imports that the range removes fails the push.
3. **A host-contracts file.** A short list the reviewer is given, of how known hosts call the SDK (cancellation grace windows, poll cadence, which totals they price themselves), maintained when a consumer's maintainer tells us.
4. **A behavior-change inventory.** The reviewer lists every changed default, refusal and number, and each must appear in the upgrade guide.
5. **A rule-widening lens, both directions.** For a filter, redaction or validation rule, the diff must carry a test of what the rule no longer lets through and a test of what it must still let through.
6. **Family enumeration done by script.** For a fix that names one site, the reviewer (or a pre-step) greps the pattern and lists every site and its state.
7. **A defaults-are-reviewed check.** A test that each provider's default model card has `reviewed_by` and `reviewed_on`.
8. **Two independent passes at the squash.** Reviews are not deterministic: the pre-push review found two defects that three earlier rounds on the same range had not. Run one fresh full pass (`REVIEW_FULL=1`) and, once, the other engine (`REVIEW_ENGINE=codex`) before a squash.
9. **Give the human reviewer a window.** Ask Aditya to review the plato to dev PR, before the dev to main PR is opened, so his comments land before the merge.
