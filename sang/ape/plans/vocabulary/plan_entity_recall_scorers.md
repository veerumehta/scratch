# Plan: entity-recall and structural-proximity scorers (sonnet-packs, 2026-11-26)

Tier 3 of `plan_2_7_9_release.md`; source: `status/sibling_parity/note_sibling_lens_review_packs_2_7_8.md` (K9 #2). Nothing here is started.

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-26 drafted; code not started.
- 2026-11-26 built: `proposal_scorers.py` (EntityRecall, StructuralClassification) registered in `standard_scorers`; the text-window check of the sibling's classification scorer is not taken (it reads raw ontology text, which japes does not hold).

## Problem

A generated vocabulary (a `ProposalSet`) can be scored today only by a judge model or by hand. There is no deterministic check that the expected entities were found, and none that an expected classification sits near its entity. The classification scorers in `evaluation/classification_scorers.py` score page and range classification (`PageClassAccuracy`, `RangeClassAccuracy`), not proposals. The result is a stage C acceptance harness that would need a provider run for every measure.

## Proposal

Two pure scorers in `evaluation/proposal_scorers.py`, following the `score(expected=, actual=, context=)` shape of `_ClassificationScorer` and `ScorerResult`:

1. **Entity recall.** `expected` is a list of entries, each a name or a list of alternatives; `actual` is names or a `ProposalSet`. Names compare with case, spaces and punctuation ignored, and an entry is found when some proposed name contains it (not the reverse). Result: recall, the missed entries, and an optional floor the caller sets (none by default: the scorer measures and passes).
2. **Structural classification.** `expected` maps an entity label to a classification; `actual` is a `ProposalSet` (concepts with descriptions, relationships as links between concepts) or a `links` / `texts` mapping. The entity has the classification when a node mentioning the label reaches a node mentioning the classification within two links, either direction, never through a membership link; names and texts count short of the limit and only names at it; the entity's own mentions of itself never count; a lone word does not match directly after "non".

Means over several runs need no change: `variants` and the stability report already span repeats of one variant, so a scorer's per-case score is averaged there. Both are consumer-neutral: names, links and the hop count come from the case.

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
