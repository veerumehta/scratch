# plan_JAPES_LEARNED_KNOWLEDGE_AND_AUTHORITY - learned knowledge, authority ranking and governed serving

Repo: `japes`. Consumers to check: `jaci` packs, Plato routes for proposals and guidance, the studios that build a pack.

Author: Virendra Mehta. Anchors read from the `japes` working tree on Nov 23, 2026. No CHANGELOG was found at the repo root, so every anchor below is from source, not from a release note. Related plans: `plan_JAPES_2_7_0_EXPERT_SURFACE_AND_ANSWER_CONTRACT.md`, `plan_JAPES_2_7_1_KNOWLEDGE_LOOP_CHANGE_CLASSES.md`, `plan_JDK_RBAC_PERMISSION_SCOPE_AND_PACK_KEYS.md`, `plan_PLATO_VOCABULARY_GROWTH_DEMO.md`, `note_CORTEX_DOCUMENT_AGENTS.md`.

## Status and modifications

How to use this section: the plan author or a reader (a person or an assistant) may read and update it; implementers append one dated line per slice (what landed, the commit, anything the plan got wrong). Newest line last. Where a finding changes a sentence elsewhere in this plan, edit that sentence, do not leave a second copy. Branch for 2.7.7 work: `v277` (local branches carry no periods from 2.7.7 on). Nothing pushed.

- 2026-11-23 drift check (read-only, against `v277`): every anchor in "What exists in the tree" exists. Facts the plan got wrong or left open, now answered in place below ("Not found" under "What exists", and "To verify before build"): there is no asset to cell citation index and none can be built yet, because `AuthorityCell` (`fabric/canonical/authority.py`) has `evidence_floor` (a list of evidence kinds such as a document type, not asset ids), `accountable_human`, `promotion_criteria` and `notes`, and no field that names a guidance asset, note or playbook; the 2.7.1 plan's P4 needs that model addition first, then the index. A usage count per asset is available today without any model change from the `GuidanceRef`s on case decisions (`inputs["guidance_refs"]`, 2.7.3) and the `GuidanceReference` on Expert answers; it must be called usage, never citation.
- 2026-11-23 state of the two earlier plans this one leans on. `plan_JAPES_2_7_1_KNOWLEDGE_LOOP_CHANGE_CLASSES.md`: P1 to P3 landed (`ChangeClass`, `ChangeGate`, `DEFAULT_GATES`, forum approval and maker-checker, `LoopSignal` and `ChangeProposal` records); P4 to P7 are deferred by the user's decision of 2026-11-09 and not built (no `authority/citations.py`, no `GuidanceKind` or `consumed_by_modes`, no `asset_refs` on correction cases, no `case_stability` mode), so the gates' tests are recorded but never run. `emergency` and bundle-level rollback were not built. `plan_JAPES_LEARNING_LOOP_CLOSE.md`: L1 to L6 landed in 2.7.3; recorded gaps: L4 is an observed uplift, not a with-and-without re-run; L3 was not run live; L6 was not browser-checked.
- 2026-11-23 two governance systems, found by the drift check. `ChangeClass`, `ChangeGate`, `DEFAULT_GATES`, `tightened` and the forum (`fabric/guidance/governance.py`, pack `governance/guidance.yaml`) govern `GuidanceAsset` through `GUIDANCE_LIFECYCLE`. The graph `Proposal` kinds (`concept`, `relationship`, `rule`, `catalog`, `document`, `figure`, and this plan's new `definition` and `precedence`) are governed separately by admission policies (`review`, `frequency`, `judged`, `trusted`) and the vocabulary review route. This plan's Phases 1 and 2 said nothing about the first system. Proposed mapping, to decide before Phases 1 and 2: a definition with no prior record is `administrative`; a text-only change is `minor_narrowing` or `minor_behavioral` depending on whether the text feeds a prompt; a changed formula is `material_behavioral` (`derive.py` computes ratios from it, so values and decisions move); a precedence change is `material_behavioral`, and one that widens what a lower-ranked source may decide is `boundary_widening`; figures (kind `figure`) are not classed today and the same table would apply. Conflict to resolve: `trusted` and `judged` auto-accept, and a material class must never be auto-admitted, so a definition with a formula or any precedence proposal is forced to `review` with the forum step whatever the agent's admission policy says. Direction: move `ChangeClass` and `ChangeGate` to a neutral module, give the proposal merge the same class and approver check instead of a second table, reuse `ConfigAuditEvent` (it already has `change_class`, `approver_class` and `forum_id`).
- 2026-11-23 other findings. Phase 4: the score's "citation in-degree" input is satisfiable now from recorded use (above), named usage; the structural cell index stays with recertification (2.7.1 P4 and P6 together). Phase 5: an extension of `PermissionScope`, not a conflict; `retrieve()` takes no caller context today, so `InvocationContext` must be threaded in, which Phase 6 widens; no axis exists for denying a caller a guidance asset itself, and this plan does not add one. Parity checks: Cortex, Codec and K9 are not local, so they cannot be run from this repo.
- 2026-11-23 user decisions (typed in `opus-xrepo`'s session). The cut: 2.7.7 takes Phase 3 (locator through persistence) and the 2.7.1 plan's P5 (playbook kinds and mode labels: `asset_type` becomes a closed `GuidanceKind` that keeps `learning`, plus `consumed_by_modes` and `owner`, stored in `asset_json` with no migration; typed clients and the committed OpenAPI spec regenerate; the only behavior change is the `DefaultPlaybookExpert` filter). Everything else waits for 2.7.8 and later in this order: the cell-to-asset model, then the citation index with per-asset cases and recertification (2.7.1 P4 and P6 together); then Phases 1 and 2 after the gate decision above; then Phase 5 before Phase 6; Phase 4 after the index (a usage-based score may come earlier if wanted). The Knowledge Hub probe for Phase 3 is approved on the dev-daily Hub only (one triple written to a scratch collection, then removed; no spend). If the probe fails, the sidecar table and its Plato migration is the one item to cut from 2.7.7.
- Open: the gate mapping above; the probe result; which sessions own what (SDK work: `sonnet-runtime`; pack format and `governance/guidance.yaml` and seed packs: `sonnet-packs`; guidance review page: `sonnet-ui`; `jaci` only if packs change shape).

## TLDR

An external product (Databricks Genie Ontology) learns business terms, definitions and rules from a customer's existing assets, scores each item for authority, filters by the user's permissions and serves the result to outside agents over MCP. We already have the learning loop with a stricter gate: proposals, admission policies and versioned merge. Seven gaps remain. This plan closes them in the SDK so K9, Cortex and Codec land on one contract when they move over.

Design rule for every phase: declared authority wins. Effective dates, overlay precedence and the authority matrix decide whenever they speak. Anything learned or scored only applies where they are silent, and it is always shown with the answer.

## What exists in the tree

- `fabric/graph/proposal.py`: `Proposal` with kinds `concept`, `relationship`, `rule`, `catalog`, `document`, `figure`; `category` of `matched`, `new`, `conflicting`, `reusable`, `alias`; states `proposed`, `accepted`, `merged`, `rejected`; `ProposalEvidence` with `occurrences`, `distinct_sources`, `source_refs`, `excerpt`; `guideline`, `guideline_digest`, `stale_guideline`; `admitted_by`, `admitted_actor`, `created_by`.
- `fabric/graph/accumulate.py`: `Accumulator` protocol (`observe(CaseGraph)`, `proposals()`), `FrequencyAccumulator`, `Candidate` for `concept` and `relationship` only.
- `agents/graph/agent.py`: `KGAgent`, `KGAgentSpec` (admission defaults to `["review"]`; policies `review`, `frequency`, `judged`, `trusted`), merge separate from accept. `agents/graph/judge.py`: `ProposalJudge`.
- `pipelines/document/vocabulary_build.py`: ingest, emit, observe, propose, optional decide, optional merge.
- `fabric/graph/vocabulary.py`: `Concept(name, kind, description, parent, tier)`. `description` is not part of `_digest_form`, so a changed description does not change the vocabulary version.
- `fabric/graph/derive.py`: `RatioDerivation` read from the pack ontology's `concept_graph` formula. Ratios only; other formulas are reported as unsupported.
- `pack/catalog.py`: fields with `x-unit` and `x-source`. `pack/figures.py`: `FigureRecord` with `approved_by`, `approved_at`, `superseded_by`, ids by digest.
- `fabric/guidance/retrieval.py`: `retrieve()` returns top `k` by `relevance_score`, grouped by `ConfidenceWeight`. No authority term. `KnowledgeHubAccessError` propagates.
- `evaluation/compounding.py`: `guidance_effectiveness` with `per_asset` held and overridden counts. Its docstring says provided ahead of demand, not yet exercised.
- `experts/answer.py`, `experts/attestation.py`, `experts/policy/answer.py`: the answer contract with statuses `answered`, `uncited`, `not_found`, `conflict`, references and freshness.
- `mcp/server.py`: `JazzXMCPServer` registers Knowledge Hub and Kernel tools (`knowledge_hub_tools.py`, `kernel_tools.py`, `registry_tools.py`). No Expert tools.
- `authority/selectors.py`, `docs/PERMISSION_SELECTORS.md`: `PermissionScope` with grant and deny selectors on axes `assistant`, `skill`, `tool`, `ref`, `doc_source`, `mount`, `canonical`, `docs`, `ground`, `process`. No axis for graph or guidance, and derived items carry no source selector.
- `fabric/graph/store.py`: the `add_triples` docstring states the source locator is carried in memory and lost on persist, because the Knowledge Hub API does not accept it.

Not built: `authority/citations.py` (the asset to cell citation index from the 2.7.1 plan, Phase 4). Nothing under another name maps an asset to the cells that cite it; `fabric/graph/check.py citations_for` (source coordinates for graph keys), `modes/operational/governor._stale_citations` (clause ids against the registry) and `pack/blueprint_db.citation` were checked and are different things. The model has no field that names an asset on a cell (see Status and modifications), so the index needs a pack-format change first.

## Gaps against the external feature set

| External feature | State in the tree | Phase |
| --- | --- | --- |
| Learns terms and entities | Built: KGAgent, accumulator, vocabulary pipeline | none |
| Learns definitions and metrics | Partial: `Concept.description` is unversioned; metric formulas are ratio only and have no proposal kind | 1 |
| Learns which source is authoritative | Declared only (`pipelines/document/reconcile.py` precedence); not learned | 2 |
| Learns from usage | Curator learns guidance from feedback; vocabulary and definitions learn from documents only | 2 |
| Authority score at retrieval | Absent; relevance and confidence weight only | 4 |
| Per-item lineage to source | Lost at Knowledge Hub persist | 3 |
| Permissions inherited by derived knowledge | Scope model exists; no inheritance | 5 |
| Context to outside agents over MCP | Server exists; Experts not exposed | 6 |
| Conflict handling | Built and stricter: surfaced, not resolved by rank | none |
| Freshness | Built: effective windows, pinned versions, `stale_guideline` | none |

## Phase 1 - definitions as governed, proposed knowledge (M)

Intent: a term's meaning and a metric's formula are knowledge a lender owns. They should be proposed, decided and versioned like a figure.

- `fabric/graph/proposal.py`: add kind `definition` with a `definition: dict | None` payload, following the `figure` pattern.
- New `pack/definitions.py`, modeled on `pack/figures.py`: `DefinitionRecord` with `id` (digest of name, text and formula), `name`, `text`, `formula` (optional), `unit`, `owner`, `source_ref`, `effective_from`, `state`, `approved_by`, `approved_at`, `superseded_by`; `definitions.yaml` read and write; `apply_decisions`.
- `fabric/graph/accumulate.py`: `Candidate` keeps the best defining excerpt (a sentence that states what the term means), so a concept proposal can carry a candidate definition.
- `fabric/graph/vocabulary.py`: leave `Concept.description` out of the digest as today; the definition record is the versioned form. `derive.py` reads formulas from definition records when present, with the same ratio-only rule.

Acceptance: a corpus that defines a term twice in different words yields one definition proposal with category `conflicting` and both excerpts; an accepted definition is written approved with the approver; a changed definition supersedes the old id; a non-ratio formula is stored and reported unsupported by `derive`, never dropped.

## Phase 2 - learning from use (M)

Intent: the external product's strongest signal is usage. Ours should be decisions, overrides and reviewer choices, which are tied to outcomes.

- `fabric/graph/accumulate.py`: a second `Accumulator`, `UsageAccumulator`, that observes canonical decisions, override events and reconcile results in place of a `CaseGraph`. It emits two candidate types: a term that reviewers enter or cite that the vocabulary lacks, and a source precedence choice (field, winning document class, losing class) that reviewers make repeatedly.
- `fabric/graph/proposal.py`: add kind `precedence` with a payload matching the `precedence` mapping `pipelines/document/reconcile.py` already reads.
- `pipelines/document/vocabulary_build.py`: `VocabularyTurn` accepts a usage source beside `source` and `documents`.

Acceptance: six reviewer selections of the same class over another for one field cross a threshold and file one precedence proposal; three do not; nothing changes reconcile behavior until the proposal is accepted and merged; a rejected proposal is not filed again on rerun.

## Phase 3 - provenance through persistence (S here, plus a Knowledge Hub change)

Intent: every served item traces to the page it came from, after a round trip.

- `fabric/graph/triple.py`, `fabric/graph/store.py`: carry the locator on `Triple` and pass it through `add_triple`, `add_triples`, `query` and `get_triple`.
- Until the Knowledge Hub API accepts the coordinate, keep it in a sidecar keyed by triple id in the SDK database (same place as `proposal_store_db.py`), and join on read.

Acceptance: a triple written with a locator returns the same locator from `query`; with the sidecar disabled the read says the locator is unavailable, never an empty locator.

## Phase 4 - authority score, as a fallback only (M)

Intent: answer the external "authority ranking" feature without letting popularity beat declared authority.

- New `fabric/authority_score.py`: a pure function returning a score and its components. Inputs: lifecycle status, `admitted_by` policy, `ProposalEvidence` counts, citation in-degree (from the 2.7.1 citation index when it exists, else recorded as unavailable), `per_asset` hold rate from `guidance_effectiveness`, and review date.
- `fabric/guidance/retrieval.py`: order within a `ConfidenceWeight` group by relevance, then by score. `GuidanceMatch` carries the components.
- `experts/policy/answer.py`: when `PolicyResolutionResult` has a declared precedence or a conflict, the score is not consulted. Where precedence is silent, references are ordered by score and the components are included in the answer.

Acceptance: a resolution with declared precedence returns the same order with and without the score; a superseded asset with high usage never outranks its successor; two tied assets are ordered by score and the answer shows why; a missing input appears as unavailable in the components, never as zero.

## Phase 5 - permission inheritance (M)

Intent: a user sees derived knowledge only when they can see what it was derived from.

- Add `source_selectors: list[str]` to `Proposal`, `GuidanceAsset` provenance and `Assertion`, set at derivation from the source's selector (`docs:`, `doc_source:`, `canonical:`), built with the builders in `authority/selectors.py`.
- `fabric/guidance/retrieval.py`, the proposal store listing and the Expert routes filter by the caller's `PermissionScope`. An item is visible only when every source selector is admitted.
- `docs/PERMISSION_SELECTORS.md`: document the rule.

Acceptance: a caller denied one of two source documents does not see the proposal or guidance derived from both; the filtered count is reported; an item with no source selectors (written before this change) follows a configured default and is listed in a report.

## Phase 6 - Experts over MCP (M)

Intent: outside agents get governed answers, not raw store access.

- New `mcp/expert_tools.py` with `register_expert_tools(server, client_layer)`: one tool per bound Expert plus term and definition lookup. The payload is the answer contract as JSON, with references, freshness, conflict positions and attestation.
- `mcp/server.py`: `include_experts: bool = False`. The caller's identity maps to an `InvocationContext`, so Phase 5 filtering applies.

Acceptance: a policy question over MCP returns the same answer and attestation as the HTTP Expert route; a conflict returns both positions and no answer text; a caller without the grant is refused with a reason.

## Parity checks for the systems moving onto this path

These are acceptance checks, not phases.

- K9: its mixed mortgage and AML demo document, run through `run_vocabulary_build` against the mortgage vocabulary, proposes the AML concepts K9 proposes today. Differences are listed.
- Cortex: its dedup maps to category `alias` and its contradictions to category `conflicting`; its confidence routing maps to the `trusted`, `judged` and `review` policies. Run one policy set through both and compare.
- Codec: rules arrive as `rule` proposals with `repair_cases`, on the same queue.

## Order

1. Phase 3 (small, unblocks lineage everywhere).
2. Phase 1, then Phase 2.
3. Phase 5 before Phase 6, since MCP widens who can ask.
4. Phase 4 after the citation index is confirmed.

## Not in scope

- Ranking that overrides declared precedence, effective dates or the authority matrix.
- Resolving a conflict by rank without showing both positions.
- Unattended admission as a default.
- A general formula language; `derive.py` keeps its ratio-only rule.
- A metric layer for dashboards.

## To verify before build

Answered on 2026-11-23 from the code, except the probe:

- The 2.7.1 citation index does not exist under any name (see "What exists in the tree").
- `GuidanceStore.search`: Plato, the jobs and the eval wiring use `DbGuidanceStore` (table `guidance_asset`: tenant, asset id, version, pack, status, `asset_json`). It selects by tenant, pack and status in SQL and applies applicability and search in Python after loading rows. `RagGuidanceStore` (Knowledge Hub) filters in Python, since the Hub's filters are equality only. `EvalServiceGuidanceStore` ignores applicability. No deployment filters by a selector server-side today; a `source_selectors` field would sit in `asset_json` (no migration) and be filtered in Python, which is fine at per-tenant per-pack row counts. Only the eval-service store could not honor it.
- Knowledge Hub and a triple locator: a triple is a Hub entity (`entity_type="triple"`, free-form `json_value`); `KnowledgeHubClient.create_triple` and `bulk_create_triples` already accept and forward a `metadata` dict, and `read_triples` returns whatever is in `json_value`. `Triple` already carries `coordinate` in memory; `FabricGraph.add_triples` never passes it. So Phase 3 is write-through and parse-back, with no Hub change if the Hub round-trips it. Open: one live probe (does entity `metadata` or an extra `json_value` key survive a round trip and pass the ontology schema?), approved on the dev-daily Hub; the sidecar table is built only if the probe fails. The probe script is written and cleans up after itself, but it has not run: the dev-daily Hub host in `.env.dev-daily` does not resolve from the build machine (a private or VPN-only name, or a retired one); it needs a network that resolves that host or a reachable dev-daily Hub URL. Until it runs, hold the SDK half of Phase 3.
- Consumers of `KGAgent` and `run_vocabulary_build`: none in japes except the `vocabulary_build` catalog entry (`pipelines/catalog.py`), which `load_pipeline` can run. Plato's vocabulary routes (`server/vocabulary_review.py`) decide proposals, and nothing in Plato starts a build. `jaci` has no reference.
