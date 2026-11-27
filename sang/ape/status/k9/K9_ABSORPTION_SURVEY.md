# K9 absorption survey: what else can move into japes, and how K9 follows

Read-only survey for opus-xrepo, written 2026-11-26 by sonnet-k9. Nothing was changed in japes, no
provider call was made, no version was bumped, nothing was pushed. K9 changes stay local.

**Read:** japes `dev` at d6227d5f (v2.7.8), `docs/plans/plan_2_7_9_release.md`,
`plans/vocabulary/plan_PROSE_TO_VOCABULARY_AND_VOCABULARY_FIELDS.md`, `docs/PROSE_TO_VOCABULARY.md`,
`fabric/graph/{vocabulary,proposal,proposal_store,proposal_store_db}.py`,
`pipelines/document/{prose_vocabulary,prose_extractor,prose_settings}.py`, `pipelines/catalog.py`,
`pipelines/policy/extract.py`, `agents/graph/agent.py`, `server/vocabulary_review.py`,
`pack/{loader,pack,vocab_compare}.py`, `finance/vocabulary.py`. **K9:** `dev` at 73c7a74 plus the
code named below.

## 0. Two corrections to the premise, and what 2.7.8 already settled

- **K9 is pinned to `v2.7.7`, not 2.7.6** (pinned in K9 0.7.2, commit ca2eebc; K9 is now 0.7.3). **`v2.7.8` is not tagged** in
  either local clone (`japes`, `japes-dev`); it exists only as the commit on `dev`. K9 pins by tag,
  so the K9 side waits for the tag.
- **2.7.8 already shipped most of what the vocabulary plan called stages A and B:** `label` and
  `iri` on `Concept` and `Relationship` (outside the digest), `Vocabulary.imports` and
  `annotations`, `Vocabulary.merge(*others) -> VocabularyUnion` with `MergeConflict`, and the
  `prose_to_vocabulary` pipeline (`pipelines/document/prose_vocabulary.py`, `prose_extractor.py`,
  `prose_settings.py`, `prompts/files/prose_vocabulary/`, `docs/PROSE_TO_VOCABULARY.md`). So K9
  features 1, 3 and the field half of 4 are covered; the table below only lists what is left.
- **Already assigned in 2.7.9 (not duplicated here):** multiple domains and ranges per property
  (Tier 3, runtime), stage D (TTL/OWL bridge, Tier 3), entity-recall scorers, auto-reject floor and
  attempt ledger (Tier 3 plan docs, sonnet-packs). Section 2 gives K9's input to those.
- **Not in 2.7.9 by its own "Not in this release":** K9 absorption beyond stages A and B.

## 1. K9 capabilities not (fully) in japes

Sizes: K9 = lines in K9 today; japes = XS under a day, S a few days, M a week or two, L more.

| # | K9 capability | What it does | Where in K9 | japes coverage (cite) | Verdict | Size |
|---|---|---|---|---|---|---|
| 1 | **Prose to proposals** | One document is read by an LLM against an existing ontology; returns new, matched and conflicting entities and relationships, each with confidence, reasoning, excerpt and a tier hint | `core/ontology_service.py` 178-515 (~340), `core/proposal_manager.py` 513-718 (~205), `templates/proposal_extraction*` (4) | **Covered**: `pipelines/document/prose_vocabulary.py`, `prose_extractor.py` (`LLMConceptExtractor`, `ProseSettings`), `docs/PROSE_TO_VOCABULARY.md`. Four small gaps, see R1-R3 and R10 | **Absorb now in 2.7.9** for the gaps (XS/S each); K9 swaps on 2.7.8 | japes S; K9 deletes ~545 lines + 4 templates |
| 2 | **Proposal lifecycle and review** | Accept, reject, delete, auto-process by confidence band (accept 0.9, review below 0.7, reject below 0.3); JSON file per set; hub sync | `core/proposal_manager.py` 719-1056 (~340), `api/routers/proposals.py` (708), `core/japes_proposals.py` (adapter, 26 tests) | **Covered**: `fabric/graph/proposal.py` (`admit`, `proposal_lifecycle`), `proposal_store.py`, `proposal_store_db.py` (SQLite via `sqlite+aiosqlite`, `fabric/db/engine.py`), `agents/graph/agent.py` (`KGAgent.decide`, `merge`), `server/vocabulary_review.py`. Gap: auto-reject floor | **Already assigned** (Tier 3 auto-reject floor); K9 swap is migration step 4 | none new; K9 deletes ~340 + most of the router |
| 3 | **Apply accepted proposals to an ontology** | Writes each accepted proposal to a tier file beside `seed.ttl`, adds an `owl:imports`, regenerates `snapshot.ttl` with imports inlined, rebuilds source-document graphs; remembers ids applied | `services/proposal_applier.py` (209), `fragment_manager.py` (362), `snapshot_manager.py` (366), `ontology_paths.py` (30) | **Partly**: `KGAgent.merge` yields a new `Vocabulary` and moves proposals `accepted` to `merged` (`fabric/graph/proposal.py`), which is exactly K9's applied-ids ledger; `Vocabulary.merge`; `Concept.tier`. No RDF output (needs stage D) | **2.8.0 candidate**, with stage D (R6). Until then it stays in K9 | japes M with D; K9 deletes ~970 |
| 4 | **Structured ontology file to proposals** | Uploaded TTL/RDF/OWL/N3/NT is parsed (imports resolved) and categorized against the domain ontology into matched, new and conflicting proposals | `core/proposal_manager.py` `parse_ontology_to_proposals` 1057-1256 (~200), `api/routers/ontologies.py:261` | **None** (no rdflib in `jazzx_sdk`; the categorize step exists only for prose candidates, in `prose_vocabulary.py`) | **2.8.0 candidate** (R5 + R6) | japes S on top of D; K9 deletes ~200 |
| 5 | **TTL/OWL boundary** | Seed ontologies, standards (MISMO, ULAD) frozen under `docs/standards/`, overlays, Turtle read and write | `docs/standards/`, `data/`, `core/format_handlers.py` (427), `core/ontology_manager.py` (800) | **Stage D not built.** Fields it needs shipped in A (`label`, `iri`, `imports`, `annotations`). Multiple domains per property is Tier 3 | **2.8.0** (stage D). K9 measurement for acceptance in R6 | japes M-L |
| 6 | **Output formats and prompt variants** | Turtle, JSON and `line_vocabulary` (chart of accounts), standards-aware and extension prompts | 24 templates in `templates/`, `format_handlers.py` | **Pack data**: `prompts/prose_vocabulary/{instructions,prompt}.md` via pack files, `extraction/prose.yaml`; `finance/vocabulary.py` for the line shape | **Stays in K9 as pack files**; no SDK change | K9 S |
| 7 | **Whole-ontology generation** | `generate_ontology`: builds a whole Turtle ontology from a document, including classification rules and individuals (the five gold cases) | `core/ontology_service.py` `generate_ontology`, `core/ontology_manager.py`, `templates/ontology_generation*`, `ontology_extension*` | **Partly**: `prose_to_vocabulary` against an empty `Vocabulary` bootstraps classes, properties and relationships. A `Vocabulary` cannot hold individuals or rules (K9's chart-of-accounts ontologies use both) | **Stays in K9**; revisit after stage D | n/a |
| 8 | **Refinement and validation** | LLM refine loop, plus syntax/completeness/consistency/coherence scoring | `core/refinement_engine.py` (1,020) | **Structural half**: `Vocabulary.closure`, `dangling`, `is_complete`. LLM loop: none, not planned. K9 note: it called async methods without `await` and did nothing until `ad4329b` | **Stays in K9** (validation could move after D) | n/a |
| 9 | **Knowledge-graph generation and analytics** | LLM entity and relationship extraction into a graph; networkx metrics, communities, plotly, export | `core/knowledge_graph_manager.py` (1,184), ~400 of it analytics | Storage covered: `fabric/graph/store.py` (K9 already writes triples through it). `fabric/graph/case.py` (`CaseGraph`) is a different object (assertions about one subject). K9's LLM extraction call is dead (`generate_extraction` does not exist, K9 falls back to simple extraction) | **Analytics stay in K9**; extraction: 2.8.0 only if an instance-graph extractor from prose is wanted | n/a |
| 10 | **Regulation extraction** | Upload a regulation; LLM writes rules JSON, a Rego policy, JSON-LD and metadata; evaluates documents with K9's own Python (`_evaluate_rule`), never with the Rego | `api/routers/regulations.py` (885), `templates/regulation_extraction*` | `pipelines/policy/extract.py` (`policy_to_rules`, rules checked against the vocabulary), `jtbds_to_code`, `server/policy_extract_api.py`. **Rego is refused** (`pack/loader.py`: "Rego bundles are not stored") | **2.8.0 candidate**: rule extraction to `policy_to_rules`, drop the Rego file; JSON-LD and the upload, list and job endpoints stay K9-side | japes S; K9 deletes ~half |
| 11 | **Pattern discovery** | Eight heuristic pattern types | `core/pattern_discovery.py` (792) | `fabric/graph/accumulate.py` (`FrequencyAccumulator`) covers the useful part | **Drop** (K9's decision); no japes work | none |
| 12 | **Domain registry** | `mode1` standards-based and `mode2` discovery; per-domain imports; seed strategy | `config/app_config.yaml`, `config/domains/`, `core/domain_manager.py` (649), `domain_initializer.py` (714) | `pack/pack.py` (`Pack`, manifest keys `pack_id`, `ontology`, `depends_on`, `domain`), `Vocabulary.imports`. `mode1/mode2` has no field; nearest is `KGAgentSpec.admission` | **2.8.0 candidate**, mostly a K9-side mapping (S) | S |
| 13 | **Versioning, snapshots, fragments, hierarchy** | Archive versions, tier folders, fragment merging, hierarchy view | `services/{version,snapshot,fragment}_manager.py`, `ontology_merger.py` (476), `ontology_hierarchy_service.py` (405) (~2,000) | `Vocabulary.merge`, version with the pack, `Concept.tier` | **Design question after D**; do not absorb as is | n/a |
| 14 | **Eval harness** | Gold cases scored on generated ontologies; extraction recall cases | `tests/eval/` (`k_golden_case.py`, `extraction_cases/`, `test_scoring.py`) | `jazzx_sdk/evaluation/golden_cases` (K9 already subclasses `GoldenCase`), `evaluation/classification_scorers.py` | **Absorb now in 2.7.9** as input to the already-assigned entity-recall scorer plan doc (R9); no new item | input only |
| 15 | **REST surface and Streamlit contract** | 71 routes under `/api/v1` consumed by the UI | `api/routers/` | `server/vocabulary_review.py` covers the proposals subset | **Stays in K9** until Plato absorbs it | n/a |

## 2. Neutral shapes japes should give these (requests, not built)

No K9 names in SDK code or comments. Derived code credits the original author per japes
CLAUDE.md: the docstring names the origin ("Derived from a sibling repository's evaluation
helper"), and the commit carries `Co-authored-by` for the author named in the source file's git
log. The K9 files named below were all authored by the same person who authors japes.

**R1. Layer hint on candidates (2.7.9, S).** `_Draft` and `ConceptCandidate` have no `tier`, but
`Concept.tier` exists and K9 routes proposals by it. Let a pack declare its layer names in
`extraction/prose.yaml` (`tiers: [...]`, empty means none), have the prompt offer them, copy the
chosen one to `Concept.tier`, and report a value outside the list in `build.report` (not silently
dropped). Without it K9 files everything under its default tier (`fragments`).

**R2. Vocabulary budget (2.7.9, XS).** `VOCABULARY_PROMPT_CHARS = 20_000` in `prose_extractor.py`.
K9 sends up to 200,000 characters of ontology, and a MISMO-sized vocabulary (423 classes, 260
properties) will not fit in 20,000. Make it a `ProseSettings` key and env var like the completion
budget, and put how much was cut (`render_vocabulary` already counts it) into `build.report`.

**R3. Structured conflict detail (2.7.9 if small, else 2.8.0, S).** A `conflicting` proposal today
says so only through `category` and `reasoning`. K9's review page shows what the vocabulary says,
what the document says and what differs. Neutral, additive:
`Proposal.conflict: ProposalConflict | None` with `with_name`, `field` (`parent`, `kind`,
`target`), `vocabulary_value`, `proposed_value`. Nothing in the digest.

**R4. No request: source location.** K9 carries extraction method, section, field and page
(`urla_*` in K9) per proposal. `Proposal.origin: dict[str, str]` already holds that as provenance
and nothing reads it as a condition, so K9 uses it. Revisit only if a second consumer needs it
queryable.

**R5. Vocabulary to proposals, no I/O (2.8.0, S).**
`propose_from_vocabulary(candidate: Vocabulary, base: Vocabulary, *, set_id, pack_id) -> ProposalSet`:
each concept and relationship of `candidate` categorized `matched`, `new` or `conflicting` against
`base`, reusing the extractor's categorize step. It is the structured-source twin of
`prose_to_vocabulary` and is what row 4 needs once D can read a file.

**R6. Stage D (2.8.0, M-L).** Optional extra over rdflib. `read_ontology(source, *, format=None,
resolve_imports=True) -> Vocabulary` and `write_overlay(delta, *, ontology_iri, imports) -> str`,
plus a loss report per predicate (K9's spike prints exactly that). Rules the K9 work found:
- mint IRIs from names through one safe-name function: a source named "Chart (v3)" produced an
  invalid file name and IRI in K9;
- append `owl:imports` as a standalone statement, never insert a line into an existing one (K9's
  insert produced invalid Turtle when the seed already had imports);
- resolve an import closure before converting: a vocabulary built from one file has dangling
  references into its imports (36 in two of K9's standards files);
- find the seed in the domain folder or its `v1/` folder.
Acceptance: re-run K9's spike (`scripts/spike_ttl_vocabulary.py`, K9 `dev`) on the same eight
standards files. It measured **42%** of triples surviving a round trip on 2.7.6 (labels were most
of the loss); with `label` and `iri` shipped the DD files should rise sharply, and
`MISMO_3_4_Subset` (19%, 3,905 lost triples, 2,436 of them `rdfs:domain`) needs the Tier 3
multi-domain design. Credit the spike when deriving from it.

**R7. No request: applied marker.** K9's applied-ids ledger is japes' `merged` status, reached
through `KGAgent.merge`.

**R8. Auto-reject band (assigned, input only).** K9's behaviour, for the plan doc: only `pending`
proposals are processed; `confidence >= 0.9` is accepted and marked distinctly from a reviewer's
accept (`admitted_by` can carry that: `adjudicate` versus `approve`); `< 0.3` is rejected; between
is left for review; thresholds are config. Neutral shape: an admission policy with `accept_at` and
`reject_below`, thresholds in `KGAgentSpec.thresholds` beside `min_judge_score`.

**R9. Entity-recall and structural scorers (assigned plan doc, input only).** Two scorers K9 had to
build, both offline:
- *recall of expected entities*: each expected entry is a name or a list of alternatives; names
  are normalized (case, spaces, punctuation ignored); an entry counts as found when some proposed
  name **contains** it (not the reverse, so "Debt" does not stand in for "Current portion of
  long-term debt"); result is recall plus the missing entries. Source: K9
  `tests/eval/test_extraction_gold_cases.py` (`score_extraction`).
- *structural classification*: an item has a classification if the entity named by the item
  reaches it within two links, never through type or subclass edges, the entity's own label never
  counts as evidence, and a lone word does not match when directly preceded by "non". K9 measured
  why: a text-proximity scorer failed 3 of 6 correct runs because the model wrote the rule far
  from the entity. Source: K9 `tests/eval/k_golden_case.py` and `test_scoring.py` (13 tests).
Also: compare **means over several runs**, since one K9 case swung 0.43 to 0.71.

**R10. No request: guidance by document kind.** K9's per-document-type instructions fit
`extraction/prose.yaml` `guidance` if the caller builds settings per kind, which it can.

## 3. K9 migration path

**Pin.** K9 is on `v2.7.7`. Move to **`v2.7.8` once it is tagged**: it is the first release with the
prose pipeline, the vocabulary fields and `merge`. **2.7.9 is not needed for K9's migration**: it is
the context-management release, K9 calls `LLMManager.run` and uses no agents or compaction, and
its Tier 3 items start as plan docs. Re-pin to 2.7.9 only if R1 and R2 land there; without R1 the
extractor swap works with tier unset (K9 files such proposals under `fragments`).

**Order**, each step a local commit with the suite green:

0. **Pin K9's behaviour first** (tests below). No code swap before these exist.
1. **Pin `v2.7.8`**, rebuild the lock (needs `GITHUB_TOKEN`), run the suite. Nothing swapped.
2. **Seed projection (K9-side, temporary).** Convert a seed TTL to a japes `Vocabulary`, merging the
   import closure with `Vocabulary.merge`, using `label`, `iri`, `imports`. Built from the spike;
   deleted when stage D lands.
3. **Extractor swap.** `_handle_extract_proposals` runs `prose_to_vocabulary` with K9 pack files
   (`extraction/prose.yaml` guidance from K9's per-document instructions; prompts from
   `proposal_extraction*`). **Delete** `OntologyService.extract_ontology_proposals` and
   `extract_categorized_proposals` (~340), `ProposalManager.extract_proposals` and
   `extract_categorized_proposals` (~205) and four templates. Gate: the two extraction cases, mean
   recall at least 0.57 and 0.83 (2.7.6 baseline) over several runs. Needs the typed figure for live
   runs (the plan says 1.00 USD); the offline parts run without one.
4. **Lifecycle swap.** A SQLite `DbProposalStore` plus `KGAgent.decide` and `merge` replace the JSON
   files, accept/reject/auto-process (~340) and K9's applied ledger (use `merged`). **Decisions:**
   japes proposal ids are shape-derived so a ruling survives a rerun, while K9's are per-run UUIDs
   (an API change for the UI); and the review route: japes' `server/vocabulary_review.py` or K9's
   thin shim. **Delete** most of `api/routers/proposals.py` once the UI is repointed.
5. **After stage D:** replace `services/{proposal_applier,fragment_manager,snapshot_manager,
   ontology_paths}.py` (~970) with `Vocabulary.merge` plus `write_overlay`, and
   `parse_ontology_to_proposals` (~200) with `read_ontology` plus `propose_from_vocabulary`.
6. **Drop** pattern discovery (792). Decide the refinement LLM loop and the Rego output. Keep KG
   analytics.

**Tests that pin K9's behaviour first.** Already in K9, all offline: adapter (26), apply,
fragments and paths (36), refinement (11), regulation job (4), scorers (13), config paths (10), handler (11),
proposal manager (6), ontology service (24); 198 in all on 2.7.7. **Missing, to write before step 3:**
- **T1 router contract**: list, stats, categorized, sets, accept, reject, batch, bulk, auto-process
  and clear-rejected, against a real `ProposalManager` in a temp folder, asserting the keys the UI
  reads (stats keys, set keys, proposal keys). Today only `apply` has router tests.
- **T2 handler shape**: `extract_proposals` with a scripted LLM, including the quirk that
  `matched_count` and `conflicting_count` are always 0 in the response.
- **T3 round trip** japes proposal to K9 object, if K9 objects stay.
- **T4 live acceptance**, extraction cases and gold cases three times on both paths, means compared
  (gold: 15/15 with the structural scorer; extraction means 0.57 and 0.83 on 2.7.6, 0.48 and 1.00
  on the flex default of 2.7.7). Run only with the typed figure.
- **T5 real-data flow**: the apply smoke test on a copy of the tracked mortgage data, as a test.

## 4. Open questions for the owner

1. R1 and R2 in 2.7.9, or K9 waits for 2.8.0?
2. Shape-derived proposal ids for K9 (rulings survive reruns, UI ids change)?
3. Is a `Vocabulary` meant to hold individuals and rules (row 7), or does that stay in a TTL layer?
4. Stage D: ship rdflib in the SDK as an optional extra only, with K9 keeping the file layout
   (`docs/standards`, tier folders)?
