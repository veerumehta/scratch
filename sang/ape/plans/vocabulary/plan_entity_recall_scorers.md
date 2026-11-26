# Plan: entity-recall and structural-proximity scorers (sonnet-packs, 2026-11-26)

Tier 3 of `plan_2_7_9_release.md`; source: `status/sibling_parity/note_sibling_lens_review_packs_2_7_8.md` (K9 #2). Nothing here is started.

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-26 drafted; code not started.

## Problem

A generated vocabulary (a `ProposalSet`) can be scored today only by a judge model or by hand. There is no deterministic check that the expected entities were found, and none that an expected classification sits near its entity. The classification scorers in `evaluation/classification_scorers.py` score page and range classification (`PageClassAccuracy`, `RangeClassAccuracy`), not proposals. The result is a stage C acceptance harness that would need a provider run for every measure.

## Proposal

Two pure scorers over a proposal set, following the existing `score(expected=, actual=, context=)` shape that `_ClassificationScorer` and `ScorerResult` use:

1. **Entity recall.** `expected` is a list of names, each with optional alternates; `actual` is the proposal set. A name matches a proposal when their token forms are equal after lower-casing, splitting CamelCase and dropping punctuation. Result: recall, the missed names, and a `min_recall` floor the caller sets (the scorer passes or fails against it; no default floor).
2. **Structural proximity.** `expected` maps an entity to a classification; the scorer follows at most N relationship links from the matched entity (N a parameter, two in the sibling) and passes when a proposal for the classification is within that reach. Links of the subclass or type kind are not followed, so a classification that merely sits above the entity in the hierarchy does not count.

Both are consumer-neutral: names, links and N come from the case, never from a customer or ontology.

## Verify before building

- Where scorers register (`evaluation/scorers.py`, `custom_scorers.py`, `trial_scorers.py`) and whether a scorer over a proposal set belongs in the `scorers` family or beside `golden_cases/` (the case schema may need an `expected_entities` field; read `golden_cases/schema.py` first).
- Whether `golden_cases` already has a recall notion for extraction; the note found none by grep, but the schema was not read in full.
- The sibling's tokenization (`_tokens`, `_mentions`) is the idea to re-express, not code to carry over; no credit line is needed if it is re-expressed (CLAUDE.md), and a copy would need the author and a trailer.

## Tests

- A name found only by an alternate, by case, or by CamelCase splitting counts as matched; an absent name is listed as missed.
- Recall below the caller's floor fails the result; at the floor it passes.
- Proximity passes within N links and fails beyond; a type or subclass link is not followed.
- A scorer registered by name is found through the registry the other scorers use.

## Placement, size, risk

`jazzx_sdk/evaluation/` (a new scorers module beside the classification ones), tests in `tests/evaluation/`. About 120 lines with tests. Low risk, additive. It is the stage C acceptance harness (the stage C run itself needs the user's typed figure); the scorers can land and be tested without one.

## Done when

Both scorers are registered and tested, the guide names how a pack's golden cases declare expected entities, and a measure of a stored proposal set runs with no provider call.
