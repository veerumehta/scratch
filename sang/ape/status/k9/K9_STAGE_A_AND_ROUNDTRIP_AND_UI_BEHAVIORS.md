# K9 stage A, T2 round-trip gate, and k9-ui behaviors for the Plato mirror pages

Date: 2026-11-27. K9 `dev` local commits only, nothing pushed. Read against japes `v280` at `80ed03d6` (not tagged).

## 1. Stage A (T7), local commits on K9 dev

| Commit | Change | Suite |
|---|---|---|
| `48826e1` | Remove dead code: `services/app_service.py`, the `conductors/` package, their two test files, the `.ruff.toml` exclude entry | 254 -> 229 passed |
| `1260b36` (v0.7.7) | Remove Knowledge Hub sync: `collection_id` (request, query, form), `hub_client` and `fabric` arguments of the three managers, hub half of `apply_accepted_proposals`, `storage/` package (`fabric_storage.py`), `OntologyManager.query_ontology_triples`, `app_state.hub_client`, hub client built in `K9ServerHandler.startup`, `knowledge_hub_url` in the server runtime, `TestHubSync`, empty `tests/unit/hub` | 227 passed (the 2 hub tests removed) |

Behavior notes:
- Clients that still send `collection_id` are unaffected (FastAPI ignores the extra query value and pydantic ignores the extra body field).
- **Not removed, on purpose:** the queue worker (`japes/handler.py`, `japes/main.py`) still fetches its input documents through `ctx.runtime.fabric.docs.retrieve`. That is the queue input channel, not a sync, and the five queue operations depend on it. `KNOWLEDGE_HUB_URL` therefore stays in `japes/main.py` and `.env.example` (comment updated). If queue mode is dropped, that goes with it.
- **Not done yet (owner decision 2, larger):** refinement, pattern discovery, regulations, KG pages. These are about 3,000 more backend lines plus handler operations and are listed in the readiness note section 1. Say the word and I do them as stage A2 in separate commits.
- `CLAUDE.md` still says "Knowledge Hub is optional ... `hub/client.py`". It is stale now; I did not edit it. The owner should change it.
- `docs/status/` is gitignored, so the changelog entry (0.7.7) is local only.

## 2. T2 round-trip gate on K9's real standards files (v280)

Method (read-only, no provider calls): for each file, `read_ontology(path)` -> `Vocabulary` -> `to_pack_ontology` (YAML text) -> `yaml.safe_load` -> `Vocabulary.from_pack_ontology` -> compare concepts and relationships field by field (name, kind, description, parent, tier, label, iri, target, extra domains and targets, imports) -> `to_pack_ontology(back, base_text=text)` and compare text for stability. Script: `/private/tmp/claude-506/-Users-sangit-src-k9/3bf5c96b-cd47-4893-a5ca-60d331be00f5/scratchpad/rt.py`.

**Result: vocabulary -> pack YAML -> vocabulary is exact, and the second write is byte-stable, on every file tried.**

| File (docs/standards/...) | Concepts | Relationships | Round trip |
|---|---|---|---|
| mismo/MISMO_3_4_Subset.ttl and .jsonld | 104 | 240 | exact, stable |
| mismo/MISMO_3_4_Subset_Slim.ttl and .jsonld | 104 | 240 | exact, stable |
| ontologies/commercial/dd-commercial-entities (ttl, jsonld) | 37 | 0 | exact, stable |
| ontologies/core/dd-core-entities (ttl, jsonld) | 41 | 0 | exact, stable |
| ontologies/core/dd-core-processes (ttl 26 / jsonld 23) | 26 / 23 | 0 | exact, stable |
| ontologies/core/dd-core-relationships (ttl, jsonld) | 0 | 54 | exact, stable |
| ontologies/core/jz-base.ttl | 13 | 22 | exact, stable |
| ontologies/mortgage/dd-mortgage-MISMO-basic (ttl, jsonld) | 120 | 37 | exact, stable |
| ontologies/mortgage/dd-mortgage-MISMO (ttl, jsonld) | 423 | 260 | exact, stable |
| data/ontologies/**/*.ttl (5 files, K9 domain seeds) | | | exact, stable |
| mismo/MISMO_3_4_official (ttl 1.4 MB, jsonld 4.6 MB) | not run (size) | | |

JSON-LD and Turtle give the same vocabulary for every pair except `dd-core-processes` (26 vs 23 concepts; I did not investigate why, the two files differ in content).

**Loss is in the first step (RDF file -> `Vocabulary`), not in the round trip.** `read_ontology`'s own loss report, summarised:

1. **Parents that are not defined in the loaded closure are dropped.** `dd-commercial-entities`: `rdfs:subClassOf` 32 read, 16 kept; `dd-core-entities`: 23 read, 18 kept. All the lost edges point at classes declared in an imported file. Both files `owl:imports` an IRI (`http://jazzx.ai/ontology/duediligence`, `http://jazzx.ai/ontology/base`) that the default resolver cannot map to a file, so `unresolved` lists it and the closure is one file. With a resolver that maps those IRIs to the tier files the edges should survive; **not verified**. K9's tier folders use file names, not these IRIs. `dangling` reports 5 and 2 respectively, so the loss is visible.
2. **MISMO subsets: `rdfs:domain` 2,676 read, 1,880 kept; `rdfs:range` 1,465 read, 1,463 kept.** The subset names domain classes that the subset does not declare (1,533 of the 2,676 domain triples), so those edges have no concept to hang on. `dangling` reports 2,367 undefined references. One property has 1,224 domain values; I did not separate how many of the 796 lost domain triples come from undeclared classes and how many from `extra_domains` handling.
3. **`dd-core-relationships`: `rdfs:domain` 54 read, 49 kept** and `owl:unionOf` (with `rdf:first`/`rdf:rest`) plus `owl:inverseOf` are not represented: one relationship has a union domain (5 classes), one has an inverse. The union domain is lost, not approximated.
4. Not represented at all, by design: `owl:versionInfo` on the ontology node (the version comes from the YAML `version` key), `owl:imports` (kept in `Vocabulary.imports` but listed as lost by the report), `owl:deprecated`, `owl:equivalentClass`, and the Dublin Core style keys (`created`, `modified`, `source`, `description`) on `dd-mortgage-*`. Each costs one triple per file.
5. One triple per concept is also reported lost for `rdf:type`, `rdfs:label`, `rdfs:comment` in some files. This is most likely the `owl:Ontology` node itself (one per file); not checked triple by triple.

**What this means for the gate:** pass for the T2 writer and reader (no loss, stable). Open for T1 and the extraction path: items 1 and 3 above are real information loss that K9's standards would hit, and item 1 needs an IRI-to-file resolver for K9's tier folders to be fixed. Suggest a loss assertion in the K9 acceptance tests (own-loss predicates allowed list: the ones in 4 and 5).

## 3. What the Plato mirror pages must keep from k9-ui

Source: `k9-ui/streamlit_app/pages/{proposal_review,document_upload,ontology_upload}.py` (778, 504, 310 lines) and `utils/api_client.py`.

### 3.1 Proposal review page

Keep:
1. **Domain picker, then proposal sets per domain** (one expander per source document, newest set open, showing source document name, file name and created date). Plato's unit is a run; show the document or run label in the same place.
2. **Three tabs: Review Proposals, Quick Actions, Analytics**, with a filter for concept proposals (from ontology, regulation or schema sources) versus data proposals (from documents).
3. **Stat strip**: Total, Pending, Accepted, Auto-Accepted, Rejected, and High (at least 90 percent), Medium (70 to 89), Low (under 70) confidence counts. Plato's summary has `confidence` buckets and `runs`; the bucket edges must be 0.9 and 0.7, not the SDK's.
4. **Within a set: three category tabs, Matched, New, Conflicting**, each split into entities and relationships, with a count per tab. This needs `category` on the proposal (v280 `matched` status, `matched_to`, `conflict`).
5. **Per-proposal card**: name, type, confidence as a percent, an Evidence expander (excerpt) and a Reasoning expander; for conflicts, a Suggested Resolution expander.
6. **Per-proposal Accept and Reject; per-set Accept All and Reject All; Delete set** (maps to discard run proposals).
7. **Quick Actions**: "Accept all at or above 90 percent" and "Reject all below 30 percent" over pending proposals, each with the count shown before the click. The UI hard-codes 0.9 and 0.3; K9's backend config has the same defaults (`auto_accept_threshold`, `auto_reject_below`), so read them from settings rather than copying the constants.
8. **Sticky "N proposals accepted, ready to apply" bar** with Apply to Ontology and Continue Reviewing, plus the same Apply button on Quick Actions. After apply: show applied count and the written file or the new pack version, balloons on success, a warning (not an error) when there was nothing to apply, and refresh.
9. **Analytics tab**: counts of entity and relationship proposals and average confidence (entities, relationships, overall).
10. **Debug expander** (raw stats). Optional.

Do not copy:
- The sticky Apply button hard-codes the domain `mortgage` (a bug in k9-ui today); use the selected pack.
- The auto-accepted count (accepted by the system at upload time) is shown as its own stat. Plato has no auto-accept; either keep a `by system` marker on decisions or fold it into Accepted.

### 3.2 Document upload page

Keep:
1. **Multi-file upload** (pdf, txt, md, docx, json, xml), a file list expander with name and size in MB, and a count.
2. **Document type selector** populated from the server (display name, value, description caption, a `user_selectable` flag) with "Auto-detect" first, and a fallback list if the server call fails.
3. **Auto-accept checkbox** ("accept at or above 90 percent"), shown only for dynamic-discovery (mode 2) domains. In Plato terms: an option on the extraction request, or a bulk accept after the run.
4. **Ontology selection** before processing: a radio between the domain's own ontology and imported tiers, a checkbox per hierarchy level (foundation, domain, standards, fragments, overlays) and a list of seed files. This is the `layers` subset of decision 5.
5. **Process button with per-file progress bar and "Processing i of n: name" status**, results continuing after a per-file failure.
6. **Result summary**: Total, Success, Failed; for mode 2: Extracted, Auto-Accepted, Review Needed, then a "Next step: open the Proposals tab" hint chosen by those counts; a document classification result; a failed-files expander with file name and error.

Drop (decision 2): the extracted regulations and rules result panel and regulation document type.

### 3.3 Ontology upload page

Keep:
1. **Multi-file upload**: ttl, owl, rdf, n3, nt, jsonld, and also pdf, txt, md, docx, doc, json, xml (a structured file becomes proposals directly at confidence 0.95; an unstructured file goes to extraction).
2. **Options**: import strategy (merge, module, validate), resolve imports, and the same per-file progress and results.
3. **Result per file**: entities new and matched, relationships new and matched, conflicts count, and the proposal set id.

Do not copy: "validate consistency", "preserve namespaces" and "backup before merge" are checkboxes that no backend reads (the UI only echoes `validated` and `backup_created` back into the result). Drop them or make them real. Import strategy is passed to the backend; check it is honoured before mirroring it.

### 3.4 Cross-cutting

- No auth, no timeouts, no retries today. The mirror gets identity, tenant and a request timeout from the plato-client; long extractions need a progress or run status view (Plato runs are 202 and stream) instead of one blocking call.
- `domain` today is both the pack and the ontology scope; in Plato it is a pack id, and tenant is separate.
- Page state: Streamlit keys per page prefix (`key_prefix`) and `st.rerun()` after every decision. A web UI should update in place.
- Settings and provenance stay in k9-ui (owner decision), so the domain picker and shared config call stay on K9's API until those move.

## 4. Follow-up measurements (2026-11-27)

### 4.1 The two big MISMO files (v280, read-only, no provider calls)

| File | Time (read + write + read + write) | Peak memory | Concepts | Relationships | Round trip |
|---|---|---|---|---|---|
| mismo/MISMO_3_4_official.ttl (1.4 MB) | 5.6 s | 253 MB | 1,227 | 5,614 | exact, byte-stable |
| mismo/MISMO_3_4_official.jsonld (4.6 MB) | 5.4 s | 261 MB | 1,227 | 5,614 | exact, byte-stable |

Read loss: only the per-concept `rdf:type`, `rdfs:label`, `rdfs:comment` (one each, the ontology node) and `owl:versionInfo`. No `rdfs:domain` or `rdfs:range` loss. 1,998 dangling references reported (names used but not defined in the file).

### 4.2 Correction to 2(a) and the resolver check

**My earlier statement that the parents are dropped was wrong.** With the default resolver, `dd-commercial-entities` has 32 concepts with a `parent` set, and `dd-core-entities` 23: every `rdfs:subClassOf` edge is kept as the concept's `parent`. What the loss report counts as lost (32 read, 16 kept; 23 read, 18 kept) is the edges whose parent class is not defined anywhere in the loaded closure, which `vocabulary_to_graph` does not rebuild; they show up as `dangling` (5 and 2). The YAML round trip carries them (it is exact).

Resolver check: a resolver mapping `http://jazzx.ai/ontology/duediligence` to `core/dd-core-entities.ttl` and `http://jazzx.ai/ontology/base` to `core/jz-base.ttl` (note: `duediligence` is declared by two files, `dd-core-entities` and `dd-core-relationships`; I mapped it to the first):

| File | Default: own loss (read, kept), unresolved, dangling | Mapped: own loss, unresolved, dangling | Mapped: closure loss |
|---|---|---|---|
| dd-commercial-entities | subClassOf 32, 16; 1; 5 | **32, 32**; 0; 0 | subClassOf 62, 61 |
| dd-core-entities | subClassOf 23, 18; 1; 2 | 23, 22; 0; 0 | subClassOf 30, 29 |
| dd-mortgage-MISMO | no loss; 1; 0 | no loss; 0; 0 | subClassOf 265, 264 |

So the claim holds: with the resolver the 32 parents are all kept and dangling goes to 0. For `dd-core-entities`, 22 of 23 are kept (one edge is still unrepresented; not identified, likely to a non-class node), and each closure shows one unrepresented subclass edge. A K9 host needs an IRI-to-file resolver (a table of ontology IRIs found in its tier folders, with a rule for the duplicate `duediligence` IRI); the default resolver looks files up by name only.

## 5. Stage A2 (decision 2 deletions), K9 dev, local commits

| Commit | Change | Suite |
|---|---|---|
| `bdebbb4` v0.7.8 | `RefinementEngine`, `PatternDiscoveryEngine`, queue operations `refine_ontology` and `discover_patterns`, the `enable_refinement` branch of `generate_ontology`, and the unused legacy CLI `ontology_generator.main` (only consumer of both engines, not the `k9` entry point, no tests); README and Dockerfile mentions, two `K9_REFINEMENT_*` env defaults | 215 passed |
| `42da266` v0.7.9 | `/regulations` router (11 routes), two regulation prompt templates, its test | 210 passed |
| `40f4155` v0.7.10 | `/knowledge-graphs/*` (3 routes) and the stats-route test | 208 passed |

Queue handler now has three operations: `generate_ontology`, `generate_knowledge_graph`, `extract_proposals`. Left alone: `KnowledgeGraphManager`, the `graph` router, the `regulation` document type enum, `data/regulations`, `regulations_path` config, domain config keys about patterns and reflexive composition. k9-ui KG and regulation pages are in the other repo and still call removed routes until they are deleted there. `tests/eval` still collects.
