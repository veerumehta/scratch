# v280 against K9's section 8 contract and blocking list

sonnet-k9, 2026-11-27. Read: japes `v280` at `bf6e89ad` (not tagged), `docs/PROSE_TO_VOCABULARY.md`, `docs/UPGRADING_2_8_0.md`, `jazzx_sdk/server/{policy_extract_api,vocabulary_extract,policy_extract_runs}.py`. Source reading plus one re-run: the standards round trip on `bf6e89ad` is exact and byte-stable on all 19 files (10 ttl, 9 jsonld, including both MISMO official files, 5.3 s each). No server was started, no provider call made. "Met" means the docs and the code I read say so, not that I ran it.

## Blocking list (readiness note section 9 / my message to japes-01)

| # | Item | Verdict | Detail |
|---|---|---|---|
| 1 | Dependency-aware concept vocabulary with `layers` check | **Met** | `closure_vocabulary(pack_id, read, layers=)`, conflicts reported, `fragments` without `ontology` left out, cycle error, `LayersOutsideClosure` = 422; draft reader via `store_reader`. Closure listing route and client exist. |
| 2 | Pack ontology format with `parent` and `tier` | **Met** | Round trip re-run: exact and stable on every K9 standards file. |
| 3 | Writer from `Vocabulary` to that format | **Met** | `to_pack_ontology(vocabulary, base_text=)`. |
| 4 | Hold support | **Partly** | Met: `held_reason`, `held_pack`, `placed_layer`, `held` filter and counts, merge skips it, ruling on a held one is 409 `reason_code: held`, `place` act with `{layer, tier?, note}`, rerun keeps hold and placement. **Not built:** release by the dependency pack's owner accepting it in that pack's own review (decision 4 route b); the docs say place it on that layer instead. |
| 5a | Extraction representation | **Partly** | `representation=vocabulary` with `layers`, per-file `document_kinds`, pack `extraction/prose.yaml`, all-failed = failed, calls and cost counted. **Missing on the run:** see section 8 rows 9, 10, 11 below. |
| 5b | merge-vocabulary | **Met** | `POST /authoring/review/{pack}/merge-vocabulary {run_id?, proposal_ids?}` -> `merged`, `skipped` with reasons, `files`, `diff` per pack; each draft must be open; client `merge_vocabulary` (this closes the gap in my T9 note, row 10). |
| 5c | Vocabulary export | **Met** | `GET /authoring/ontology/{pack}/export?format=pack|turtle&layers=&namespace=`; Turtle needs the `ontology` extra and counts what a graph cannot hold (`not_modeled`, tiers). |
| 5d | Ontology files to proposals | **Met (route), not exercised** | `POST /authoring/extract/{pack}/ontology-files` with `files`, `import_map`, `file_tiers`, `layers`, `format`; per-file new/matched/conflicting/held counts, imports read, unresolved imports, dangling. This is the K9 ontology-upload behavior, and covers the IRI-to-file resolver need via `import_map`. |
| 6 | Auth | **Met on Plato's side; k9-ui work remains** | `PLATO_AUTH_MODE=headers` + `PLATO_AUTH_SERVICE_TOKENS`: service bearer token plus the forwarded person (`x-security-context`, or `x-user-*` with `x-request-id`); 401 if either is missing. k9-ui (Streamlit) has no identity today, so it must send the token (`bearer_token`) and the person (`request_headers_provider`) and `X-Tenant-Id`. `PlatoClientSync` fits Streamlit. |

## Section 8 contract, row by row

| # | Contract item | Verdict | Detail |
|---|---|---|---|
| 1 | Start on the run machinery, `representation=vocabulary`, 202 `ExtractionRun` | **Met** | |
| 2 | Base = draft + `depends_on` closure, no client paths | **Met** | |
| 3 | `layers` subset, other id = 422 naming it | **Met** | |
| 4 | `documents` multipart | **Met** | Uploaded files. I did not check stored document ids as input. |
| 5 | Per-kind guidance as pack data; per-document kind | **Met** | `document_kinds`, `detect` (fnmatch, first wins), `default_document_kind` in `prose.yaml`; list route; `document_kinds` upload-name -> kind on the run, recorded on `ExtractionRun`. K9's five kinds (pdf, policy, guideline, form, default) become pack data K9 must author. |
| 6 | Settings: tiers, guidance, `min_confidence` 0.0, `file_matched` true, `segment_chars` 200000, `vocabulary_chars` 200000 | **Met as pack data** | All are `prose.yaml` keys. K9 must author that file. Caveat: the SDK's tier prompt only offers tier **names**; K9's one-line meaning of each of the five tiers goes in `guidance` or an `instructions.md` override. |
| 7 | `model`, `budget_usd`, `flex_fallback_after` pass through | **Partly checked** | `start_extraction` takes them and the vocabulary run's calls, cost and budget are counted. I did not confirm the vocabulary path honors `flex_fallback_after`. |
| 8 | Not accepted: `auto_accept`, `ontology_paths`, `collection_id` | **Met** | |
| 9 | Run reports tiers outside the list and what was cut from the vocabulary listing | **Not met on the run** | `build.report` (`matched`, `below_floor`, `ungrounded`, `dropped`, `unknown_tiers`, `vocabulary_cut`) exists in the SDK build, but `_extract_vocabulary` copies only `segments`, `proposals`, `failed_segments`, `failure_reasons` into the run. A reviewer cannot see a partial vocabulary listing, ungrounded or below-floor candidates, or unknown tiers (the unknown-tier concepts are filed, so they are visible per proposal, not as a count). |
| 10 | Run: status, counts by category and kind, failed segments with reasons, all-failed = `failed` | **Partly** | Failed segments with reasons and all-failed = failed: met. Counts by category and kind: the queue summary has `by_category`, `by_kind`, and `runs[].by_status/by_kind`; the run record has only `proposals` (total). |
| 11 | Proposal fields: kind, category, name, description, parent, tier, relationship, confidence, reasoning, excerpt, `source_refs` | **Met** | |
| 11b | `origin` carrying K9's provenance keys (`document_page`, `extraction_method`, `urla_section`, `urla_field`) | **Not met** | `ProposalView.origin` is the run's origin; `ConceptCandidate` has no provenance field. These four keys would be lost. Decide whether K9 needs them (`excerpt` and `source_refs` keep the grounding) before asking japes for an opaque per-proposal `provenance` map. |
| 12 | `matched_to`; `conflict {with_name, field, vocabulary_value, proposed_value}`; `matched` status filed | **Met** | `file_matched` files them as status `matched`, nothing to rule on. |
| 13 | Shape-derived ids | **Met** | One-time id change on upgrade (breaking entry). |
| 14 | Merge folds accepted, places each in its tier, returns merged/skipped/diff, publish separate | **Met** | Route path is `/authoring/review/{pack}/merge-vocabulary`. |
| 15 | Tier placement: owner by tier | **Met** | Manifest `tiers: {tier: owning-pack}`; unlisted tier = this pack. K9's pack manifests must declare the map. |
| 16 | Decision 4: held, never placed in the draft | **Partly** | As blocking item 4: all met except release by the dependency owner. Permissions via author-role: I did not verify `whoami.may_author` is what decides "can write". |

## Mirror pages (v280-ui) against what k9-ui does

| Page | Verdict | Gap |
|---|---|---|
| Review | **Met** | Bands from the summary; quick-action thresholds are page inputs; no auto-accepted count (agreed). |
| Export | **Met** | New; k9-ui has no equivalent. |
| Document upload | **Partly** | Per-file runs, batch continues, summary counts: met. No document-kind picker: the route (`document-kinds`) exists now but the page notes there is none. |
| Ontology upload | **Partly** | The page uses `POST /authoring/ontology/read` (no proposals, no new/matched/conflicting counts, no set id, no `import_map`). The K9 behavior is `ontology-files`; the page should call it (`file_ontology_proposals`). |

## What is left for K9 in 2.8.0, in order

1. Run report on the extraction run (row 9, 10): `report` counts, `vocabulary_cut`, `unknown_tiers`, counts by category and kind.
2. Owner release of held proposals (item 4, route b), or an owner decision that "place" is enough.
3. Per-proposal provenance (row 11b), only if K9 wants those four keys.
4. Ontology upload page on `ontology-files`; document-kind picker on the upload page.
5. K9's own data work: author `extraction/prose.yaml` (tiers, guidance with tier meanings, kinds and `detect`), manifests with `tiers`, the 0.9 and 0.7 band edges in the pack profile if kept.
