# Plan: attempt ledger and a no-regression accept guard for rule fixes (sonnet-packs, 2026-11-26)

Tier 3 of `plan_2_7_9_release.md`; source: `status/sibling_parity/note_sibling_lens_review_packs_2_7_8.md` (kernel-lab #2). Nothing here is started. Read `plan_cell_to_asset_model.md` in this folder first: a recorded attempt is a learned-knowledge cell, and the ledger should be that model's first concrete asset, not a parallel store.

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-26 drafted; code not started.

## Problem

A rule fix is a new proposal that supersedes a rule and is trialled against a baseline (`pack/rules/fix.py` `fix_proposal`, `pack/rules/trial.py` `ProposalTrial` with a `digest` from `proposal_digest`). Nothing records that a change was tried. A repeated fix loop can propose the same code again, and a fix that repairs one case while breaking another is accepted on the strength of the case it repaired.

## Proposal

1. **Attempt record**, per rule: the digest of the proposed code (`proposal_digest`, already computed), the trial outcome against the baseline as two sets (cases fixed, cases broken), and whether it was accepted. `already_tried(rule_id, digest)` answers from it.
2. **Accept guard**: refuse a fix that breaks a case the baseline passed, unless the caller says otherwise; optionally a cap on newly failing cases. Acceptance by net wins (more removed than introduced) is the sibling's stricter variant and stays an option, not the default.
3. A fix loop that finds `already_tried` true does not call the extractor again for that digest; it returns the earlier outcome.

## Do not build until a consumer hits it

The review rule is not to generalize a problem nobody hit. State the trigger before any code: a fix loop (a human clicking fix, or `fix_proposal` in a loop) that produced the same digest twice, or accepted a regression. If no run shows either, the slice is the plan plus a one-line test that a repeated digest is detectable, and the ledger waits for the learning-loop work.

## Verify before building

- Where an attempt is stored: the guidance lifecycle and the cell-to-asset model may already hold the shape (outcome, delta, rolled back); read both before adding a table.
- That `proposal_digest` is stable across a re-extraction of identical code, and changes when the rule's content changes (it hashes `proposal.rule`, so a changed description alone would change it; decide whether that is wanted).
- The module placement: `pack/rules/` holds `fix.py` and `trial.py` already (7 modules), so an `attempts.py` beside them is in the right cluster; do not add to the flat `pack/` root.

## Tests

- A second attempt with the same digest is reported as tried, with the first outcome.
- A fix that fixes one case and breaks another is refused by the guard, and accepted with the explicit override.
- A fix with a different digest is not reported as tried.

## Placement, size, risk

`pack/rules/attempts.py` plus a call in `fix.py`; about 120 lines with tests. Low risk; the real risk is building it before a consumer hits a repeated fix. Best-of-N generation (kernel-lab #3) is separate and waits for the measuring run that needs the user's typed figure.

## Done when

The trigger above is shown (or the slice is recorded as deferred with the one-line test), and any ledger that ships is a cell of the cell-to-asset model.
