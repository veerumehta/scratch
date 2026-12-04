# Cortex against Plato and the SDK (opus-xrepo, 2026-11-28)

Sources: the code in `/Users/sangit/src/kernel-lab/cortex-suite` (pipeline agents 1 to 10, the assistant, `cortex-to-jtbds`, the UI backend, and `cortex-prd.md`, a 1,079-line PRD whose section 1.3 lists Cortex's own five gaps), the two Notion pages (last edited 2025-12-15 and 2026-01-29; they disagree with each other and with the code on counts), and the japes tree at plato abc53fc4 and v280. Nothing was run. Cortex facts are read from module docstrings and the PRD; japes facts from docstrings and file names. `note_cortex_document_agents.md` (this folder) covers agents 1 to 4 in depth.

## What Cortex is, from its code

A pipeline of agents turns compliance PDFs into a knowledge graph: document organizer, entity extractor, rules extractor (10-category taxonomy), validator, merger, optimizer (deduplication plus 7 dependency types with strength 1 to 5), clusterer, semantic matcher (IDENTICAL, EQUIVALENT, CONTRADICTORY, UNRELATED), set operations (intersection, both differences, union, contradictions), visualizations. Around it: an assistant (JanusGraph, OpenSearch k-NN, Redis, SQLite; natural-language queries), an agentic regulatory-change impact analysis (parse a new document, semantic diff, map to impacted rules, score severity, summarize), an obligation register with AI control suggestions and GRC export, a publish-to-graph-database flow, domain prompt sets (mortgage, commercial lending, AML, healthcare), and `cortex-to-jtbds` (a lossless conversion of a Cortex graph into JTBDs plus a sidecar). The PRD says plainly what it lacks: extraction is lossy (the validator samples 10 rules; an anchor with `text_match_score` 0.092), set operations are a pairwise file report and not an algebra, there is no versioning or time travel, lineage is partial, and four datastores have no transaction.

## Already matched in Plato and the SDK

| Cortex | Plato / SDK | Verdict |
|---|---|---|
| Two-graph pattern | `fabric/graph/vocabulary.py` (schema graph) and `case.py` (instance graph) | Same |
| Overlays, multi-tenant | pack `depends_on` closure, overlay files, `Vocabulary.merge`, per-tenant activation pins; closure vocabulary new in 2.8.0 (T1) | Same, more explicit |
| Rules to code, reasoning engine | `pipelines/policy/code.py` behind a trial gate; `fabric/assessment.py` (Policy, Evidence, Decision, Trace, Outcome); case runs with a governor | Same |
| Draft to publish governance | pack drafts, `pack/review.py` (approval pinned to the draft digest, stale on edit), `pack/publish_gate.py`, activation | Same |
| What changed between versions | `pack/diff.py`, `pack/release_report.py` (jobs, rules, documents, catalog, coverage, gold cases whose answers move), `pack/vocab_compare.py` | Deterministic; version to version only |
| Bitemporal time travel (Cortex PRD gap 3, not built there) | pack versions with digests, `pack/version_windows.py` (a version serves the cases dated inside its window) | We have the valid-time half; system-time history is the store's audit |
| Verified anchoring and coverage (PRD C1: fidelity, coverage) | locators and `assert_provenance_complete(strict_locators=True)`, locate-then-validate (2.7.9), `pack/coverage_by_check.py` (cited, checked, cited only) | Same intent; we verify locators, Cortex plans to |
| Single datastore, one transaction (PRD C4) | Postgres-backed proposal, run and blob stores | Same |
| Confidence routing, review | `AdmissionPolicy`, judge score, review queue with bands, held tiers, archive | Same |
| Prompt tiers, optimizer, MCP, checkpointed runs, NL query | `prompts/`, `evaluation/optimization.py`, `mcp/registry_tools.py`, `conductor/checkpoint.py`, assistant chat | Same |
| Entities and relationships (agents 2 and 5), dedup, concept-level matching | K9's flow now in the SDK: `prose_to_vocabulary`, `KGAgent` (observe, propose, decide under the pack's admission policy, merge), `categorize.py` (the one rule for matched, new, conflicting), the judge, held tiers, `Vocabulary.merge` and the dependency closure | Same, and ahead on review: a vocabulary's matched, new and conflicting rows are already the intersection, difference and contradiction of one source against a base, at concept level |
| JTBD tooling | `pipelines/policy/jtbd*.py`, JTBD import and link adoption | Same direction; Cortex goes graph to JTBD, ours imports JTBDs into packs |

## Gaps (what Cortex has that the tree does not)

1. **Typed rules.** Ten rule categories and seven dependency types with strength, extracted and stored. Ours carry conditions and an evidence contract, no semantic kind and no rule-to-rule links (one mention, in `plato/demos.py`). Size M together (kind as pack data, dependency edges, a traversal).
2. **Cross-source comparison over rules, ours to make an algebra.** At concept level we already classify a source against a base (matched, new, conflicting; name-based, one pair). What is missing is the same over rules and across two or more independent sources: semantic matching with intersection, union, differences and typed contradictions. Cortex does it pairwise and recomputed by the LLM each run (its PRD's own complaint). We have no operation over independent sources; pieces exist (embeddings layer, `text_similarity.py`, conflict flags on proposals, the `vocab_compare` shape). If built, build the PRD's version (stored match sets, n-ary, closed so results feed the next operation, human overrides that persist), not the pairwise report. Size M to L.
3. **Impact analysis of a new regulatory document.** Cortex: parse the document, diff it against the graph, map impacted rules, score severity, brief the reader. Ours: `release_report` compares two of our own pack versions deterministically and replays gold cases; nothing takes an incoming external document and says which of our rules it touches. Size M, and it builds on gap 1's dependencies.
4. **Obligation register and gap analysis with GRC export.** Rules seeded as obligations, controls suggested, exported in GRC format. We have jobs and coverage, not controls or a GRC export. Size M, a product decision first.
5. **Graph to JTBDs with a lossless sidecar.** We import JTBD sets; a converter from an external knowledge graph into our job shape does not exist. Size S to M, and only for a team that holds Cortex graphs.
6. **JSON Schema and graph visualization.** A JSON Schema reader for standards such as MISMO (ours reads RDF), and a network view of entities, rules and dependency edges. Size S to M each.
7. **Publish a graph to a graph database, and graph queries (k-hop, tri-hybrid retrieval).** Our stores are relational; semantic search exists in the embeddings layer. Not a gap unless a consumer needs a graph engine.

## What we have that Cortex's PRD lists as future

Version windows by case date, review approvals pinned to a digest, per-tenant pins, budget caps per run, a typed client, held tiers, a corrections loop that diagnoses the layer to fix, and a deterministic assessment trace.

## Recommendation

K9 and `KGAgent` cover Cortex's concept side (entities, relationships, dedup, admission, review); the gaps are all on the rule side, which K9 does not extract (it dropped regulations and Rego) and `KGAgent` does not own (it grows a vocabulary, not rules). Gaps 1 to 3 are one design (typed rules and dependency links, compared across sources, with impact analysis on top); the Cortex PRD is a good starting spec for gap 2. Propose them as a single ticket for 2.8.1 or 2.9, design first, next to K5's ontology-model design; not 2.8.0 scope. Before building, ask the Cortex team (Reza Rahimi wrote the pipeline code) which of gaps 1 to 5 they need from Plato and whether they intend to move onto the SDK or keep their own stack.
