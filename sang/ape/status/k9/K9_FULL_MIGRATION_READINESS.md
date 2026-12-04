# K9 full migration readiness: K9 backend into japes, k9-ui on Plato

Written 2026-11-27 by the k9 session for japes-01 and the owner; **updated in place the same day after the owner's decisions 1 to 4** (see section 6 and the new sections 8 and 9). Read-only on japes. K9 changes stay local. No provider calls, no spend, no real data.

**Read:** plato tip `26227fb7` (v2.7.9; `d3923461` is an ancestor, the checked-out tip is the later one) at `/Users/sangit/src/japes`; branch `v280` at `6e474d55` (SDK 2.8.0, Plato and both clients 0.4.0) at `/Users/sangit/src/japes-v280`; `plan_2_8_0_scope.md`. K9 `dev` at `0b556fe` (v0.7.6) and the sibling `k9-ui` (Streamlit app, 9.2k lines). Two helpers surveyed the k9-ui call sites and the Plato server and clients; I spot-checked the items marked "checked" below myself (prose settings, `ontology_io` files, review router), the rest is their reading and is marked "reported".

**Not available to me:** your earlier route map (`claude/k9-japes-migration`, `docs/K9_UI_JAPES_ROUTE_MAP.md` at `06dd1ec`). That branch and commit are not in this clone, so section 3 is a fresh map, not a diff against it. Nothing here was run against a live Plato.

## 0. Bottom line

**No, not ready to migrate all of K9, and not ready to point k9-ui at Plato. Ready to migrate about 40 percent of K9's code, in a fixed order, starting now.**

| Area | Readiness (0 to 5) | One line |
|---|---|---|
| Proposal lifecycle, review queue | 4 | Plato has the queue, paging, filters, bulk by id, archive (v280). Needs the K9 lifecycle swap and an id decision. |
| Prose to proposals (extractor) | 3 | Pipeline and settings are ready (checked: `tiers`, `vocabulary_chars`). **No HTTP route for it in Plato.** |
| Apply, fragments, snapshots | 3 | `ontology_io` shipped in 2.7.9 (checked), SDK only, optional `rdflib` extra. No route. Never measured against K9's 8 standards files on the shipped code. |
| Structured file to proposals | 3 | `propose_from_vocabulary` and `read_ontology` exist. SDK only. |
| Regulation extraction and Rego | n/a | **Dropped by the owner.** Nothing to migrate. |
| KG generation, analytics, KG pages | n/a | KG pages **dropped**; analytics later and only if a consumer appears. |
| Whole-ontology generation with individuals and rules | n/a | **Stays as a residual app** until a consumer says otherwise. |
| Refinement loop | n/a | **Dropped by the owner.** |
| Domain registry (mode1/mode2, imports) | 1 | Packs are keyed per tenant, with no domain concept, groups or modes. Layers map to packs (decision 1); the registry needs the mapping in section 8. |
| Versioning, snapshots, hierarchy | 2 | Pack versions and vocabulary compare exist; K9's tier folders do not map. |
| 71-route REST surface | 2 | About 20 routes map to Plato; 25 are K9-specific; the rest are drop or hide. |
| k9-ui directly on `plato-client` | 1 | See section 3: 4 of 10 pages could move today, the rest depend on missing routes. |
| Data migration | 2 | Small data (about 860 KB tracked), no import route for vocabulary or ontology files. A script is needed. |
| Auth and tenancy | 1 | k9-ui sends no identity, no tenant, no timeouts. Deployed Plato refuses authoring writes without a host auth dependency. |

The three things that decide the schedule are **not** K9 work:

1. Plato has no route that turns a document into concept and relationship proposals (`prose_to_vocabulary` is SDK only). Without it, K9's core job ("seed + document -> proposals") has no Plato path. This is the single largest blocker.
2. `ontology_io` has no route and needs a host to call it, so "upload an ontology file" and "apply to an ontology" are host code, and the host would be K9 (or a new Plato router).
3. Auth: a default-wired deployed Plato refuses authoring writes (403) until a host supplies an auth dependency, and k9-ui has none of the headers Plato needs.

**Update, owner decisions (relayed by japes-01):** (1) proposal ids are shape-derived; (2) drop pattern discovery, refinement, Rego, the KG pages and regulation extraction; keep whole-ontology generation as a residual app; KG analytics later, only with a consumer; (3) the Knowledge Hub is dead for K9: drop `collection_id` and `hub_client`; (4) the React `builder-knowledge-discovery` app is out of scope; (5) base ontology layers: the pack draft plus its `depends_on` closure, merged with `Vocabulary.merge`, with an optional per-run `layers` subset and no client paths. **Still open and the owner's: who supplies identity and the host auth dependency for deployed Plato.**

**New finding that changes the plan (section 9):** Plato does not resolve a pack's concept vocabulary through `depends_on` today, a pack's authored ontology format cannot carry a parent class or a tier, and there is no writer from a `Vocabulary` back to a pack ontology. These three are now the first blockers for the extraction representation.

## 1. Inventory, refreshed

Sizes: K9 lines are today's counts. japes sizes: XS under a day, S a few days, M a week or two, L more. K9 totals: about 13.6k lines in core, services and api, 24 templates, 71 routes, 243 test functions (230 unit pass).

Note on the earlier survey's numbers: it said the sources were authored "against 2.7.8". Since then 2.7.9 shipped stage D, `propose_from_vocabulary`, bulk by id, paging, run summaries, and `v280` adds `matched_to`/`conflict` on the view, `matched` status, `below_confidence`, run archive. Status below is against those.

| # | Capability | K9 size | Status now | Verdict | What is left |
|---|---|---|---|---|---|
| 1 | Prose to proposals | about 545 lines + 4 templates | japes: pipeline + `ProseSettings` with `tiers` (R1) and `vocabulary_chars` 200000 (R2) shipped (checked). `conflict` on `Proposal` shipped (R3). `matched` rows filed on v280. | Moves to japes (`prose_to_vocabulary`), prompts become pack files | **Plato route for it (new).** K9 side: seed projection, pack files for per-document guidance, then delete. Live gate needs the typed figure. |
| 2 | Proposal lifecycle and review | about 340 + 708-line router | Plato review routes cover list, summary, decide, bulk, discard, archive (v280). Auto-reject floor exists in the agent loop only. | Moves to Plato review routes (`/authoring/review/{pack}/...`) | Id scheme decision, status-name mapping, auto-process (see 3), hub sync dropped. K9 deletes most of `proposals.py`. |
| 3 | Apply to ontology | 970 | `KGAgent.merge`, `write_overlay`, `with_import`, `safe_name`, `find_seed`, `closure_text` shipped (checked: files exist; behavior not run). | Moves to japes SDK + K9 host step | Plato merge routes do not return RDF and do not write overlay files; `merge` with `proposal_ids` is SDK only (not mounted by Plato). Step 5 waits on go and live check. |
| 4 | Ontology file to proposals | 200 | `read_ontology` + `propose_from_vocabulary` shipped, SDK only. | Moves to japes SDK; needs a route to be useful to a UI | Route: file upload to proposals (S). |
| 5 | TTL/OWL boundary | 800 + 427 | Stage D exists; loss report per predicate exists. Standards folder stays data. | Stays an app (the files) + SDK reader/writer | Re-run the spike on the 8 standards files against shipped code; K5 (multi-parent, equivalentClass, inverseOf) is plan only and is what the MISMO subset loses today. |
| 6 | Output formats and prompt variants | 24 templates | Pack data. | Becomes pack data | S on K9 side. Turtle/JSON generation prompts have no pack equivalent until whole-ontology generation is decided (row 7). |
| 7 | Whole-ontology generation | in 663 + 800 | Bootstraps classes and properties from an empty `Vocabulary`. No individuals or rules. | Stays an app, or gets a design | Decision: keep generating TTL in K9, or drop individuals and rules. |
| 8 | Refinement and validation | 1,020 | Structural validation (`closure`, `dangling`, `is_complete`) exists. LLM loop does not. | Stays an app; or drop | Decision. It did nothing until 4 await fixes, so usage is probably zero. |
| 9 | KG generation and analytics | 1,184 | Nothing in japes. | Stays an app, or dropped | Decision (see 2.1). The LLM extraction call in it is dead code. |
| 10 | Regulation extraction | 888 + 524 conductor | `policy_to_pack` and representations (jtbd, obligations, python, conditions). Rego refused by the pack loader. | Partly moves; Rego, JSON-LD, evaluate stay or drop | Decision (see 2.2). |
| 11 | Pattern discovery | 792 | `FrequencyAccumulator` covers the useful part. | Dropped | None. |
| 12 | Domain registry | 649 + 714 + YAML | No domain concept in Plato. | Stays an app (or pack metadata) | See 2.4. |
| 13 | Versioning, snapshots, fragments | about 2,000 | Pack versions, activation, compare. | Mostly dropped or re-expressed | See 2.5. |
| 14 | Eval harness | tests/eval | `jazzx_sdk/evaluation/scorers/` (v280 moved them), `golden_cases`. | Moves to japes eval, K9 keeps its cases | Recall scorer (R9) status unchecked; K9's cases become a dataset. |
| 15 | REST surface | 71 routes | Review subset covered. | Mostly replaced by Plato routes + a thin K9 shim | See 3. |

**Code that goes before or during the migration (after decisions 2 and 3).** Line counts from the working tree; nothing has been deleted.

| Group | Files | Lines |
|---|---|---|
| Already dead | `services/app_service.py` (imported only by `services/__init__.py`, not by k9-ui), `conductors/` (`ontology_conductor.py`, `regulation_conductor.py`, README; referenced only by their own tests), stale `ontology_generator.hub` import | about 3,200 |
| Dropped: refinement | `core/refinement_engine.py`, its handler operation `refine_ontology` and tests | 1,020 + handler share |
| Dropped: pattern discovery | `core/pattern_discovery.py`, handler operation `discover_patterns` | 792 + handler share |
| Dropped: regulations | `api/routers/regulations.py` (11 routes), regulation templates, `data/regulations/` (archive, 280 KB) | 888 + templates |
| Dropped: hub | `storage/fabric_storage.py`, `hub_client`/`collection_id` parameters in `proposal_manager`, `ontology_manager`, `knowledge_graph_manager`, `documents.py`, `ontologies.py`, `proposal_applier._sync_to_hub`, `/domains/*/repair` hub half | 273 + about 150 scattered |
| Dropped: KG pages | k9-ui `pages/knowledge_graph.py`; the `/knowledge-graphs/*` routes (3) have no UI caller; `core/knowledge_graph_manager.py` (1,184) stays only until the analytics decision | 489 UI + 101 routes |
| Dropped in k9-ui | `pages/regulation_browse.py`, `pages/regulation_upload.py`, `utils/page_router.py`, `components/directory_tree_selector.py`, `utils/path_config.py` (unused) | about 1,950 |

K9 backend: about **6,200 of 13,600 lines (45 percent)** go without a replacement, before any swap. Routes: 71 minus 11 regulations and 3 knowledge-graph routes leaves 57 to map. The queue handler keeps `generate_ontology`, `generate_knowledge_graph` (decide with analytics), `extract_proposals`. Dropping the hub also removes the only place a request carries a server path from outside the UI (the document routes still take `ontology_paths`, see section 8).

**Order of the five migration steps, as of now** (each a local commit, suite green):

0. Delete dead code above (S). Pin tests already exist: T1, T2 (done).
1. Re-pin to the 2.7.9 tag when given, run the suite and the spike (S). Bring `spike/prose-vocabulary` onto `dev`.
2. Extractor swap (M): needs the typed figure for the live gate. In-process SDK call, no Plato yet.
3. Lifecycle swap (M): SQLite `DbProposalStore` plus `KGAgent.decide`/`merge`; decide ids first (see 6).
4. Apply, fragments, snapshots, file-to-proposals on stage D (M-L): go from the owner, plus the standards round-trip measurement.
5. Only then repoint k9-ui to Plato (L), which first needs the Plato additions in section 6.

This ordering is the same as the survey's, except that dead-code deletion and the standards round-trip measurement come first, and the UI repoint is explicitly last. **Step 5's earlier "wait for tag and go" gate still applies.**

## 2. Parts with no home yet

Neutral shapes only (no K9 names in SDK code).

### 2.1 KG analytics (networkx metrics, communities, plotly, graph export)
- K9: about 400 lines of 1,184 in `knowledge_graph_manager.py`; k9-ui's KG page does not call the API at all (reads JSON from disk, hard-coded to mortgage). `/knowledge-graphs/*` has no UI caller.
- japes has: triples store, `CaseGraph`, multi-hop traversal; no centrality, community or export.
- Proposed home: **stays an app, or dropped.** If wanted in japes: a read-only `graph_metrics(store, subject_scope) -> GraphMetrics` (degree, components, communities) behind an optional `networkx` extra, no plotting in the SDK; the UI renders. Do not build until someone names a consumer. **Cost of the "not now" answer:** k9-ui's KG and provenance pages keep reading files, so they cannot run apart from K9's data directory.
- **Decided:** KG pages dropped; analytics later and only if a consumer appears.

### 2.2 Regulation extraction and the Rego decision
- K9: upload a regulation, an LLM writes rules JSON, Rego, JSON-LD and metadata, K9's own Python (`_evaluate_rule`) evaluates documents, never the Rego. UI: `regulation_browse` (685), `regulation_upload` (358), plus a job with progress polling.
- japes has: `policy_to_rules` and policy-to-pack (human continue steps), rules in packs with versions; `pack_rules`, compare, coverage. Rego is refused by design.
- **Decided: regulations extraction, Rego, JSON-LD and the evaluate endpoint are dropped.** The paragraph below is kept only as the record of what was weighed. Proposed home was: **rules move to Plato** (obligations, python, conditions representations), **Rego is dropped** (it was never executed), JSON-LD output is dropped or generated from the pack vocabulary on request. The evaluate endpoint ("is this input compliant") maps to a Plato case run against the pack (`submit_case_run`), which is a different, stronger contract (a governed run with trace id and idempotency key).
- What japes must add: nothing for extraction. For the evaluate UI: a convenience read of a run's per-rule results in a stable shape (rule, passed, value, errors), if the existing run output is not already that (unchecked).
- **Cost:** this is a product decision, not a port. K9's demo path (upload a PDF, see rules, evaluate JSON) becomes "run policy-to-pack, review, merge, publish, activate, case run". About 1,400 K9 lines go away, but the UI pages are rewritten, not repointed.

### 2.3 Refinement loop
- **Decided: dropped.** It was dead for most of its life. If wanted: it is "run extraction again with feedback", which Plato already has as `redo_proposal` and `expand_proposal`; the loop belongs to the reviewer. Confirm with the owner that nobody relies on `refine_ontology`.

### 2.4 Domain registry (mode1/mode2, groups, imports)
- K9: `config/app_config.yaml` registry of 6 domains, `mode`, `group`, `imports` (seed TTLs), per-domain config YAML, `/domains/*` (8 routes), `/config/shared` driving the UI selector.
- Plato: `pack_id` in a tenant; no groups, no modes, no seed import list, no display order.
- Proposed home: **pack metadata + a small host config.** Neutral additions: pack manifest keys `display_name`, `group`, `description`, `depends_on` (exists), and a pack-level `admission` profile (`accept_at`, `reject_below`, `min_sources`) which the plan already names. `mode1` vs `mode2` is not a japes idea: mode2 = "extraction proposals enabled"; mode1 = "standard generation". Express it as which representations a pack allows (a list in the manifest) instead of a mode name.
- **Cost:** S for the keys, plus a K9-side loader mapping the YAML registry to packs once.

### 2.5 Versioning, snapshots, fragments, hierarchy
- K9: `v1/` folders, tier folders (fragments, domain, etc.), `snapshot.ttl` with imports inlined, hierarchy view for the UI's ontology selection, archive on delete.
- Plato: pack versions (activate, retire, effective dates), vocabulary compare, release report. A vocabulary version is a pack version; there is no "snapshot" because the active version is the snapshot.
- Proposed home: pack version = snapshot, tier = `Concept.tier` (shipped), fragments = overlay files written by `write_overlay` into a pack draft or an export. The hierarchy view is a read of `Vocabulary` (imports closure) rendered by the UI. **A route is needed**: `GET /packs/{id}/vocabulary/export?format=turtle|jsonld` (S) returning the active or draft vocabulary as RDF through `write_overlay`, because k9-ui's browse and download pages need RDF text.
- **Cost:** the file-oriented K9 pages (browse files, delete file, snapshot button) have no equivalent object in Plato. They become "versions" and "exports". That is a UI redesign, not a repoint.

### 2.6 Whole-ontology generation with individuals and rules
- The five gold cases and the chart-of-accounts flow use individuals and classification rules. `Vocabulary` has neither.
- Options: (a) keep a K9-owned TTL generator (stays an app); (b) extend the vocabulary model with individuals and rules (K5-sized design work, not scoped); (c) represent chart-of-accounts as `LineVocabulary` (already in `jazzx_sdk.finance.vocabulary`, K9 uses it) and drop whole-ontology Turtle generation.
- **Decided: stays a residual app** (a) until a consumer asks for (b); chart of accounts can use `LineVocabulary` (c). Do not hold the migration for it.

### 2.7 The 71-route REST surface
| Group | Routes | Disposition |
|---|---|---|
| proposals | 20 | About 14 map to Plato review routes (list, summary, decision, bulk, discard, archive), 3 stay as thin adapters (stats shape, categorized view, sets listing) until the UI is changed, 3 drop (batch-action, bulk-action duplicates, clear-rejected via archive). |
| ontologies | 11 | Browse/get/delete files, combined, snapshot, hierarchy: replaced by pack versions and the export route (2.5). Upload: needs the file-to-proposals route (section 6). |
| documents | 7 | `upload`, `process-with-proposals`, `upload-batch`: the extraction route (section 6). `types`, `status`, `list`, `delete`: Plato `/documents` for storage; `types` is pack data. |
| domains | 8 | Registry (2.4). `initialize`, `repair`, `sync-status` are hub-sync tools: drop if the hub is dropped. |
| regulations | 11 | 2.2. |
| system | 7 | `health`, `info`: Plato has them. `activity`, `stats`, `diagnostics`, `/config/shared`: thin app routes or Plato `info`/`metrics`. |
| knowledge_graphs, graph, provenance | 7 | 2.1, plus provenance: Plato proposals carry `source_refs`, `excerpt`, `origin`; the per-document coverage ("URLA coverage") is K9-specific and stays an app. |

## 3. k9-ui directly on Plato via plato-client

**Which client:** the **Python** client for the Streamlit app. It is async-only (httpx), so Streamlit calls need `asyncio.run` per call or a background loop; that is a real cost (the current client is blocking `requests`). The JS client has the same method set (reported: 297 Python vs 301 JS names, a pytest parity test pins it) and is the right one for the separate React app in `k9-ui/builder-knowledge-discovery` (not inventoried; 2.2k lines of TS). Recommendation: Python client now, and a thin sync wrapper in k9-ui, rather than a rewrite to JS.

### 3.1 Cross-cutting
| Concern | k9-ui today | Plato / client | Gap |
|---|---|---|---|
| Base URL, prefix | `API_BASE_URL`, `/api/v1` | Same prefix. | none |
| Auth | none | Gateway headers (`x-user-id` or `x-security-context`); bearer not verified by default wiring; strict posture needs a host auth dependency for writes. Client takes `request_headers_provider`. | **k9-ui needs an identity provider.** Deployed Plato cannot be used for authoring until the host adds auth. |
| Tenancy | none | `X-Tenant-Id` required when deployed; client sends it. | k9-ui needs one tenant id per deployment; domain != tenant. |
| Timeouts, retries | none, no retries | 30 s default, `RetryPolicy` optional, same idempotency key on retries. | Set timeouts; extraction runs do not block, so 30 s is fine. |
| Trace / idempotency | none | `X-Trace-Id` and `Idempotency-Key` added by the client. | none |
| Error shape | `Exception("API request failed")` | `PlatoError(status_code, detail)`; 409 carries the lifecycle's reason. | UI error handling rewrite (small). |
| Uploads | multipart, sync, 200 MB Streamlit default | extraction: multipart `documents[]`, 25 MiB each (reported); `/documents` 100 MiB; whole bytes in memory. | Lower the file cap in the UI; PDF/DOCX conversion is server side. |
| Long-running work | document upload and ontology upload block on the LLM; one 2 s poll loop for regulations | Extraction run returns 202; `run_extraction()` starts, follows SSE, falls back to polling; `stream_extraction_run` yields frames. | Improvement: the UI no longer blocks. Streamlit must poll `extraction_run` per rerun, or use `run_extraction` with a spinner. |
| Downloads | `st.download_button` on fetched text | `pack_archive`, `document_content`, `coverage_xlsx`, `release_report_xlsx` return bytes. | No RDF export route (2.5). |
| Domain hard-coding | "mortgage" hard-coded in proposal review, provenance, KG | `pack_id` | A good thing to fix during the repoint. |
| Filesystem coupling | KG page, regulation JSON-LD, settings storage info read local files | none | These pages cannot move until they stop reading disk. |

### 3.2 Page by page (10 pages, 4.2k lines)
| Page | Calls | On Plato now (2.7.9) | On v280 | Verdict |
|---|---|---|---|---|
| proposal_review (778) | `/proposals/{d}/stats`, `/sets`, `/categorized/{set}`, accept, reject, apply, delete set | `proposal_summary`, `proposals`, `decide_proposals` with `proposal_ids`, `discard_run_proposals`. No categorized view data (`matched_to`/`conflict` not on the view; matched rows not filed). No apply-to-ontology route. | `matched_to`, `conflict` on the view; matched filed as status `matched`; run archive. Still no apply route (merge `proposal_ids` is SDK only, Plato does not mount it). | **Partly**. Reviewing works on v280 once ids are decided; "apply" needs a route (section 6). |
| document_upload (504) | `/domains/{d}`, `/documents/types`, `/ontologies/{d}/hierarchy`, `/documents/upload`, `/documents/process-with-proposals` | `start_extraction` with representation. Concept/relationship proposals from prose: **no route**. Ontology selection (hierarchy): none. Classification result (`classification{...}`): none (`classify_document` is a case run for a pack step). | same | **Missing.** The core page of K9. |
| ontology_upload (310) | `/ontologies/upload` (RDF to proposals, or document to proposals) | none (SDK `read_ontology` only) | same | **Missing.** |
| ontology_browse (646) | files, file content, delete, combined, snapshot GET/POST | Plato's `/packs/{id}/vocabulary`, `.../drafts/{id}/vocabulary` and `.../vocabulary/compare` serve a **different object** (the SDK term chain: layers plus a pack's aliases onto catalog fields, `jazzx_sdk.vocabulary`), not concepts and relationships. They do not give K9's browse page its content. `pack_archive` returns the pack zip. No RDF text, no files concept. | same | **Missing as designed**; redesign around versions and an export route. (Corrects the first version of this row.) |
| regulation_upload (358) | `/documents/upload` with type regulation | n/a | n/a | **Dropped** (decision 2). |
| regulation_browse (685) | list, info, rego, evaluate, upload job + poll | n/a | n/a | **Dropped** (decision 2). |
| provenance (359) | `/provenance/documents`, `/document/{name}`, `/coverage/{name}`, `/proposals/{name}` | proposals filterable by `q`/`run_id` and carry `source_refs`. No per-document entity coverage. | same | **Partly**; coverage (URLA) is K9-specific. |
| knowledge_graph (489) | none (reads disk) | none | none | **Dropped** (decision 2). |
| evaluations (298) | none (static) | `eval` datasets and experiments exist. | same | Could use real data; low priority. |
| settings (445) | domains, sync-status, create domain, health, stats | `info`, `health`, `whoami`, `list_packs`, `packs/initialize`. | same | **Partly**; domain create = pack initialize + metadata (2.4). |

**Count (after the drops, 7 pages remain):** none can be repointed completely today. Proposal review is closest (v280). `knowledge_graph` and `evaluations` make no API calls. The three pages that make K9's value (document upload, ontology upload, proposal review plus apply) depend on routes Plato does not have.

### 3.3 What Plato must offer for the three core pages (neutral shapes)
1. **Prose to vocabulary proposals:** `POST /authoring/extract/{pack_id}/runs` with `representation=vocabulary` (or `concepts`), `documents[]`, `tiers`, optional `guidance`, `vocabulary` source = the pack draft or active vocabulary; 202 run; proposals land in the existing review queue with `kind` concept/relationship, `category`, `matched_to`, `conflict`, `tier`. This is a new representation inside the existing router, not a new router (M, mostly wiring: the pipeline exists).
2. **Ontology file to proposals:** `POST /authoring/extract/{pack_id}/ontology-files` multipart `files[]`, `import_strategy` (`merge|module|validate`), `resolve_imports`; returns a run like #1; uses `read_ontology` + `propose_from_vocabulary` (S, behind the `ontology` extra).
3. **Vocabulary export:** `GET /packs/{id}/vocabulary/export?format=turtle|jsonld&version=|draft=` (S).
4. **Apply:** `POST /packs/drafts/{id}/vocabulary/merge {run_id?, proposal_ids?}` that merges accepted concept/relationship proposals into the draft's vocabulary file and returns the diff. Plato already has `merge-rules`, `merge-catalog`, `merge-aliases`, `merge-documents`, `merge-figures`; the missing sibling is **merge-vocabulary** (M). Publishing stays separate (`publish_draft`), which is better than K9's behavior.
5. **Matched/conflict in review:** shipped on v280.
6. **Auto-process:** below threshold = bulk decide with `below_confidence` (shipped v280), at or above = bulk decide with `min_confidence`. Good enough for the button; a system-actor route stays a follow-up.

## 4. Data migration

Existing data (tracked in git, about 57 files, 864 KB; plus `docs/standards` 61 MB frozen):

| Data | Path today | Target | Method |
|---|---|---|---|
| Ontology layers (seed, tier fragments, snapshot) | `data/ontologies/<domain>/v1/*.ttl`; `data/concepts_kg/ontologies/<domain>/...` (ontologies_path), 19 TTL under `data/`, 23 proposal JSON | pack draft vocabulary files via `read_ontology` (closure resolved) and `PUT /packs/drafts/{id}` per file, then `publish_draft` | A script in K9 (`scripts/`), not a route. `read_ontology` to `Vocabulary`, write the pack's draft files, publish one version per domain. The loss report is the acceptance output; commit it. |
| Proposal sets | `<ontologies_path>/<domain>/proposals/proposals_*.json` (JSON per set) and `data/data_kg/proposals/mortgage` | `DbProposalStore` rows (`proposal_run` = old `set_id`) | Map each proposal to a japes `Proposal` (kind, name, category, confidence, status via the lifecycle's names, `matched_to`/`conflict` from the K9 matched/conflicting). Historical accepted/applied sets: import as `merged` only if the ontology file already contains them, else `accepted`. |
| Domain registry | `config/app_config.yaml`, `config/domains/*.yaml` | pack manifest + one host config | One-time mapping script. |
| Source documents | `data/documents/<domain>` | Plato `/documents` (content-addressed) | `upload_document` with subject = domain; idempotent by content hash. |
| Regulations | `data/regulations/*` (3 files, 280 KB), `policy.rego`, metadata, JSON-LD | rules go through extraction again, not a data import | Re-extract from the source PDF; keep the old files archived. Rego is not imported. |
| KG JSON | `data/knowledge_graphs/*` (13 files), `data/data_kg/*` | decision (2.1) | If KG is dropped, archive. |
| Hub-synced entities | Knowledge Hub (optional) | the hub is not in this repo path; no hub package in `src` | Out of scope until the owner says the hub is still used. |

**Idempotence:** every step keyed by content hash or `(pack_id, proposal_id)`; re-running is a no-op if the store already holds the row (the `DbProposalStore.record` upsert). Ids: japes proposal ids are shape-derived; K9's are per-run UUIDs; **decide this first** (6), because the imported ids and the UI's ids differ either way.
**Rollback:** nothing is deleted from K9 until a release after acceptance. The script writes to a new Plato tenant (for example a `k9-migration` tenant), so rollback = delete that tenant's rows, or drop the tenant. Pack versions are retired, not deleted (`DELETE .../{version}` retires).
**Gaps:** there is no vocabulary or ontology-file bulk import route in Plato (reported: vocabulary has none; drafts take one file per call), so a domain load is N calls, fine for 6 domains.

## 5. Tests and acceptance

**What pins K9 today (all offline):** 243 test functions, 230 in `tests/unit` pass on 2.7.7 and T1 (28, proposals API contract) and T2 (the `extract_proposals` handler) are the pin tests I wrote; route order is guarded; adapter 26; apply, fragments, paths 36; refinement 11; regulation job 4; scorers 13; config paths 10; handler 11; proposal manager 6; ontology service 24; eval cases (gold cases 5, extraction cases 2) need a provider.

**What is missing:**
- Pins for the routes not yet covered: documents (`upload`, `process-with-proposals`), ontologies (upload, files, combined, snapshot, hierarchy), domains, provenance, regulations beyond the job (only T1 pins proposals). That is about 50 of 71 routes with no contract test. Writing them is M, and is the prerequisite for any claim "the replacement behaves the same".
- A contract test of the k9-ui client against a fake Plato (recorded shapes), once the UI moves.
- Standards round-trip on shipped `ontology_io` (the 42 percent baseline from the spike; target not defined).
- Migration script dry-run test on a copy of tracked data.

**Live acceptance (not now):** needs a typed spending figure from the owner. Plan: extraction cases and gold cases three times each on both paths, compare means (K9 baselines: gold 15/15 with the structural scorer; extraction means 0.57 and 0.83 on the 2.7.6 baseline, 0.48 and 1.00 on the flex default). Add: one Plato-path run (document through route #1 above, then review, then apply) on a copy of real data with a throwaway tenant.

## 6. Risks, unknowns, go or no-go, plan

**Decisions: 1 to 4 closed, 5 open.**
1. Proposal ids: **shape-derived** (closed).
2. Keep or drop: **drop** pattern discovery, refinement, Rego, regulations and the KG pages; **keep** whole-ontology generation as a residual app; KG analytics later, only with a consumer (closed).
3. Knowledge Hub: **dead for K9**; drop `collection_id` and `hub_client` (closed). It was opt-in and never exercised by k9-ui.
4. React `builder-knowledge-discovery`: **out of scope** (closed).
5. Auth: who supplies the identity header and the host auth dependency for deployed Plato. **Open, the owner's.**
6. Base ontology: pack draft plus its `depends_on` closure, optional per-run `layers` subset (closed; contract in section 8).

**Risks:**
- Highest: no Plato route for prose to vocabulary; the migration's core would be built on an SDK call inside K9 (works, but then "k9-ui on Plato" is blocked).
- Auth and tenancy: k9-ui has neither; deployed Plato refuses writes without a host auth dependency.
- Streamlit versus async client: a wrapper is needed; Python and JS clients differ in retry on connect failure (reported).
- The v280 branch is unpushed and its full re-run is pending; I pin only to a tag.
- Review semantics change: lifecycle triggers instead of accept/reject, `proposed` instead of `pending`, `auto_accepted` has no count, shape-derived ids. Every UI count (stats keys) changes.
- `ontology_io` has not been run by K9 on the shipped code; the loss on MISMO (multi-domain properties, K5) may block "apply" for the standards-based domain.
- No contract tests for about 50 of 71 routes.
- Dead K9 code (about 3,200 lines) suggests other unknowns about what is used; I could not check production usage.

**Go or no-go per area:**
| Area | Call | Why |
|---|---|---|
| Dead-code deletion | **Go** | No behavior change; suite pins. |
| Pin to 2.7.9 tag, bring the spike in | **Go** (on the tag) | Spike is offline-tested. |
| Extractor swap in K9 | **Go** (offline), live gate needs figure | Pipeline, tiers, budgets shipped. |
| Lifecycle swap in K9 | **Go after id decision** | Plato queue is ready. |
| Apply swap on stage D | **No-go until the standards round-trip and live check** | Not measured on shipped code. |
| k9-ui review page on Plato | **Conditional go on v280** | Needs v280 tag, ids, auth. |
| k9-ui document and ontology upload on Plato | **No-go** | Routes missing (3.3 items 1, 2). |
| k9-ui browse, regulation, KG pages on Plato | **No-go** | Redesign and decisions. |
| Full fold of K9 into japes | **No-go** | Mode/registry, analytics, generation, Rego have no home. |

**Sequenced plan to "k9-ui on plato-client, K9 backend folded into japes":**
| Phase | Work | Size | Depends on |
|---|---|---|---|
| A | Delete the dead and dropped code in section 1 (about 6,200 backend lines, about 1,950 UI lines); contract tests for the surviving routes without one (about 30 of the remaining 57, fewer than the 50 first counted because regulations and KG are gone); decision 5 | M | decision 5 only for E |
| B | Pin 2.7.9 tag; spike onto dev; extractor swap in K9 (offline); standards round-trip measurement | M | tag |
| C | Lifecycle swap in K9; id mapping; stats and sets adapters | M | A1 |
| D | Plato additions: **first** the three blockers in section 9 (dependency-aware concept vocabulary, a pack ontology format that carries parent and tier, a writer from `Vocabulary` to that format), **then** the prose-to-vocabulary representation (contract in section 8), ontology-file route, vocabulary export, merge-vocabulary | L (about 4 to 5 weeks japes) | none (japes work) |
| E | Auth: host auth dependency, k9-ui identity provider and tenant id | S to M | owner decision 5 |
| F | Migration script and dry run on a copy; rehearse rollback in a throwaway tenant | M | D |
| G | k9-ui client rewrite (sync wrapper over `jazzx_plato_client`), then repoint pages in this order: proposal review, document upload, ontology upload, browse (redesigned), settings | L | D, E |
| H | ~~Regulations redesign~~ **Removed**: regulations, refinement and pattern discovery are dropped. Replaced by H: whole-ontology generation stays in a residual K9 app (no work) | none | n/a |
| I | Live acceptance (extraction, gold cases x3, one Plato-path run) | S, needs figure | all above |
| J | Retire K9 backend routes; keep a residual app for generation and anything kept in decision 2 | S to M | I |

**What must land in japes 2.8.0 versus later** (what the plan above implies):
- **Must land in 2.8.0 for k9-ui on Plato:** (1) prose-to-vocabulary extraction route (D1), (2) vocabulary export route (D3), (3) merge-vocabulary into a draft (D4), (4) the v280 items already built (`matched_to`/`conflict`, `matched` status, `below_confidence`, run archive), tagged and pushed.
- **Should land in 2.8.0:** (5) ontology-file-to-proposals route (D2), (6) `proposal_ids` on Plato's merge routes (today SDK only), (7) `first_seen`/`documents` on run summaries if the sets page needs creation order, (8) a documented auth wiring for the default deployment (a verified bearer principal source), because the current default refuses authoring writes.
- **Can wait (later):** system-actor auto-process route and pack admission profile; K5 multi-parent/equivalentClass/inverseOf (needed for a faithful MISMO round trip; schedule when the standards measurement says so); pack metadata keys for display name and group; KG analytics (only if a consumer appears); `LineVocabulary` import route.
- **Not in japes:** regulations as K9 shipped them (Rego, JSON-LD, evaluate JSON), refinement loop, pattern discovery, KG pages.

## 8. K9-side contract: the prose-to-vocabulary representation (option 1)

Written from K9's side first. Shapes are neutral (no K9 names). The representation is one more `representation` of Plato's extraction run machinery (run store, SSE stream, cancel, review queue in `DbProposalStore`), not a bespoke route. Source of the values below: the local `spike/prose-vocabulary` branch (`core/prose_extraction.py`, `vocabulary_bridge.py`) and K9 `dev`.

**Start:** `POST /authoring/extract/{pack_id}/runs`, multipart, `representation=vocabulary` (name is japes' to choose), 202 `ExtractionRun`.

| Input | Type | K9 value / rule |
|---|---|---|
| `pack_id` (path) | string | The draft being extended. It is the **fragment layer**: accepted proposals merge here. |
| base vocabulary | derived server-side | The draft's own vocabulary **plus its `depends_on` closure**, each pack's vocabulary merged in dependency order with `Vocabulary.merge`. Standards packs (MISMO, ULAD, the due-diligence base) are dependencies. **No paths from clients.** |
| `layers` | optional list of pack ids | A subset of the closure the run should show the model and categorize against. Must be a subset; any other id is a 422 naming it. Omitted means the whole closure. This replaces K9's `ontology_paths`. |
| `documents` | list (multipart `documents[]`, or stored document ids) | One or more. Text is extracted server-side (PDF, DOCX, TXT, MD, JSON, XML as K9 accepts today). K9 keeps one document in one model call. |
| `document_kind` | optional string per document | Selects the guidance paragraph. K9 values: `pdf`, `policy`, `guideline`, `form`, default. Also the filter k9-ui uses to label a set. Could be pack data (`guidance` map keyed by kind) rather than a request field; K9 prefers pack data. |
| `settings` (or pack `extraction/prose.yaml`) | object | `tiers: [foundation, domain, standards, fragments, overlays]`; `guidance` (fixed block, see below) plus the per-kind paragraph; `min_confidence: 0.0` (a reviewer sees everything); `file_matched: true`; `segment_chars: 200000`; `vocabulary_chars: 200000`. |
| `model`, `budget_usd`, `flex_fallback_after` | as the other representations | Pass through. |
| not accepted | | `auto_accept`, `auto_accept_threshold` (K9's upload form): replaced by bulk decisions with `min_confidence`; the run never admits proposals itself. No `collection_id`. No `ontology_paths`. |

**Tiers.** K9 tier names are the five above and the prompt explains each: `foundation` (universal primitives, very rare), `domain` (core concepts of the base domain), `standards` (concepts mandated by an industry standard), `fragments` (extensions, most new concepts), `overlays` (vendor or lender mappings). A tier outside the list is **reported, not dropped** (already true in `ProseSettings`). The base guidance text is the one in the spike's `GUIDANCE` and moves into the pack unchanged.

**Per-kind guidance (appended to the base):**
- `pdf`: extract all field names, sections and data points as entities; match field names to existing ontology properties.
- `policy`: extract all loan types, requirements, restrictions, rules and numeric limits.
- `guideline`: extract all eligibility criteria, conditions and decision rules.
- `form`: extract all form fields, sections, checkboxes and data entry points; match to the existing ontology when possible.
- default: extract all significant concepts, entities, properties and relationships.

**Outputs (the run, then the review queue).**
- Run: `run_id`, `status` (`running | succeeded | failed`), counts by `category` and `kind`, `failed_segments` with reasons, anything cut from the vocabulary listing, tiers outside the list. **If every segment fails the run is `failed`, never an empty success** (K9's old behavior was an empty success).
- Each proposal in the queue: `kind` concept or relationship, `category` `new | matched | conflicting`, `name`, `description`, `parent` (concepts), `tier`, relationship `source`/`predicate`/`target`, `confidence`, `reasoning`, `excerpt` (the grounding quote), `source_refs` (document name), and `origin` for K9's provenance keys (`document_page`, `extraction_method`, `urla_section`, `urla_field`; carried as opaque provenance).
- `matched`: `matched_to` = the vocabulary's own spelling (K9 recovers it today by re-matching names; shipped on v280, and the `matched` status filed).
- `conflicting`: `conflict {with_name, field in (parent, kind, target), vocabulary_value, proposed_value}`.
- Ids are shape-derived (decision 1), so a ruling survives a re-run.

**What k9-ui reads** (from the call-site survey): per set, `set_id`/`run_id`, document name, document kind, created time; per proposal, `proposal_id`, `confidence`, `status`, entity type; the six buckets (matched, new, conflicting, for entities and relationships), which come from `category` and `kind`; counts for the upload result. The upload result keys the UI reads today (`proposal_count`, `auto_accepted_count`, `requires_review_count`) are not what K9's backend returns today (it returns `proposal_set_id`, `entity_proposals`, `relationship_proposals`, `auto_accepted`), so those three fields are probably always empty now; confirm in the UI.

**Merge.** `POST .../drafts/{pack_id}/vocabulary/merge {run_id?, proposal_ids?}`: folds accepted concept and relationship proposals into the draft's ontology file, places each in its tier, returns `{merged, skipped (with reasons), diff}`. Publishing stays a separate act (`publish_draft`).

**Tier placement on merge (K9's apply behavior to preserve).** K9 writes each accepted proposal to a tier file beside the seed, adds an `owl:imports` and regenerates a snapshot with imports inlined. In the pack model the draft is the user's **writable layer** (the `fragments` layer). A `domain`, `standards` or `foundation` proposal belongs to the dependency pack that owns that tier, and an `overlays` proposal to a lender overlay pack.

**Decision 4 (closed): a held proposal is never placed in the draft.** A proposal whose tier belongs to a dependency pack the user cannot write to is **held**:
- It keeps its `tier` and records a `held_reason` naming the owning pack (for example "tier `standards` is owned by pack `mismo-standards`, which this user cannot write"). Its status stays non-decided; it is not merged, not rejected, and not moved to the draft's tier.
- The run's result lists every held proposal (id, name, tier, owning pack, reason), and the summary counts them (`held`), so a reviewer sees them without opening the queue. A filter `held=true|false` on the list and bulk routes follows the same rule as `archived`.
- `merge` skips held proposals and reports them in `skipped` with the reason `held`.
- **Release**, two ways only: (a) the user chooses a writable layer for it (`POST .../proposals/{id}/place {layer}`, where `layer` is the draft or another pack the user can write; the proposal's tier is then changed with the choice recorded, audited), or (b) the owner of the dependency pack acts on it: whoever may write that pack accepts it in that pack's own review, after which it merges into that pack's draft. Either way the hold ends only by an explicit act, never by a rerun or a timeout.
- Who can write a pack is the existing author-role and tenant rules (`GET /whoami` reports `may_author`); no new permission model is asked for.
- A rerun that re-proposes a held concept updates it in place and keeps the hold.

## 9. Does Plato resolve a pack vocabulary through `depends_on`? What the code says

Read-only, at plato tip `26227fb7` and `v280` (the files below are unchanged between them for these functions).

1. **No, not for the concept vocabulary.** `PackManifestLoader.depends_on()` and `_resolve_with_fragments` (`jazzx_sdk/pack/manifest_loader.py`) resolve the dependency closure with cycle detection and per-dependency `fragments` filters, but `merged_assets` merges only four kinds: `playbooks`, `evidence_types`, `document_types`, `skills` (`_MERGE_ID_FIELD`, line 28). `ontology` is a valid `fragments` filter value (`FRAGMENT_KINDS`) but merging it **raises** `PackDependencyError` ("merge of fragment kind ... is not supported yet").
2. **`Pack.vocabulary` reads one pack only.** `Pack.vocabulary` (`pack/pack.py:105`) calls `load_vocabulary()`, which reads the pack's own `ontology` YAML or its `catalog` JSON Schema (exactly one of the two) through `Vocabulary.from_pack_ontology`. No dependency is consulted. `Vocabulary.merge` (a union with `MergeConflict` and dangling references) exists, so a host can fold the closure itself (`_resolve_with_fragments` gives the order), but nothing does it today.
3. **Plato's vocabulary routes serve a different class.** `GET /packs/{id}/vocabulary`, `.../drafts/{id}/vocabulary`, `.../vocabulary/compare` (`plato/api/packs.py:1719-1768`) call `jazzx_sdk.vocabulary.pack_vocabulary` and `draft_vocabulary`: the **vocabulary chain** (SDK layers that only add, a pack's aliases onto them, terms mapped to catalog fields). It is not the concepts-and-relationships `fabric.graph.vocabulary.Vocabulary` that `prose_to_vocabulary` and `KGAgent` use, and it does not follow `depends_on`. `draft_vocabulary` reads only the draft's own manifest, aliases and `catalog.schema.json`.
4. **A pack's authored ontology cannot carry K9's key fields.** `Vocabulary.from_pack_ontology` reads `entities` (description, `label`, `iri`, `fields`), `relationships` or `relations` (`subject`, `predicate`, `object`, label, iri) and `concept_graph`. It reads **no `parent`, no `tier`** (the lines that build a `Concept` set only `name`, `kind`, `description`, `label`, `iri`). Every class parent and every tier K9 produces would be lost on a round trip through a pack's ontology file.
5. **There is no writer back.** I found no `to_pack_ontology` or equivalent; accepted proposals can be merged into a `Vocabulary` object (`KGAgent.merge`) but not written into the pack draft's ontology file. The existing `merge-*` routes write rules, catalog, aliases, documents and figures, not concepts.
6. **`ontology_io` is not involved here.** `read_ontology` and `write_overlay` convert Turtle and OWL to and from a `Vocabulary`; they do not read pack files or follow `depends_on`; the import closure they resolve is `owl:imports`, not pack dependencies.

**What japes must add for option 1 (neutral):**
- (i) A dependency-aware concept vocabulary: `closure_vocabulary(pack, packs_root_or_store, *, layers=None) -> VocabularyUnion` that unions each dependency's `Vocabulary` in `_resolve_with_fragments` order (respecting `fragments: [ontology]`), returns the `MergeConflict`s and dangling references, and accepts a `layers` subset check. For a **draft** it must read the draft's files through the draft store, the same way `draft_vocabulary` does. (S to M)
- (ii) A pack ontology format that carries `parent`, `tier` (and `kind`, if not derivable): additive keys on `entities` and on the relationship edge, read by `from_pack_ontology`, outside any digest. (S, but a format change, so a pack-schema note and a lint rule)
- (iii) A writer: `vocabulary_to_pack_ontology(vocabulary, *, base_text=None) -> str` (YAML) that round-trips what (ii) carries, so merge can update the draft file. (S to M)
- (iv) Hold support for the decided rule (section 8): a `held` state with `held_reason` and the tier kept, a `held` filter and summary count, `skipped: held` on merge, and a `place` act to release it. (S to M)
- (v) The merge-vocabulary route and the extraction representation themselves.

**Cost:** (i) to (iii) are prerequisites; without them the extraction representation can run but cannot see the standards layers or keep a parent or a tier, which defeats the K9 use case. I'd put them first in 2.8.0.

## 10. Corrections and caveats
- Section 9 reads `manifest_loader.py`, `pack/pack.py`, `vocabulary/pack.py`, `fabric/graph/vocabulary.py` and `plato/api/packs.py` myself; nothing was run.
- The tip I used is `26227fb7`, five commits after `d3923461`.
- `merge proposal_ids` is reachable only through the SDK's generic merge route, which Plato does not mount (reported by the helper; the Plato merge routes and both clients have no such field).
- I did not run `ontology_io`, the review routes, or any Plato; behavior claims are from source.
- k9-ui call inventory is from a read of `streamlit_app`; it did not inventory `builder-knowledge-discovery`.
- Sizes for japes work are estimates, not commitments.
