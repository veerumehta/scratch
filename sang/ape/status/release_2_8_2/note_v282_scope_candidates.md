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

## From the sibling review (2026-12-03, after the owner's fetch)

- Knowledge Hub indexes: the hub's runtime JSON index for `LoanProject.external_loan_id` was partial on a lowercased `entity_type` and used `#>>`, while rows store `LoanProject` and the filter sends `jsonb_extract_path_text`, so it covered no rows (hub migration 0062, a "temp solution"). Check that our server-side filtering by index (2.8.1) does not rely on the same mismatch; add it to the index groundwork above.
- Knowledge Hub sort: a fix for numeric order-by with nulls last landed in the hub's entity filter; check our `filter_entities` ordering and the mock against it.
- Scoped SQL: juno now parses a shared workspace's query with the Postgres grammar and allows only listed functions. Candidate for any SDK tool that runs a caller's SQL (generated rules, authoring).
- Unscored judge results: eval-service keeps a not-scored result out of `answer_quality` and the optimization metric. Check our judge aggregation for the same.
- macer `jtbd_lint` POL001 (JTBD text against confirmed guide facts, quote must be in the passage, answers cached by content): an idea for the policy-to-JTBD validation report.
- macer data push/pull in batches of 16 files, resumable after a failed push: an idea for bulk KH writes.
- macer evidence check prompt rules (no stricter form than the ask names; a third party's confirmation counts; an entity's governing document shows authority): input for the Acra condition work.
- Consumers moving onto the SDK: macer pinned 2.8.1; eval-service branch `bsd-6453-sdk-kh` (SDK client layer and KH); juno behind SDK flags (KernelClient, durable turns). Watch for gaps they report.

## From the 2.8.2 build (runtime)

- The japes-plato gateway key must be created by the gateway admins and added to the `ai_gateway_api_keys` workspace variable in `terraform-azure-jaxi`. Plato still shares the reasoner key; the gateway identity is the virtual key per instance, service and environment.
- `StrictKnowledgeHubClient` (the plain HTTP client's strict view) is not a `KnowledgeHubLike` at runtime.
- The shared structured-output parser lowercases any one-word, letters-only string value (enum normalization), so a one-word free-text value such as a title comes back lowercased. Unconfirmed as a problem for a real consumer.
- `gemini-omni-1.1-flash` and `gemini-omni-1.2-flash` rows are not added: their output rate depends on the modality (text and video differ), which one `output` rate cannot hold.
