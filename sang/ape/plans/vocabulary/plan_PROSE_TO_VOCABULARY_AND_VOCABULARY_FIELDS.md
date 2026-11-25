# Prose to vocabulary: additive Vocabulary fields, an LLM extraction pipeline, and an RDF bridge (staged, no release target)

**Status** (updated 2026-11-25, sonnet-runtime): stages A and B are approved for 2.7.8 (user, via opus-xrepo); stage C needs the user's typed figure and
is not in scope; stage D and the rest of K9's list are not now. Sources read: `fabric/graph/vocabulary.py`, `fabric/graph/proposal.py`,
`pipelines/document/vocabulary_build.py`, `pipelines/policy/extract.py`, `pipelines/catalog.py`, K9's `docs/JAPES_MIGRATION_PLAN.md` and its two
extraction cases at `95828c6`. Per slice:

- **A: built** (one commit on `v278`): `label`/`iri` on `Concept` and `Relationship`, `Vocabulary.imports` and `annotations`, all outside the
  digest; `Vocabulary.merge(*others) -> VocabularyUnion` with `MergeConflict`; `from_pack_ontology` reads `label` and `iri` (it does not read
  `imports` or `annotations`: nothing authored carries them yet). One design fact from the build: merge keys relationships by (predicate, source),
  not by predicate alone, because a predicate-keyed first-wins merge of the shipped seed ontology with itself changed its digest, and the closure's resolver keys
  relationships by predicate with the last row winning while `Vocabulary.relationship` returns the first (finding 1 below; read in the code,
  the shared predicates of the seed were not counted).
- **B1: built** (`pipelines/document/prose_vocabulary.py`): turn, `ConceptExtractor`, `ScriptedConceptExtractor`, `ingest, segment, extract, propose, decide, merge, finalize` and the registry entry. Two departures from "Stage B": ingest takes `turn.documents` (objects with text and a name) only, because a `DocumentResult` carries no text of its own and reading a folder or the Hub stays the caller's step; and `extract` and `segment` reuse `policy.extract`'s steps as planned. - **B2: built** (`pipelines/document/prose_extractor.py`, SDK prompts `prose_vocabulary/`): `LLMConceptExtractor`, the budget setting `JAPES_PROSE_EXTRACTION_MAX_TOKENS` (default 32000), truncated, empty and unstructured replies fail the unit as transient. Pack prompt overrides use the existing `prompts/<name>.md` mechanism. - **B3: built** (`categorize`, `ground`, the `min_confidence` floor, `ProseReport`): the span locator with the content hash is not recorded because `ProposalEvidence` has no coordinate field (an evidence-model change, not in this slice). - **B4: built** (`ProseSettings` over `extraction/prose.yaml`, pack prompt overrides through the existing `load_prompt` mechanism, `docs/PROSE_TO_VOCABULARY.md`); the eval harness is not built (stage C). **A and B are built for 2.7.8; C needs the user's typed figure (1.00 USD), D is later, and finding 1 (the closure collapse of rows sharing a predicate) stays open.**
- **Multiple domains and ranges per property (option 2 below): approved as a design, not requested for 2.7.8, not built. Finding 1 stays open.**
  A and B do not depend on it: merge keeps one row per (predicate, source), exactly what `from_pack_ontology` writes, so a later change to
  lists on one row (`domains`, `targets`) can fold rows of one predicate without any A or B code assuming either shape; B proposes
  relationships as (predicate, source, target) rows and categorizes against `vocabulary.satisfies`, which a list-valued row would keep.
- C: waits for the user's figure (1.00 USD, "Decisions" 5). D: later.

## What K9 needs, in one paragraph

K9 reads one prose document (a PRD appendix, a policy excerpt) with an LLM and proposes new entities and relationships against an existing
ontology, each with a confidence, reasoning, a matched/new/conflicting category and an evidence excerpt. Its seed ontologies are TTL with
imports, labels and IRIs; projected into japes' `Vocabulary` they keep 42% of triples, about 99% with a label and IRI on each concept (K9's
spike on MISMO). japes already has the back half (admission, decide, merge, the review surface) and none of the front half for prose:
`documents_to_vocabulary` extracts *declared fields* from a structured corpus and proposes what recurs (`min_occurrences` 2), so it proposes
nothing from a single policy document.

## What exists in japes (verified in the tree)

- **`Vocabulary`** (`fabric/graph/vocabulary.py`): `concepts`, `relationships`, a closure walked by `jazzx_sdk.closure`, `digest()` over each
  member's `_digest_form()`, `dangling()`, `from_pack_ontology`. Concept has `name, kind, description, parent, tier`; Relationship has
  `predicate, source, target: TypeRef, description`.
- **`Proposal` / `ProposalSet`** (`fabric/graph/proposal.py`): kinds `concept` and `relationship` among others, `category` (`matched`, `new`,
  `conflicting`, ...), `confidence`, `evidence` (`excerpt`, `source_refs`, `occurrences`), `reasoning`, admission policies (`review`,
  `frequency`, `judged`, `trusted`), `AdmissionThresholds`. The categorization K9 wants is a field that already exists.
- **Back half:** `KGAgent.decide` and `KGAgent.merge` take any `ProposalSet`; `ProposalStore` and the vocabulary review route are independent
  of how proposals were made. `vocabulary_build.py` has `decide_step`, `merge_step`, `finalize_step`, `default_step_error`, metrics.
- **A prose front end already exists for policy:** `pipelines/policy/extract.py` is a stage engine over text: `ingest_step`, `segment_step`
  (`ClauseSegmenter`, `split_long`), `extract_step` (fan-out with `concurrency`, a failed segment recorded and re-read in `RETRY_PASSES`),
  `observe_step`, `propose_step(store)`, `decide_step`, `lint_step`, `finalize_step`, a `PolicyTurn`, an `ObligationExtractor` protocol and
  `default_step_error`. Its shape is what B copies; its extractor (rules) is not what B needs.
- **Provenance:** `SourceCoordinate` (file ref, typed locator, content hash) in `fabric/canonical/evidence.py`; `ProposalEvidence.excerpt`.
- **LLM:** `LLMManager.run` returns `LLMResult` with `truncated`; 2.7.7 added a WARNING when a result is truncated or empty (`03ad0596`) and the
  flex timeout fix (`392a4557`). Model cards mark reasoning models; there is no reasoning-budget field (decision still open, below).
- **Not found:** any code that turns prose into concept/relationship proposals with an LLM; any `label`, `iri`, `imports` or `annotations`; any
  TTL/RDFS reader in `jazzx_sdk` (the Knowledge Hub client takes an `rdfs_ontology` string, so an RDFS form exists at that boundary).

## Stage A: additive Vocabulary fields and `merge` (first; small; user leaning yes)

1. **`label: str` and `iri: str` on `Concept` and `Relationship`**, both default empty, both outside `_digest_form`, so a vocabulary's digest
   (closure identity, version identity) does not move for existing data. Effect to state plainly: two vocabularies that differ only in labels or
   IRIs digest equal. That is the intent (identity is structure), and it means a label edit is not a new version by itself; a pack that wants
   it to be one passes the field to the digest explicitly later (not built).
2. **`Vocabulary.imports: list[str]` and `Vocabulary.annotations: dict[str, Any]`**, passthrough, excluded from `digest()`. They survive
   `model_dump` and the stores that persist a vocabulary (old rows load with the defaults).
3. **`Vocabulary.merge(*others) -> VocabularyUnion`**: concepts by name and relationships by key, first definition wins; a later definition that
   differs (kind, parent, tier, target) is a reported `MergeConflict(kind, key, kept, dropped)`; imports union in order; annotations first-wins per
   key; `pack_id` and `version` from the receiver. After the union the closure is walked again, so a reference that was dangling in one input and
   defined in another resolves, and what is still dangling is returned (`VocabularyUnion.dangling`). Naming: `KGAgent.merge` and `MergeResult`
   already mean "cut accepted proposals into a new version"; to avoid two meanings the result type is `VocabularyUnion` and the docstring says so.
   Decision for you: keep the name `merge` (K9's spec) or use `union`.
4. `from_pack_ontology` reads `label` and `iri` keys when an authored ontology gives them; the reader of the other direction (a vocabulary
   written back as pack YAML) is out of scope until something needs it.

**Tests:** digest unchanged with and without the new fields (property-style over the existing seed vocabularies), old JSON loads, merge
conflicts reported and dangling resolved, first-wins deterministic, imports order stable. **Size:** S, about 250 lines with tests; one commit.

### A, finding 1 (existing, found while reading; measured): the closure collapses relationships that share a predicate

`_VocabularyResolver` keys relationships by predicate alone (`{r.predicate: r}`), and `Vocabulary.relationship(predicate)` returns the first.
`from_pack_ontology` creates one relationship per field per entity, so a field name shared by two entities (`name` on `Borrower` and on
`Facility`) is two relationships with one predicate. Measured on a throwaway vocabulary: with `name` on A and on B, the digest equals the
digest of the vocabulary with `name` on B only, and differs from the one with `name` on A only. So a vocabulary can gain or lose a relationship
and keep its digest. This is the same defect K9 hits as "multiple domains and ranges per property", and it is why that item cannot be left as
a pure feature request.

### A, design choice (do not build before you confirm): multiple domains and ranges per property

| Option | Shape | Digest impact | Notes |
|---|---|---|---|
| 1. Key by `(predicate, source)` | A property used by several classes is several `Relationship` rows, as `from_pack_ontology` already writes them | The ref id of every relationship changes when the id becomes `predicate@source`, so **every existing vocabulary's digest changes** (a one-time version break for all packs). A variant that keeps the id equal to the predicate when it is unique and uses `predicate@source` only when shared changes digests only for vocabularies that already have the defect, but a ref's id then depends on what else is in the vocabulary | Smallest model change; fixes the collapse; matches how fields are already authored; no new list types |
| 2. Lists on one row | `Relationship.domains: list[str]`, `Relationship.targets: list[TypeRef]`, one row per predicate | Single-valued rows keep their `_digest_form` exactly (the form prints `source`/`target` when there is one); a row with several prints sorted lists. Existing vocabularies without the defect keep their digests; those with it already changed meaning (they were lossy) | Matches OWL/RDFS properties with several domains; needs `source` and `target` kept as read-only views for the many callers (`Relationship.source` is read across `agents/graph`, accumulators, `satisfies`); a union-or-intersection decision (OWL multiple `rdfs:domain` is an intersection; practice, and K9's MISMO files, read it as a union) |
| 3. Leave as is; K9 flattens on projection | None | None | K9 keeps losing property reuse; the digest defect stays |

**Recommendation: option 2, with a one-time digest check that lists which existing seed vocabularies change** (expected: none that were
correct). It preserves digests for correct data, represents what the source ontologies say, and fixes finding 1 at the same time. The cost
is the read-only `source`/`target` views and a union reading, named in the docstring. Option 1 is the fallback if you want no list types;
its one-time version break is the price. **Size:** M (about 400 lines and the caller sweep for `.source` and `.target`), its own commit, after A.

## Stage B: prose-to-vocabulary pipeline (new pipeline, same shape as the others)

**Contract:** `PIPELINE_REGISTRY` entry `prose_to_vocabulary` (aliases none), `consumes` "prose documents and a vocabulary", `produces` "a
ProposalSet of concepts and relationships", `output_kind` `proposals`, `turn_type` `ProseVocabularyTurn`, `entrypoint`
`run_prose_vocabulary`, `builder` `build_prose_vocabulary_pipeline`, steps `ingest, segment, extract, categorize, ground, propose, decide,
merge, finalize` (`decide` and `merge` opt in, as in `vocabulary_build`). Module `pipelines/document/prose_vocabulary.py`. Per the placement rule,
generic callers use `load_pipeline`; a host bound to it imports the module.

**Reuse (verified present) vs new:**

| Step | Reuse | New |
|---|---|---|
| ingest | `vocabulary_build.ingest_step` (documents already processed, or a `DocTurn` through the document pipeline) and `policy.extract._document_text` | none |
| segment | `policy.extract` segmenting (`ClauseSegmenter`, `split_long`) for documents longer than the model call allows; short documents are one unit, so the K9 cases are one call each | a `Segmenter` choice per pack (default: whole document up to a character budget) |
| extract | `policy.extract.extract_step`'s fan-out, `concurrency`, transient-failure re-read passes, progress log | `ConceptExtractor` protocol and `LLMConceptExtractor`: one LLM call per unit with the current `Vocabulary` rendered into the prompt (names, parents, relationship signatures, labels), structured output of candidates `{kind, name, parent, description, predicate, source, target, confidence, reasoning, quote}` |
| categorize | `Proposal.category` already has `matched/new/conflicting`; `vocabulary.satisfies` for relationship ends | `categorize_step`: a candidate whose name (or label) is in the vocabulary is `matched`, one that redefines (different parent, kind, target) is `conflicting`, else `new`; name matching is case and punctuation insensitive and also checks `label` (A) |
| ground | `SourceCoordinate` and `ProposalEvidence.excerpt` | `ground_step`: the candidate's `quote` must occur in the source text after whitespace normalization (quote support); one that does not is kept with `confidence` capped and a `ungrounded` flag in `reasoning`, or dropped when the pack's `require_quote` is true; the coordinate is a span locator into the document with the content hash |
| propose | `policy.extract.propose_step(store)` and `ProposalStore` writes | builds `Proposal(kind="concept"/"relationship")` with `evidence.source_refs`, `excerpt`, `occurrences` |
| decide, merge, finalize | `vocabulary_build.decide_step`, `merge_step`, `finalize_step`, `default_step_error`, `_log_build_metrics` | none |

**Admission floors:** the existing admission policies apply unchanged (`review` default; `frequency` and `judged` opt in). A single policy
document never reaches `min_occurrences` 2, so the pack's `KGAgentSpec` picks `review` or `judged`; B adds one floor of its own,
`min_confidence` on `ProseVocabularyTurn` (default from config), applied in `propose` (below the floor: not proposed, counted in the run
metrics, never silently dropped).

**LLM call, truncation and the reasoning budget.** The extractor calls `LLMManager.run` and checks `LLMResult.truncated` and empty text itself:
a truncated or empty result raises a typed failure (`LLMOutputError`-like, the `extract_step` records the unit as failed and re-reads it in
the retry pass) instead of returning zero candidates. The completion budget comes from config, not a literal: a named setting
`PROSE_EXTRACTION_MAX_TOKENS` with a default sized for reasoning models, from K9's measurement (4000 came back empty on gpt-6-luna, 32000
works). Whether the SDK should account a reasoning budget separately (a card-level field added to `max_tokens` for models that reason) is
the open decision recorded in the 2.7.7 CHANGELOG; B only needs the single config number and does not wait for it.

**Prompts and domain knowledge are pack data, the SDK owns the mechanism:** a pack supplies `extraction/prose.yaml` (the system prompt, the
output instructions, optional domain guidance such as "standards-aware", MISMO or line-vocabulary notes, `require_quote`, `min_confidence`,
`segment_chars`), loaded through the pack's prompt resolver as the policy pipelines load theirs; the SDK default is a neutral prompt. K9's
templates move to its pack as data. **Tracing:** each unit's call is a traced step and the run's `RunHandle` carries the corpus and proposal
counts, as `vocabulary_build` does.

**Tests (production shape):** scripted LLM through the real `LLMManager` path with a recording provider (not a hand-built `LLMResult`), a
truncated reply and an empty reply each fail the unit and are retried, quote support, categorization over a vocabulary with labels, the
pipeline through `load_pipeline`, the real `ProposalStore`. **Size:** L, about 1,200 lines with tests, in four commits: B1 turn, protocol,
scripted extractor, registry entry; B2 `LLMConceptExtractor` and the budget setting; B3 categorize, ground, floors; B4 pack-data loading and
the eval harness. Depends on A for labels in categorization (B1 and B2 can start before A).

## Stage C: acceptance against K9's cases (no run without a figure from you)

The target is K9's recall of expected entities among proposed entity names, mean over 3 or more runs on gpt-6-luna, standard tier:
`extract_coa_items` 0.57 (7 expected, floor 0.4) and `extract_flags_employment` 0.83 (6 expected, floor 0.6). The cases are K9's
(`tests/eval/extraction_cases/*.json`, expected names with alternates, `min_recall`), the inputs are two small text files (2,731 and 1,153
bytes), and the scorer is a name match. japes holds a copy of the two cases and the two input texts under `tests/eval/` as pack-free fixtures,
with an eval test that is skipped without a flag (as `tests/live` is), so no ordinary suite run spends anything.

**Run plan (not run):** 2 cases x 5 runs = 10 extraction calls (one call per document), `gpt-6-luna` standard tier, `max_tokens` 32000, reasoning
effort at the card default, the vocabulary being the K9 seed projection for each case's `domain`, scored by the same name match, report the
mean and each run. **Cost estimate** from the model card (input 0.10, output 0.50 USD per million tokens, read from `model_data.json`): about
6,000 input tokens per call (prompt, vocabulary, document) and at most 32,000 output tokens (most of them reasoning) is about 0.0006 + 0.016 =
0.017 USD per call, so about 0.17 USD for the 10 calls, plus retries on a truncated unit (at most 2 more passes, so under 0.55 USD in the worst
case). **Figure to type to run it: 1.00 USD**, which covers the worst case with margin; the run ledger records the actual. Pass rule: each
case's mean recall at or above K9's (0.57 and 0.83), reported with the run values, since K9's own runs spread 0.43 to 0.71 and 0.67 to 1.00. A
japes pipeline that clears the floors but not the means is reported as such, with what the missed names were ("Accrued expenses" and "Deposits"
were missed in all three K9 runs, so they are the first thing to read).

## Stage D: a TTL/OWL bridge in japes? Recommendation

**Yes, as an optional module after A, and not before; one-way each direction, as K9 already decided.** K9's spike shows a round trip loses too
much (second parents, equivalence, deprecation, inverse, language tags), so TTL stays authoritative where it is and `Vocabulary` is a projection.
japes adds (1) `from_turtle(text, imports=...) -> Vocabulary`, merging the import closure with `Vocabulary.merge` and filling `label`/`iri`;
(2) `to_overlay_turtle(vocabulary, base=...)`, the accepted proposals as an additive overlay (new names, parents, descriptions, domains and
ranges, labels), never regenerating the original; (3) the same two for the RDFS XML the Knowledge Hub client takes (`rdfs_ontology`), if the
Hub's form is the one K9 ends up on. Reasons for japes owning it: once K9 is absorbed the TTL boundary has no other home, the Hub already
speaks RDFS, and the bridge is what lets seed ontologies enter a pack's vocabulary. Reasons for the optional extra: it needs `rdflib`, which is
not a core dependency, so it ships as an `ontology` extra with the missing-extra message from `config/extras.py`, and nothing else imports it.
**Size:** M, about 600 lines with tests (parser and overlay writer over rdflib, a fixture from K9's `MISMO_3_4_Subset.ttl` and the DD files,
the survival measure K9 used as the test: at least 99% of triples survive a seed-to-vocabulary-to-overlay trip on those files once A is in).
It depends on the multiple-domain decision (list-valued domains are 21 axioms in the DD files), so it is last.

## Order and what a minimal first cut would be

A (S) -> multiple domains and ranges, after your confirmation (M) -> B1 and B2 (can start beside A) -> B3, B4 -> C (needs your figure) -> D.
Release: the user said there is no release pressure, so none is proposed. If a first cut is wanted for speed, **A alone** is the smallest
useful thing: it is a day of work, changes no digest, and by K9's own measurement is what lifts seed-ontology survival from 42% to about 99%;
B can then start against it. Nothing from this plan is in 2.7.7.

## The rest of K9's feature list (from its one-pager, `docs/K9_FEATURES_FOR_ABSORPTION.md`, read 2026-11-24)

Stages A to D cover K9's features 1, 3, 4 and 11 and the TTL part of 4. What the plan does with the others (a proposal, each open to the user):

| K9 feature | Plan |
|---|---|
| 2. Proposal lifecycle and review | Already japes' back end (`ProposalStore`, `KGAgent.decide`/`merge`, the review route) through K9's adapter. One gap: K9 auto-processes by confidence (accept at 0.9, review below 0.7, reject below 0.3); japes has no auto-reject. Stage B's `min_confidence` floor covers "do not propose below X" but not "reject below X"; a `confidence_reject` admission transition is S and waits for a decision on whether auto-reject is wanted at all. |
| 3. Output formats (`line_vocabulary`, standards-aware, json) | Pack data for stage B (prompt variants in `extraction/prose.yaml`), with `jazzx_sdk.finance.vocabulary` for the line-vocabulary shape. |
| 5. Versioning, snapshots, fragments, tiers, merging | Not planned. japes versions a vocabulary with its pack, `Concept.tier` carries the tier hint and A's `Vocabulary.merge` is the merging primitive; whether fragments and overlays need more is a design question for after A and D. |
| 6. Domain registry (mode 1 and 2, per-domain imports) | Pack configuration; `Vocabulary.imports` (A) is the declared part. Small, after A. |
| 7. Iterative refinement | Validation is the closure (`dangling`, `is_complete`); the LLM refine loop has no japes equivalent and is not planned (K9's own note: it calls async `generate_text*` without `await`, so it may not run). |
| 8. Knowledge graph generation | Not planned; needs an overlap assessment with `CaseGraph` first (K9 already writes through the fabric). |
| 9. Regulation extraction | Not planned; assess against `policy_to_rules` first (that proposes rules, K9's proposes vocabulary). |
| 10. Pattern discovery | Not planned; `FrequencyAccumulator` covers the useful part. |

One more fact for stage B: **a `matched` proposal has no informational status** in japes, so K9's adapted `matched` proposals sit in the queue as `proposed`
with category `matched`. B's `propose` step therefore files only `new` and `conflicting` candidates by default and reports `matched` ones in the run
result (counts and names), so the review queue is not filled with things already in the vocabulary; a pack may ask for them filed.

## Decisions (approved by the user 2026-11-24)

1. `Vocabulary.merge(*others)` keeps the name `merge`; its result type is `VocabularyUnion`.
2. Multiple domains and ranges: lists on one relationship row (`domains`, `targets`), single-valued rows keep their digest form; not keyed by
   (predicate, source).
3. A label or IRI edit is not a new version (the digest ignores them).
4. Stage B takes one config number for the completion budget; a card-level separate reasoning budget stays the open 2.7.7 decision.
5. The figure to type when stage C is scheduled is 1.00 USD. Which keys a live run uses is decided at scheduling.
6. Stage D is an optional `ontology` extra over `rdflib`.
7. Stage B has the `min_confidence` propose floor only; auto-reject by confidence is not built.

The plan stays staged: nothing is built, nothing is in 2.7.7, and stage A is first when it is scheduled.
