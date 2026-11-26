# Plan: auto-reject below a confidence floor (sonnet-packs, 2026-11-26)

Tier 3 of `plan_2_7_9_release.md`; source: `status/sibling_parity/note_sibling_lens_review_packs_2_7_8.md` (K9 #3). Nothing here is started.

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-26 drafted; code not started.
- 2026-11-26 built: `AdmissionPolicy.floor()` and `confidence` as a guard value. The re-proposal risk does not exist: `put_set` keeps a decided status and `decide` skips decided proposals; a test now guards it. The per-document cap is not built.

## Problem

`AdmissionPolicy` (`fabric/graph/proposal.py`) composes a proposal lifecycle from named transition sets: `review`, `frequency`, `judged`, `trusted`, `merge`. Every system transition moves a proposal toward `accepted`; none moves one to `rejected`. A pack that wants weak proposals cleared without a reviewer has no way to say so, so a long extraction run leaves every low-confidence proposal pending for a human.

## Proposal

1. `AdmissionPolicy.floor()`: one transition, `proposed` to `rejected`, system trigger `auto_reject`, guard `confidence < profile:reject_below`, fail closed without a profile (the guard language already does this for `frequency`). It composes with the others through `proposal_lifecycle(...)`.
2. A named ladder (a maturity profile: accept at 0.7, reject at 0.3, and so on) is pack data, a profile of thresholds the pack declares, not an SDK type. Ship one worked example in `docs/` and in a test pack; no default profile, since a default floor would reject proposals nobody chose to reject.
3. A per-document proposal cap is a small prose-pipeline setting only if the prose extraction path has no cap today (verify first; it is the second half of the sibling's maturity profile and can be dropped).

## Verify before building

- **Re-proposal.** A proposal id is `proposal_id_for(kind, name, source_concept, target)` (`fabric/graph/accumulate.py`), a function of content. Read how the proposal store files a re-extracted proposal whose stored status is `rejected`: if it resets to `proposed`, the floor rejects the same item on every run and a reviewer who later accepted a below-floor item sees it undone. The rule must be: a system rejection never overrides a human decision, and a rejected id is not re-offered to the floor. Find where that holds today (or does not) and put the test there.
- **Which statuses count.** `PROPOSED`, `ACCEPTED`, `MERGED`, `REJECTED`: `is_decided` (proposal.py ~150) already treats `REJECTED` as decided; confirm the review UI and `pending()` agree.
- **Confidence is comparable.** `Proposal.confidence` is the candidate's mean confidence (`accumulate.py`); a judge score is a different field. State in the docs which one the guard reads and that the two are not on one scale.

## Tests (each must fail on the old code)

- `floor()` rejects a proposal below the profile value and leaves one at or above it; a profile without `reject_below` raises (fail closed).
- A proposal a human accepted below the floor stays accepted when the floor policy runs again.
- A rejected id re-extracted in a later run is not reset (the verify item above, as a test through the real store).
- `proposal_lifecycle(AdmissionPolicy.review(), AdmissionPolicy.floor())` keeps the reviewer's reject and approve transitions.

## Placement, size, risk

`fabric/graph/proposal.py` in place (about 15 lines for `floor()`), a docs example, tests in `tests/fabric/graph/`. About 40 lines with tests. Low risk if the re-proposal rule holds; if it does not, that gap is the real finding and is fixed first.

## Done when

The transition and the human-decision guarantee have tests that fail on the old code, a docs example shows a ladder as pack data, and the CHANGELOG says no default floor ships.
