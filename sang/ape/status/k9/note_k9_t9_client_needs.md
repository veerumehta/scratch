# K9 / k9-ui on Plato: client calls, keys sent, keys read (for T9 recorded-shape contract tests)

From sonnet-k9, 2026-11-27. Read from the v280 sources in `/Users/sangit/src/japes` (`jazzx_plato_client/_authoring.py`, `client.py`, `jazzx_sdk/server/vocabulary_review.py`, `jazzx_sdk/server/policy_extract_runs.py`). Source reading only, nothing recorded from a live server. "Reads" = a key the mirror pages (or the K9 residual app) use, so a rename or removal breaks them. Page behaviors are in `K9_STAGE_A_AND_ROUNDTRIP_AND_UI_BEHAVIORS.md` section 3, route differences in `K9_PROPOSALS_API_TO_JAPES_REVIEW_MAP.md`.

Conventions: `pack` = the K9 domain as a Plato pack id. All write calls carry an idempotency key (the client adds it). `?` = optional. Statuses and triggers are the pack lifecycle's; the pages must read `available_triggers` and never hard-code a trigger name.

## 1. Review page (proposal review mirror)

| # | Client method | Sends | Reads from the response |
|---|---|---|---|
| 1 | `proposals_page(pack, limit, offset, status?, kind?, category?, representation?, run_id?, min_confidence?, max_confidence?, below_confidence?, q?, archived?, held?)` | query keys exactly those names; `limit`/`offset` always; `archived` omitted = exclude | `items[]` and `total` (the client builds them from the body list and header `X-Total-Count`; it raises if the header is missing). Per item (`ProposalView`): `proposal_id`, `pack_id`, `kind`, `name`, `status`, `category` (`new`/`matched`/`conflicting`), `confidence` (0..1 float), `reasoning`, `excerpt`, `source_refs[]`, `occurrences`, `distinct_sources`, `run_id`, `representation`, `matched_to`, `conflict` (object or null; keys not yet pinned by me), `concept` (for kind concept: the concept dict) / `relationship` (for kind relationship), `first_seen`, `last_seen`, `times_proposed`, `decided_at`, `decided_by`, `available_triggers[]`, and if T3 lands `held`, `held_reason`, `tier`. |
| 2 | `proposal_summary(pack, archived?)` | `archived` only | `total`; `by_status{}`; `by_kind{}`; `by_category{}`; `confidence{count, average (null when empty), high, medium, low, high_from, medium_from}`; `runs[]` each `run_id, representation, set_id, last_seen, by_status{}, by_kind{}, documents{ref: n}, confidence{...same}, archived (bool), archived_at, archived_by, archive_note`; `set_id`, `vocabulary_version`. If T3 lands: a held count. The stat strip uses `by_status` + `confidence`; the per-source expanders use `runs[]` (document label from `documents` keys). |
| 3 | `decide_proposal(pack, proposal_id, trigger, note?)` | body `{trigger, note}` | the updated `ProposalView` (re-render the card from it); 409 = refused with a reason string, 403 = no resolvable caller, 404 = unknown. |
| 4 | `decide_proposals(pack, trigger, kind?, category?, representation?, run_id?, proposal_ids?, min_confidence?, max_confidence?, below_confidence?, q?, archived?, held?, note?)` | body keys exactly those; optional numeric keys are omitted when unset (do not send null) | `{trigger, decided[] (proposal ids), refused{id: reason}}`. Used by: Accept All / Reject All for a run (`run_id`), per-run quick actions, Quick Actions accept with `min_confidence=0.9`, reject with `below_confidence=0.3` (exclusive, matches K9's `< 0.3`), `proposal_ids` for a hand-picked set. Count shown to the user comes from `len(decided)`; refusals are shown, the rest go on. |
| 5 | `discard_run_proposals(pack, run_id)` | query `run_id` | `{run_id, discarded[]}` (undecided rows only). This is "delete set". |
| 6 | `archive_run(pack, run_id, note?)` / `unarchive_run(...)` | body `{note}` | `RunArchiveView`: `pack_id, run_id, archived, archived_at, archived_by, note, proposals`. |
| 7 | `proposal(pack, proposal_id)` | path only | one `ProposalView` (detail refresh after a 409). |
| 8 | `proposal_comments(pack, proposal_id)` | path only | list of comments (only if the page shows them; not in k9-ui today). |
| 9 | `place_proposal(pack, proposal_id, layer, tier?, note?)` | body `{layer, tier, note}` | `ProposalView`; only after T3 (held proposals). 409 not held, 403 layer not writable, 422 no tier. |

Apply (the "Apply to Ontology" button):

| # | Client method | Sends | Reads |
|---|---|---|---|
| 10 | the merge call for the pack draft (`merge` on the review surface; check the exact client method name when T3 ships, I could not find a plain `merge` wrapper in `_authoring.py`, only `merge_rules/-catalog/-aliases/-figures/-documents`) | optional `proposal_ids` only if the SDK-only merge `proposal_ids` is exposed | `merged[]`, `skipped[]` (strings; with T3 `skipped: held`), `concepts[]`, `relationships[]`, `changed` (bool). The page shows `len(merged)` as the applied count, a warning (not an error) when `merged` is empty or `changed` is false, and the new vocabulary version from `vocabulary_version` / the pack read. |

**Gap to confirm with sonnet-runtime:** there is no Python client wrapper for the vocabulary merge route that I could find at v280. If it is missing, the apply button has nothing to call.

## 2. Document upload page (extraction)

| # | Client method | Sends | Reads |
|---|---|---|---|
| 11 | `start_extraction(pack, documents, policy_id, representation="vocabulary" (the new prose-to-vocabulary kind; name pending), model?, references?, budget_usd?, ...)` where `documents` = `[(filename, bytes, media_type)]` | multipart `documents` parts; fields `policy_id`, `representation`, and for the K9 contract the `layers` subset, `document_kind`, `min_confidence`, `file_matched` as the extraction request grows (section 8 of the readiness note) | `ExtractionRun`: `run_id`, `status`, `stage`, `documents`, `segments`, `segments_total`, `proposals`, `batches_done`, `batches_total`, `failed_segments[]`, `failure_reasons{}`, `error`, `cost_usd`, `representation`. Per-file progress ("Processing i of n") maps to one run per file or `segments_done/segments_total`. |
| 12 | `extraction_run(run_id)` (poll) | path | same `ExtractionRun`; the page stops on `status` in a terminal state; a failed file must not stop the batch (k9-ui behavior), so it reads `status` and `error` per run. |
| 13 | `run_extraction(...)` (blocking helper, raises on failed) | as 11 | the finished `ExtractionRun`; raises an exception carrying `run` on `failed`. Not for the UI (too long for a Streamlit call); the K9 residual app may use it. |
| 14 | document types list | none | **Missing in the client I looked at.** k9-ui fills the Document Type select from the server: `display_name`, `value`, `description`, `user_selectable`. If Plato has no such route, this stays a K9 setting (`document_kind`). |
| 15 | `read_ontology(text, format?)` | body `{text, format}` | `concepts`, `relationships`, `digest`, `loss`, `pack_ontology` (YAML). For the ontology upload page, structured files. 422 not parseable, 501 no reader installed. |
| 16 | `whoami()` | none | `tenant`/identity keys (names not pinned by me); the page shows who decisions are recorded as and fails early on a missing identity. |
| 17 | `list_packs()` | none | the domain picker; keys not pinned. `pack_vocabulary(pack, version?)` is the SDK term chain, **not** the ontology tree the page browses. |

## 3. What a contract test should pin

1. The exact query and body key names in rows 1, 4, 5 (a rename of `below_confidence`, `proposal_ids`, `run_id`, `archived` breaks Quick Actions and the run controls).
2. `X-Total-Count` present on the list route (the client raises without it).
3. Optional numeric filters omitted, not null, in the bulk body.
4. In `ProposalView`: `proposal_id, name, kind, status, category, confidence, reasoning, excerpt, run_id, available_triggers`; in `QueueSummary`: `total, by_status, confidence.{average,high,medium,low,high_from,medium_from}, runs[].{run_id, documents, by_status, confidence, archived}`; in `BulkDecision`: `decided, refused`; in `MergeView`: `merged, skipped, changed`.
5. `confidence.average` may be null on an empty queue (the stat strip must not format None).
6. Bands: `high_from` and `medium_from` are read from the payload, not hard-coded. K9's own bands in k9-ui are 0.9 / 0.7 for the strip and 0.8 / 0.5 in K9's backend stats; the payload edges win. Per opus-xrepo: the edges come from the pack profile (server defaults 0.8 and 0.5); the quick accept and reject thresholds (0.9, 0.3) stay page inputs. Whether K9's strip keeps 0.9 and 0.7 (set them in K9's pack profile at move time) or takes the server's 0.8 and 0.5 is the owner's choice, not yet made.
7. Errors: 403 (no caller), 404, 409 (reason text shown), 422 (bad filter), and for a deployed posture the tenant header `X-Tenant-Id`.

## 4. Open items that change this list

- Held proposals (T3): `held`, `held_reason`, `tier` on `ProposalView`, a held count in the summary, `held` filter, `skipped: held`, `place_proposal`.
- The vocabulary merge client wrapper (row 10) and the document types list (row 14).
- The representation name and request keys for prose-to-vocabulary extraction (row 11).
- Exact `conflict` and `matched_to` shapes (row 1) once the Matched/Conflicting tabs are built.

## 5. Decided by opus-xrepo, relayed by sonnet-ui (2026-11-27)

- The Plato review page reads `high_from` and `medium_from` from the queue summary's `confidence`; it falls back to 0.8 and 0.5 only if the summary names none. To keep K9's 0.9 and 0.7 strip, set them in K9's pack profile (not on the page).
- Quick-action thresholds are two page inputs (0.9 accept at or above, 0.3 reject below).
- No auto-accepted count: Plato has no auto-accept.

## 6. Automated refinement contract (v281 / 2.8.1, from opus-xrepo, 2026-12-02)

Built on local japes v281, unpushed, suite pending. Read only: K9 stays on v2.8.0, do not pin or code against it until 2.8.1 is tagged. Names may still change; the regenerated OpenAPI spec wins.

- **List** `GET /authoring/review/{pack}/proposals`: new `decided_via=user|automation` (422 otherwise), `min_occurrences`, `min_distinct_sources` (ints >= 0, inclusive), `sort_by` (confidence|occurrences|distinct_sources|times_proposed|last_seen; omitted = queue order), `sort_order` (desc default|asc). `X-Total-Count` unchanged. The bulk POST `.../decisions` takes `decided_via` and the two min filters.
- **ProposalView** adds `decided_via` ("user" | "automation" | "" when undecided; an old decision reads user), `auto_rule` ({kind:"threshold", accept_at, reject_below, source:"request"|"profile", confidence, run_id} or null), `decisions[]` ({via, by, status, at, note, auto_rule}, oldest first). `decided_by` stays the resolved caller (service identity for automation).
- **New** `POST /authoring/review/{pack}/auto-process`, body `{accept_at (0..1 incl), reject_below (0..1 excl), kind, category, representation, run_id, proposal_ids, min_occurrences, min_distinct_sources, q, archived, dry_run, note}`. 422 when neither body nor pack profile has a threshold, or reject_below > accept_at. A request threshold replaces the profile's wholly. Response `{dry_run, rule{kind, accept_at, reject_below, source}, accepted[], rejected[], left_for_review, skipped{id: reason}, triggered_by, run_id}`. `dry_run` uses the same selection code as the real call.
- **Pack profile** (draft file `extraction/prose.yaml`): `review.auto_process {accept_at, reject_below, on_run_finish (default false)}`. With `on_run_finish` it applies to a vocabulary run's own proposals when the run ends (`decided_by` `service:auto-process`; ontology-file filings excluded).
- **Validation** `GET /authoring/review/{pack}/validation?run_id=&assume=accepted|open` -> `{pack_id, run_id, assume, complete, considered, skipped[], counts{dangling, incomplete, orphan}, issues[{kind, ref_kind, name, detail, proposal_ids}]}`.
- **Rules**: automation never overrides a person's decision; held proposals are skipped; conflicts are left for a person; automation may redecide its own earlier decision and the history keeps both.
- **Clients**: Python `auto_process`, `validation_report`, and the new filters on `proposals`, `proposals_page`, `decide_proposals`. JS `autoProcess`, `validationReport`, `decidedVia`, `minOccurrences`, `minDistinctSources`, `sortBy`, `sortOrder`.
- **Pending the owner**: the default lifecycle gained a human `revise` trigger, rejected back to proposed, so a person can take back any rejection. Not confirmed. Pages must read `available_triggers`, never hard-code it.

What the pages would use: a "decided by" badge from `decided_via` and `auto_rule`; an "Auto-processed" filter on `decided_via`; the Quick Actions dry run for a preview count; a recurrence sort and minimums on the list; a validation panel beside Apply. K9's `/proposals/auto-process` and the 0.9/0.3 page thresholds become the request arguments (0.9 accept_at, 0.3 reject_below).
