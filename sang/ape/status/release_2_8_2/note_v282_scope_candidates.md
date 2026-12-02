# 2.8.2 scope candidates

Everything not taken into v281 (2026-12-01, after the owner's "add what we can to 281, leave the rest for 282"). Order within a group is not a ranking.

## Automated refinement (K9 proposal items D, E, F)

- D: refine step. Re-extract flagged items (dangling parents, low confidence, conflicts) with the issues as guidance, bounded by iterations and a budget, stopping on the validation report from B or on no change.
- E: feed decided proposals back into the next run's guidance (rejected names and notes as negative examples, accepted ones as positive).
- F: emergent concepts from cross-document recurrence filed as proposals (`FrequencyAccumulator`).
- Needs a design pass first; the old K9 code (`bdebbb4^`) never worked and is not a base.

## Open owner decisions that gate work

- Release of a held proposal by the dependency pack's owner accepting it in that pack's own review (decision 4, route b). Today only `place` exists.
- Confidence bands: K9 0.9 and 0.7, server 0.8 and 0.5, and C's accept_at and reject_below add a third pair. One set, held in the pack profile.
- Whether `place` alone is enough for held proposals.

## k9 and k9-ui clean-up (K9 side; `sonnet-k9`, after the owner's say)

- k9-ui Policies Browse and Evaluations still call `/regulations/*` (404 since v0.7.9); Policies Upload posts `document_type="regulation"`. Remove the pages or repoint them. The KG page reads files on disk.
- k9-ui branch `dynamic` (`schema_browse.py`, 649 lines, never merged): keep or discard.
- k9 `stash@{2}`: the only copy of a regulations router rework (router deleted): keep or discard.
- Retire K9's `/proposals/auto-process` once automatic review is in use; remove the made-up `quality_score` 0.7; stale `K9_REFINEMENT_*` lines in `.env.example`; `domains/{d}/sync-status` and `/repair` are half-functional.
- Auth sender in k9-ui: service token, forwarded person, `X-Tenant-Id` (the client now has `from_env`).
- Uncommitted k9 data (`commercial_lending_coa` seed and extend files) and the unmerged `spike/prose-vocabulary`.

## Document processing (from the page-merge study)

Plan: `plans/documents/plan_llm_pdf_reading_and_page_merge.md`. Owner decisions (2026-12-01): LLM engine on `PageReader` named `vision:pdf` with no provider adapter, one vision budget per mode, number-agreement check off by default with a configured subset policy, page merge not built in 2.8.2. Open: typed spend caps (D7) and which model cards get `supports_pdf` (D8).

- `llm/content.py` needs a PDF part and a model-card flag for PDF input (`sonnet-runtime`); the reader, agreement check and fallback are `sonnet-docs`.
- Owner: `sonnet-docs`.

## Knowledge Hub port groundwork, blocked on the hub

- Triples through `filter_entities` need indexes on `triple.subject` and `triple.predicate` and a case-semantics decision.
- `canonical_trace.pack_id` and `canonical_policy.pack_id` need indexes; the hub caps indexed entity fields at 5 globally.

## Carried from the v281 candidates note

- Everything still listed there as open by choice that v281 did not take.
- ruff errors in `common/tests` (`test_decorators`, `test_keto_org_roles`), outside the japes range.
- A transient failure seen once in `tests/test_subject_outcomes.py`, not reproduced.
- What flipped `core.bare` to true in the main checkout at 09:50 is unknown.
