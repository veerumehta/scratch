# K9 proposals API -> japes review surface (route-by-route)

Updated by the k9 session, 2026-11-26, against japes `origin/plato` d3923461 (v2.7.9, plato v0.3.9; worktree `/Users/sangit/src/japes`).
Read-only analysis; no japes edits. First version was against v279; this replaces it.
K9 side: `src/ontology_generator/api/routers/proposals.py` at k9 `0b556fe`, pinned by `tests/unit/api/test_proposals_router_contract.py`.
japes side: `jazzx_sdk/server/vocabulary_review.py` (prefix `/vocabulary`; Plato serves it at `/authoring/review`),
`jazzx_sdk/fabric/graph/proposal.py`, `jazzx_plato_client/_authoring.py`. Read from source; not exercised against a server.

## Differences that apply to every route (unchanged)

| K9 | japes |
|---|---|
| Keyed by `domain`; ids searched across domains when none is given. | Keyed by `pack_id`; a proposal is `(pack_id, proposal_id)`; no cross-pack search. |
| Two types, `entity` and `relationship`, separate lists/routes. | One queue; `kind` (concept, relationship, rule, catalog, document, figure) is a filter. |
| A **set** = one file per extraction (`set_id`, `document_source`, `created_at`), deletable. | No set object. `run_id` = the run that *last* proposed a row (a later run re-proposing a row takes it over); `set_id` is a field on each row. |
| Client names the action (`accept`/`reject`); statuses `pending/accepted/rejected/auto_accepted`. | Client sends a **trigger** from the row's `available_triggers`; the lifecycle picks the status (`proposed`, `accepted`, ...). Illegal -> 409 with the machine's reason. |
| UI-shaped fields (`id`, `label`, `entityType`, `definition`, `source`, `createdAt`, `target`). | `ProposalView` (`proposal_id`, `name`, `concept`/`relationship`, `confidence`, `reasoning`, `occurrences`, `distinct_sources`, `source_refs`, `excerpt`, `first_seen`, `last_seen`, `times_proposed`, `run_id`, `representation`, `category`). k9-ui needs a mapping layer. |
| 404 / 500 only. | 404, 409 (refusal), 422 (bad input), 403 (decisions need a resolvable caller in a deployed posture). Rulings audited. |

## Route by route, now

| # | K9 route | japes now | Verdict | What is still different / missing |
|---|---|---|---|---|
| 1 | `GET /proposals/{domain}` (`min_confidence`, `proposal_type`) -> `{proposals,total,count}` | `GET .../{pack}/proposals` with `status, kind, category, representation, run_id, min_confidence, max_confidence, q, limit, offset`; `X-Total-Count` header (= `proposals()`) | **Covered** | Body is a bare list; total is in the header, so k9-ui builds `{total,count}` itself. `proposal_type` -> `kind`. Max/min are inclusive. |
| 2 | `GET /proposals/entities`, `/proposals/relationships` (`status, confidence_min/max, search, page, page_size`) | same list route, `kind=`, `min_confidence`, `max_confidence`, `q`, `limit`, `offset` | **Covered** | `page/page_size` -> `limit/offset`. `q` searches name, id, reasoning, excerpt and source documents (K9's `search` searched names/descriptions); case-insensitive. Order is the queue's own, no sort parameter (K9 had none either). |
| 3 | `GET /proposals/stats`, `/proposals/{domain}/stats` -> `total, pending, accepted, rejected, avgConfidence, high/medium/lowConfidence, total_sets` | `GET .../{pack}/summary`: `total, by_status, by_kind, by_category, confidence{count,average,high,medium,low,high_from,medium_from}, runs[], set_id` | **Covered** | `avgConfidence` -> `confidence.average` (can be null on an empty queue). Bands match K9's UI buckets (see Q1). `pending` -> `by_status.proposed`. `auto_accepted` has no count unless the lifecycle keeps a distinct status. `total_sets` -> `len(runs)`. |
| 4 | `GET /proposals/{domain}/sets` -> sets with label, counts, document source, created_at | `summary.runs[]`: `run_id, representation, set_id, last_seen, by_status, by_kind, documents{ref: n}, confidence` (every kind) | **Covered, with small gaps** | A run has `documents` (cited source refs) instead of one `document_source`, and only `last_seen` (no first_seen / created_at). K9's display-label rules (upload path -> "Uploaded Document", MACER label) stay k9-ui's, built from `documents`/`representation`. Ask for `first_seen` on `RunSummary` only if the sets screen sorts by creation. Rows with no `run_id` are not in any run. |
| 5 | `GET /proposals/{domain}/categorized/{set_id}` -> matched / new / conflicting buckets | `proposals(run_id=, category=)`; `Proposal.matched_to` and `Proposal.conflict` exist on the model | **Partly covered** | Two gaps. (a) `ProposalView` does **not** expose `matched_to` or `conflict` (grep of `vocabulary_review.py` at d3923461: neither appears), so the review route cannot show what a matched/conflicting proposal matched or differs on. Ask: add `matched_to: str` and `conflict: ProposalConflict | None` (`with_name, field, vocabulary_value, proposed_value`) to `ProposalView.of`. (b) The prose pipeline files only `new` and `conflicting`; `matched` candidates are on the run's `ProseReport` and in its metrics, not the queue, so a "matched" bucket has no rows to list. Ask: a read of a run's report (`GET .../runs/{run_id}` returning matched items with `matched_to`, the dropped and below-floor counts) or file `matched` rows with a terminal status. Without one, k9-ui's matched tab has no source. |
| 6 | `POST /proposals/{entities,relationships}/{id}/{accept,reject}` | `POST .../{pack}/proposals/{id}/decision` `{trigger, note}` = `decide_proposal()` | **Covered** | One route; trigger from `available_triggers`; pack required; returns `ProposalView`; 409 when not allowed. |
| 7 | `POST /proposals/accept`, `/reject` (`{domain, proposal_ids[], collection_id}`) | `POST .../{pack}/decisions` `{trigger, proposal_ids, kind, category, representation, run_id, min_confidence, max_confidence, q, note}` = `decide_proposals()` | **Covered** | `proposal_ids` is intersected with the other filters; ids not in the queue come back in `refused` ("not in the queue of pack ..."); `[]` rules on none; omitted = no id restriction. Response `{trigger, decided[], refused{id: why}}`. Rows whose status does not allow the trigger are skipped silently (not in `refused`), so a UI comparing `decided` with what it sent sees the difference. `collection_id` (K9 hub collection) has no counterpart. |
| 8 | `POST /proposals/batch-action`, `/bulk-action` | same as #7 | **Covered** | `action` -> `trigger`, `type` -> `kind`, `reason` -> `note`. |
| 9 | `POST /proposals/auto-process` (`accept_threshold` 0.9, `reject_threshold` 0.3) -> `{autoAccepted, autoRejected, remaining}` | **Reject side:** lifecycle `ProposalLifecycle.floor()` defines a system trigger `auto_reject` (`proposed -> rejected` when `confidence < profile:reject_below`; fails closed without the value). **Accept side:** system triggers `admit` (evidence) / judged / trusted. No review route fires system triggers (`_human_triggers` hides them); I found no caller of `floor()` outside its definition. | **Partly covered by bulk filters; no route** | A person can do it in two calls with #7: `trigger=approve, min_confidence=0.9` and `trigger=reject, max_confidence=0.3` (both over `proposed` rows). That is enough for k9-ui's button but is audited as a human ruling and counts `remaining` only via a follow-up summary. If a system-actor auto-process is wanted: `POST .../{pack}/auto-process {accept_at?, reject_below?, kind?, run_id?}` firing the pack's system triggers on `proposed` rows and returning `{auto_accepted[], auto_rejected[], remaining}`. Note the floor applies `reject_below` from the pack profile, not a request value; K9's 0.3 would be a profile entry. K9 accepts at `>= 0.9` and rejects at `< 0.3` (verified in `proposal_manager.auto_process_proposals`); `max_confidence` is inclusive, so the reject call needs a bound just under 0.3 (or `reject_below` from the profile, which is exclusive like K9's). Ask for an exclusive form (`confidence_below`) if exactness matters. |
| 10 | `DELETE /proposals/rejected?domain_name=` -> `{cleared_count}` | none | **Missing (by design)** | japes keeps decided rows. See "Retire / archive a run" for the neutral shape. Until then k9-ui hides rejected rows (`status` filter excludes them). |
| 11 | `DELETE /proposals/{domain}/sets/{set_id}` | `DELETE .../{pack}/proposals?run_id=` = `discard_run_proposals()` | **Covered for undecided rows only** | Removes only `proposed` rows the run still owns (a row a later run re-proposed stays; a ruling between list and delete keeps its row). `run_id` required (422). `{run_id, discarded[]}`. Decided rows stay. |
| 12 | `POST /proposals/apply`, `/proposals/{domain}/apply` (`proposal_ids` or all accepted, `collection_id`) | `POST .../{pack}/merge` = `merge()` -> `{merged[], skipped[], concepts[], relationships[], changed}` (+ `merge-rules/-catalog/-aliases/-documents/-figures` when drafts are wired) | **Covered in intent, different contract** | Merges **all** accepted rows into a new `Vocabulary` and returns it; nothing is written or republished. K9's overlay TTL / fragment / snapshot persistence stays k9's step after the merge. No `proposal_ids` subset (Q3). |

Extras japes has that K9 does not: `GET .../proposals/{id}` (`proposal()`), comments (`GET/POST .../proposals/{id}/comments`).

## Answers to the open questions

**Q1. Do the 0.8 / 0.5 bands fit?** Yes for display. K9's `_load_all_proposals` buckets are exactly `>= 0.8` high, `0.5 <= c < 0.8` medium, `< 0.5` low, the same edges and the same inclusivity as `ConfidenceStats`. Keep `high_from` / `medium_from` in the response (already there) so k9-ui labels them from the payload. K9's **0.9 and 0.3 are different things**: they are auto-process thresholds (accept at/above 0.9, reject at/below 0.3 -> accept `>= 0.9`, reject `< 0.3`, per `proposal_manager.auto_process_proposals`), not bands. They should be request parameters or pack profile values (`reject_below`), not the banding. Do not change the band defaults.

**Q2. What a retire-or-archive of a run (hidden from the queue, record kept) needs (K13).** Neutral shape:
- State on the run, not on the proposals: `archived_at`, `archived_by`, `note`. Proposal statuses, decisions, `decided_by` and the audit trail are untouched; the lifecycle does not move.
- `POST .../{pack}/runs/{run_id}/archive {note}` and `POST .../{pack}/runs/{run_id}/unarchive`; idempotent; audited; 404 for an unknown run; allowed whatever the run's rows' statuses are (this is what makes it cover both K9 "delete a set" and "clear rejected": hide the run, or archive just the rejected ones).
- Listing: `GET .../proposals` and `summary` exclude rows of archived runs by default; `archived=include|only` to see them. `X-Total-Count` follows the same filter. `summary.runs[]` carries `archived: bool` (and appears when `archived=include`).
- A row re-proposed by a later run belongs to that run, so it leaves the archive (consistent with the `run_id` ownership rule already used by discard).
- Accepted rows of an archived run still merge (a decision stands); `discard_run_proposals` on an archived run still works. Bulk rulings skip archived rows unless `archived=include` is given.
- For clear-rejected specifically: `POST .../{pack}/proposals/archive {status: "rejected", run_id?}` is acceptable if per-row archive is preferred over per-run; per-run is the simpler one and matches what a sets screen shows. K9 wants the per-run form.

**Q3. Optional `proposal_ids` on merge?** Yes, still wanted, low priority. K9's apply accepts `proposal_ids` (`ApplyProposalsRequest.proposal_ids`, null = all accepted) and the contract tests pin that. Shape: `POST .../merge {proposal_ids?: [..]}`, intersected with accepted rows; ids not accepted or not in the queue go to `skipped` with a reason. Omitted = all accepted, as now. If it is not added, k9 can approximate by only ruling on the rows it wants and leaving others `proposed` — but already-accepted rows would be merged regardless, which changes behaviour.

## Remaining asks, in order

1. `matched_to` and `conflict` on `ProposalView` (#5a).
2. A run report read (matched items, dropped, below-floor counts) or filing `matched` rows (#5b).
3. Run archive/unarchive with `archived` filter and flag (Q2; closes #10, softens #11).
4. Optional `proposal_ids` on merge (#12).
5. Auto-process as a route, only if a system-actor audit is needed; otherwise bulk filters suffice (#9).
6. `first_seen` on `RunSummary` (#4), only if the sets screen sorts by creation.

## Caveats

- Source reading only; trigger names and statuses are the pack lifecycle's, not enumerated for a concrete pack.
- `auto_reject` (`floor()`): defined, but I found no caller in `jazzx_sdk`; whether a host fires it, and when, is not visible from this tree.
- K9's reject bound is exclusive (`< 0.3`) while the bulk `max_confidence` is inclusive; see #9.
