# Plan: automated refinement, items D (refine step) and E (decided proposals back into guidance) (sonnet-runtime, 2026-12-05)

Source: `status/k9/K9_AUTOMATED_REFINEMENT_PROPOSAL.md` (items D and E), `status/release_2_8_3/note_v283_scope_candidates.md` section D, `status/note_cel_harish_wip_survey_2026-12-04.md` sections 3.2, 3.3, 3.4, 3.7, `status/k9/K9_PROPOSALS_API_TO_JAPES_REVIEW_MAP.md`, `status/k9/K9_FULL_MIGRATION_READINESS.md`. Owner direction (relayed by opus-xrepo, 2026-12-05): bring D and E into 2.8.3, shaped so cel's loop can reuse them; priority is k9-ui moving from the k9 backend to Plato. Design only: nothing is started, nothing is committed to japes. The old K9 refinement code never worked and is not a base. SDK code carries no k9 or cel names (consumer-neutral).

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-12-05 drafted; code not started; three OWNER decisions open (section 5).
- 2026-12-05 R1-R4 built on v283 (refine core, loop, prose binding); the prose adapter lives in `evaluation/refine/prose.py` because `pipelines` may not import `evaluation`; prompt overrides are not offered as editable texts (templates with placeholders).
- 2026-12-05 R5 built: `edit` kind, `evaluation/refine/{edit,merge}.py` (local `DraftFiles` protocol: `evaluation` may not import `pack`), `merge-edits`, `PERSON_ONLY_KINDS` filter in `select_auto` with a test that fails without it. A refinement files one edit carrying every kept change (a later kept step composes on the earlier, so a per-step chain would lose the first on merge).
- 2026-12-05 R6 built: `pipelines/document/prose_memory.py`; off by default (`memory: true`); digest on report, run and proposals.
- 2026-12-05 R7 built: a `refinement` representation on the existing run record and service, `POST/GET .../refinements`, required `budget_usd` as loop budget and meter ceiling, `llm_ask` plus prompt `refine_prose/instructions`, clients, `review.bands` read by the summary only (the refinement spec keeps its own `pass_share`; bands are a label, not a pass rule).
- 2026-12-05 R8 and R9 built: guide `docs/PROSE_REFINEMENT.md`, owner-run `scripts/refine_smoke.py` (no call without `--confirm-spend`, ceiling required), reuse-proof test.

## 0. What is already shipped (so D and E are the remainder)

K9 items A, B and C are in the SDK and Plato since 2.8.1 (verified in `jazzx_sdk/server/vocabulary_review.py` and `fabric/graph/auto_process.py` on plato `5d96ca70`): list filters on `min_confidence`, `max_confidence`, `q`; `GET .../validation` (`vocabulary_validation.validate_vocabulary`); `POST .../auto-process` with `AutoRule` and the pack default `review.auto_process` in `extraction/prose.yaml`; `decided_via` / `decided_by` / `auto_rule` and `DecisionEntry` history; `held_reason`, `held_pack`, `placed_layer`, `POST .../proposals/{id}/place`; run archive and unarchive; `matched_to` and `conflict` on `ProposalView`; `proposal_ids` on `merge`; `merge-rules`, `-catalog`, `-aliases`, `-vocabulary`, `-documents`, `-figures`; proposal comments. So the review-map asks 1, 3 and 4 and the hold design are done; what remains of the loop is D, E and F (F, emergent concepts, is out of scope here).

## 1. What D and E reuse (each verified in code)

| Piece | Where | What it gives | Gap for D/E |
|---|---|---|---|
| Exact-once patch | `jazzx_sdk/util/text_patch.py` (`TextReplace`, `apply_text_patch`, `request_patch`, `PatchRefused`) | All-or-nothing, `old` occurs exactly once (overlaps counted), a no-op refused; `request_patch` test-applies and asks again once with the refusal text. `ask` is an injected callable. | None; the refine step calls it. Targets are a `Mapping[str, str]` of named texts. |
| Repeat-aware accept | `jazzx_sdk/evaluation/silver.py` `accept_repeated`, `RepeatScore` | Per-target pass share over repeats, train fixed, nothing that passed breaks, extras per group within a tolerance (union of groups). | None; the loop calls it. `pass_share` and `extras_tolerance` are parameters with no default. |
| Judge calibration | `jazzx_sdk/evaluation/judges/judge_calibration.py` (`calibrate_judge`, `pair_matcher`) | Measures a matcher against people's matches with seeded distractors. | Not on the D path unless a judge matches proposals to decided names (see slice R4: matching is by normalized name, no judge). Kept as the standing check if a pack adopts a judge matcher. |
| Prompt optimizer | `jazzx_sdk/evaluation/optimization.py` `ReflectiveOptimizer`, `optimize_prompt`, `OptimizationConfig` | An LLM hill climb over one prompt with a scorer, deadline, patience, `seed_evaluation`. | It rewrites a whole prompt and scores on means; it has no patch, no holdout, no cause, no repeats. D does not extend it: the two answer different questions (optimize a prompt against a scorer, versus repair a text from decided evidence under a holdout). They share nothing but `SpendCap`; do not merge them. |
| Proposal queue and review | `fabric/graph/proposal.py` (`Proposal`, kinds concept, relationship, rule, catalog, document, figure, link), `proposal_store.py` (`record`, a decided row survives a re-proposal), `server/vocabulary_review.py` | Decisions with origin and history, comments, archive, hold and place, merge into a draft, audit, Plato routes and clients. | A patch to a text asset is not a kind yet. |
| Fix lineage | `pack/rules/fix.py` `fix_proposal`, `Proposal.derived_from`, `superseded_by`, `repair_cases`, `feedback` | A fix is a new proposal id `<root>~N` that supersedes the old, records what it was told, and refuses a change an earlier proposal of the root already made (code digest). | The pattern for an edit's history (the chain is the "tried edits" list); rule-specific code is not reused. |
| Prose extraction | `pipelines/document/prose_vocabulary.py` (`run_prose_vocabulary`, `ProseReport` with matched, dropped, below-floor, ungrounded, unit failures), `prose_extractor.py` `LLMConceptExtractor(guidance=, kind_guidance=)`, `prose_settings.py` `ProseSettings` (`extraction/prose.yaml`), `ScriptedConceptExtractor` | The text a refinement edits already exists as pack data: `guidance`, `kind_guidance`, `prompts/prose_vocabulary/*.md`. The scripted extractor makes every test keyless. | The extractor takes no decided-evidence block (slice R6). |
| Guidance store | `fabric/guidance/{schema,store,loop}.py` (`GuidanceAsset`, `GuidanceStore`, `LoopSignal`, `ChangeProposal`, `propose_change`, `guidance_evidence`), `pack/guidance/uplift.py` | Governed, versioned, content-addressed runtime guidance for modes, deployed by an approver, with signals and provenance. | It is *runtime* guidance retrieved by trigger patterns for case modes. The extraction guidance is a pack file, a different object. E targets the extraction path (section 4); the guidance store stays the home for case-time learning. |
| Budget | `evaluation/judge_cache.py` `SpendCap`, `SpendCapExceeded` | Per-call reservation. | An iteration-level estimate above it (slice R3). |
| Run records | `server/policy_extract_runs.py`, `server/vocabulary_extract.py` | The queued-run pattern Plato already uses for extraction. | Reused for a refinement run. |

Two facts the design depends on, read from `proposal_store._fold`: (a) a decided proposal survives a re-proposal, so a re-extraction can never "reopen" a rejected name; (b) therefore a refinement run must **not** file into the real store. Its runner runs the prose pipeline against an in-memory store and reads the candidates it would have filed.

## 2. D: the refine step

### 2.1 Contract (generic, no vocabulary in it)

`jazzx_sdk/evaluation/refine/` (a subpackage: `evaluation/` is past 25 modules).

- `RefineCause` (StrEnum): `wording` (the text told the model to do the wrong thing), `judgment` (the text is clear; the model misjudged), `reading` (the model did not see or find the evidence), `pipeline` (a step after the model dropped or merged wrongly), `reference` (the decided expectation itself looks wrong or needs its owner), `other`. Cel's six, renamed to generic words (`rule_wording`, `model_judgement`, `document_reading`, `merge_step`, `truth`, `other`).
- `RefineAnswer` (pydantic): `cause`, `diagnosis` (with quotes from the evidence), `decision` (`patch` | `no_change`), `changes: list[TextReplace]` (empty for `no_change`), `predicted_effect` (what must change and what must not), `fix_elsewhere` (for `no_change`: where the fix belongs), `owner_questions`. A validator refuses `patch` with no changes and `no_change` with changes.
- `propose_edit(ask, texts, evidence) -> RefineProposal`: calls `request_patch` so the patch is test-applied and corrected once; a `no_change` answer is returned as is, never forced into a patch. `ask(feedback)` is the injected LLM call (sync or async), so tests script it and the host picks the model.
- Evidence discipline, enforced in the evidence builder (2.3), not in the prompt: the proposer sees training cases only; the holdout is used only to score; the history of tried edits and their results is in the evidence so it does not repeat one; the evidence is stored verbatim with the proposal and its digest recorded.

### 2.2 The loop (generic)

`run_refinement(spec, *, runner, scorer, proposer, approve=None)`; `Runner`, `Scorer` and `Proposer` are injected callables (so an external executor, as in cel, is the host's `Runner`; this answers the survey's open question 4: an SDK function with injected seams).

Per iteration: estimate cost (observed cost per run x repeats x cases, stop before the run that would cross the cap, with `SpendCap` underneath: survey 3.7) -> propose -> test-apply -> optional human `approve` callback -> run the candidate texts over every case with repeats -> score -> `accept_repeated` keeps or drops -> record a `Step` (kept, dropped, stopped; reason; spent; parent and child metrics). Stops: every training target passes, the proposer says `no_change`, the patch does not apply (after the one retry), the human declines, budget, `max_iterations`. All bounds are `RefineSpec` fields with named defaults in config (no literals): `max_iterations`, `repeats`, `pass_share`, `extras_tolerance`, `holdout_share`, `budget`.

`RefinementResult`: the steps, the stop reason, the kept texts (or none), total spend. Pure data, JSON-serializable, so a Plato run record stores it.

### 2.3 The vocabulary adapter (what the contract is bound to here)

`jazzx_sdk/pipelines/document/prose_refine.py` (verify the `lint-imports` tier direction in slice R1 before placing; if `pipelines` may not import `evaluation`, the adapter moves to `jazzx_sdk/server/`).

- **Decided evidence.** From the proposal store rows of a pack: the proposals a **person** decided (`decided_via == "user"`): accepted names, rejected names with their notes and the cited excerpt, grouped by source document. Automatic decisions (`decided_via == "automation"`) are not evidence: they are what the pack's thresholds produced, so using them would tune the guidance toward its own thresholds. Undecided and held rows are excluded.
- **Split.** By document, deterministic (`holdout_share`, seed); a document is training or holdout, never both.
- **Runner.** Re-runs `run_prose_vocabulary` on each document with the candidate texts applied to a copy of the pack's `ProseSettings` (guidance, kind guidance, prompt overrides), `repeats` times, against an in-memory store (no filing), reading the candidate names from the build.
- **Scorer.** Targets are `(document, normalized concept or relationship key)` for each person-accepted item; a repeat is good when the run proposes it. Extras are proposed names a person rejected, counted per run for the `train` and `holdout` groups (the over-fire). Names match by `normalize_name`, no judge. The score feeds `accept_repeated`.
- **Pipeline-cause evidence** (survey 3.4d, check the text the system had before blaming reading): the evidence for each missed target carries what the pipeline did with it, taken from `ProseReport`: below the floor, ungrounded quote capped or dropped, unit failure. A miss the pipeline dropped is cause `pipeline`, not `wording`.
- **Cost honesty.** One refinement iteration is documents x repeats LLM calls plus one proposer call. The estimate is shown before the run starts and a run needs an explicit `budget`.

### 2.4 What a proposal record holds

Recommended: a new `Proposal` kind `edit` (not a separate store), so decisions, origin, comments, archive, audit and the review page come for free. The record carries `edit: dict` = `TextEdit`: `file` (which pack text), `changes` (the `TextReplace` list), `cause`, `diagnosis`, `predicted_effect`, `fix_elsewhere`, `owner_questions`, `evidence_digest` (and the evidence stored verbatim beside it in the run record), `result` (accepted, reasons, fixed and broken targets, the repeats, the iteration), and the usual `derived_from` / `superseded_by` chain for successive attempts. Touch points (sized from how `figure` and `catalog` were added): `Proposal` (kind literal, validator, `name`), `ProposalView`, `merge-edits` (writes the pack draft's text through the draft store, as `merge-catalog` does), the Plato client method (Python and JS) and the served spec. A `no_change` answer is filed as a finding on the run (cause, `fix_elsewhere`, `owner_questions`), not as an edit proposal.

Guards: an `edit` proposal is never decided by auto-process. `select_auto` (`vocabulary_review.py`) chooses by confidence and lifecycle state with **no kind filter**, so an edit with a confidence would be accepted automatically unless R5 adds the filter (and a test that fails without it; the same check belongs on every other kind that must be person-only). A person must approve an edit; merging writes to the draft only, publishing stays a separate act.

### 2.5 How Plato exposes it for the UI

- `POST /authoring/review/{pack_id}/refinements` `{run_ids?, documents?, repeats, holdout_share, budget, max_iterations}` -> a queued run record (the extraction runs' pattern); returns the cost estimate and the run id.
- `GET .../refinements/{run_id}`: status, steps so far (so the UI shows progress), stop reason, spend, findings, the edit proposals it filed (by proposal id).
- Edit proposals appear in the existing list (`kind=edit`) with the diagnosis, cause, patch and result; decisions and `merge-edits` use the existing routes. Findings show on the run.
- Clients: `jazzx_plato_client` and `js/plato-client` methods; the guide page and the served spec; the UI work itself is k9-ui's (repointed to Plato), not Plato's.
- What k9-ui still needs outside D and E (regulations, KG analytics, the 71-route surface) is the readiness note's list and is not in this plan.

## 3. E: decided proposals back into guidance

Two channels, one derived and one governed:

1. **Decided memory (run-time, derived, not written).** `decided_memory(store, pack_id, *, max_chars) -> DecidedMemory(text, digest, counts)`: a bounded prompt block built from the person-decided rows: names a reviewer rejected, each with its note and a reason line ("not a concept in this domain"), and a few accepted examples (name, parent, one-line excerpt), most recent and most distinct first, cut at `max_chars` (a pack setting with a named default) with the cut counted, as `list_vocabulary` does. `LLMConceptExtractor` takes it as an optional block placed after the pack guidance. Because it is a pure function of the decided rows, it is **idempotent by construction**: the same decisions give the same text and digest, a rerun writes nothing, and a decision changes the next run's block only. Provenance: the run record and each proposal it files carry `memory_digest` and the count of decisions used, so a reviewer sees what the model was told.
2. **Promotion to the pack's own guidance (governed).** A pattern that holds across many decisions is promoted by D: its patch to `guidance` goes through the `edit` proposal and a person's approval, then `merge-edits`. That is the durable path; channel 1 is the cheap, immediate one.

The `GuidanceStore` is not the target of E: it serves case modes by trigger pattern and approver deployment. Feeding case-time learning from decided proposals is a separate question (a decided concept does not read as a "trigger pattern -> correction") and stays with the learned-knowledge plans.

Rules to hold: only `decided_via == "user"` rows feed memory; a held or archived-run row does not; a rejected name stays rejected after a re-proposal (`_fold`), so the memory block is the only way a rerun learns from it; a user note is data placed in a quoted block, never instructions (it is user text going into a prompt: it is length-cut and fenced).

## 4. Slices (each small, keyless, one commit)

Every test in every slice uses `ScriptedConceptExtractor`, a scripted `ask` and `ScriptedLLM`; none needs a key. Run each slice's tests and the full suite with `env -u OPENAI_API_KEY -u ANTHROPIC_API_KEY -u GEMINI_API_KEY -u GOOGLE_API_KEY -u AI_GATEWAY_API_KEY -u AI_GATEWAY_BASE_HOST` (and the lesson from 2.8.3: a test is not evidence until it fails against the old code; the agents that read an endpoint for a model they do not serve broke keyless hosts, which only a keyless run showed; read the full `lint-imports` output, not its tail). A live smoke is one owner-run script at the end, not a CI test.

| Slice | Content | Size | Proof |
|---|---|---|---|
| R1 | `evaluation/refine/`: `RefineCause`, `RefineAnswer`, validators; `lint-imports` tier check for the adapter location | S | Answer validation; cause round trip; layering contract kept |
| R2 | `propose_edit` over `request_patch`: patch, `no_change`, refusal retried once, history in the evidence | S | Scripted `ask`: a bad `old` is retried with the refusal text; `no_change` is returned, not forced; a repeated edit is refused |
| R3 | `run_refinement` loop with injected runner, scorer, proposer: `accept_repeated`, budget estimate, `Step` records, every stop reason | M | One test per stop reason; a flipped holdout target drops a candidate; budget stops before the run |
| R4 | Vocabulary adapter: decided-evidence builder (person-only, split by document, verbatim digest), runner on an in-memory store, scorer | M | A rejected name re-proposed counts as an extra; automatic decisions excluded; the holdout never appears in the proposer's evidence (asserted on the stored evidence); nothing is filed |
| R5 | `edit` proposal kind, `ProposalView`, `merge-edits` to the draft, auto-process skips edits | M | Merge writes only the draft; an edit is never auto-decided; the supersession chain |
| R6 | E channel 1: `decided_memory`, the extractor's optional block, `memory_digest` provenance | S | Same decisions give the same digest; an automatic decision is excluded; a note is fenced and cut; the prompt the scripted LLM received contains the block |
| R7 | Plato routes `refinements`, run record, the Python and JS clients, spec, guide page | M | Route tests through the Plato app with a scripted LLM; client contract tests; drift tests |
| R8 | `docs/UPGRADING_2_8_3.md`, `docs/` guide page, CHANGELOG, and the owner-run live smoke script (one document, one repeat, capped) | S | Doc check; the script is the owner's to run |
| R9 | Reuse proof: a test that drives `run_refinement` with a file-backed runner stand-in (results folders, as cel's executor does) and no SDK pipeline | S | Passes with only the generic package imported |

R1 to R3 are the cel-reusable core and can land first; R4 to R7 are the Plato and k9-ui path.

## 5. OWNER decisions that gate it

**Q1. Release of a held proposal by the dependency pack's owner ("route b").** Today only `place` ships (the reviewer picks a layer they can write). Route (b) lets whoever may write the dependency pack accept the item in that pack's own review.
- (a) Do not build route (b) now; `place` only. Pro: nothing to build, no cross-pack write path, refinement does not need it (held rows are not decided evidence). Con: a reviewer who cannot write the standards pack has no way to get the item to its owner except a comment.
- (b) Forward: `place` gains a `forward` target that files a new proposal in the owner pack's queue (`derived_from` the held one, same evidence), and the held original stays held until that one is decided. Pro: reuses the queue, audit and permissions; no new permission model. Con: S to M; a second row to keep consistent; the owner's queue gets items it did not extract.
- (c) The owner acts on the held row in place across packs. Pro: one row. Con: a cross-pack write, which the author-role rules do not allow today.
- **Recommendation: (a) for 2.8.3**, (b) when a real owner asks. D and E do not depend on it.

**Q2. One set of confidence bands in the pack profile.** Today: the server's display bands 0.8 / 0.5 (`ConfidenceStats.high_from`, `medium_from`), the pack's auto-process thresholds (`accept_at`, `reject_below`, shipped), K9's UI 0.9 / 0.7 (the review map found K9's 0.9 / 0.3 are auto-process thresholds, not bands), and cel's evidence floor 0.6.
- (a) Leave as is: bands are display, thresholds are decisions, no new key. Pro: no change. Con: a refinement run has no stated floor for what counts as evidence, and K9 still shows 0.9 / 0.7.
- (b) One `review.bands` block (`high_from`, `medium_from`) in `extraction/prose.yaml`, default 0.8 / 0.5, read by the summary, the pack-aware UI labels and the refinement spec; `auto_process` thresholds stay separate keys. Pro: one place for what "high" means; K9 or cel set theirs as data; no behavior change at the defaults. Con: a pack-settings key and a migration note.
- (c) Per consumer. Pro: no SDK decision. Con: the drift that raised the question.
- **Recommendation: (b)**, and refinement uses only person decisions, so it needs no confidence floor of its own.

**Q3. Is `place` alone enough?** The question behind it: when a refinement (or a reviewer) finds the fix belongs elsewhere (another layer, the owner of a reference), what does the system do with that?
- (a) `place` alone; a `no_change` finding with `fix_elsewhere` and `owner_questions` is stored on the run and shown, and a person acts outside the system. Pro: nothing new; honest about a bad expectation or a pipeline fault not being "fixed" by editing text. Con: the finding has no owner or status.
- (b) A typed `route` act: send a finding or a proposal to an owner (pack or role) as a tracked item. Pro: a finding cannot be lost. Con: a notification and ownership model the SDK does not have; S to M and a new surface.
- (c) A `reference` feedback path: a finding with cause `reference` becomes a proposal to change the decided expectation (the survey's `truth` path). Pro: closes the loop to the reference. Con: it lets automation question a person's decision; needs its own review rules.
- **Recommendation: (a) now**, with the finding as a typed record (`cause`, `fix_elsewhere`, `owner_questions`) and a comment thread, so (b) or (c) can be added when a real consumer needs them.

Two further decisions to put in the same message: **(i)** the `edit` proposal kind (recommended) versus a separate refinement store (less reuse, simpler blast radius); **(ii)** whether refinement is 2.8.3's only new write path or also gets an owner-run live smoke before release (recommended: the script at R8, a few cents, capped, run by the owner).

## 6. The 2.8.3 upgrade guide and review cost

Adds to `docs/UPGRADING_2_8_3.md`: `evaluation.refine` (the contract, the loop, the injected seams, the stop reasons and the bounds that are parameters); the `edit` proposal kind and `merge-edits` (a host that switches on `Proposal.kind` or `ProposalView.kind` must handle `edit`); `decided_memory` and the extractor's optional block, with the pack setting for its length; `review.bands` if Q2 is (b); the Plato routes and client methods; the cost warning (documents x repeats x iterations calls, an explicit `budget` is required). Breaking: only the new kind for exhaustive switches.

Review cost: R1 to R3 are a new package with its own tests (one review round each at about the 2.8.3 per-commit rate); R4 to R7 touch the proposal model, the review router and the clients, which is where the 2.8.3 rounds found real defects (key shapes, identity, layering). Expect **two to three full-range review rounds** for the set, against the three rounds and about 3.6 USD the final pass of 2.8.3 cost, and one round for R1 to R3 alone if they land first. The adversarial reviewer should be told the family up front: every reader of `Proposal.kind`, every place that treats a decision as evidence (`decided_via`), and every place a refinement run could write to the real store.

## 7. Risks

- Cost and noise: refinement spends real tokens and the system is noisy; the repeat-aware accept rule and the holdout are the defense, and with three repeats a two-in-three pass share is one flip from failing (said in `accept_repeated`'s docstring). A pack with few decided items gives too little evidence: the run refuses below a minimum (a named setting) instead of guessing.
- Circularity: the scorer's gold is people's decisions; if people decided under a bad guidance text the loop reinforces it. The `reference` cause and the finding exist so the proposer can say so instead of editing text.
- Prompt injection through a reviewer's note or an excerpt: notes and excerpts are fenced, cut and never placed as instructions (R4, R6 tests).
- The new `edit` kind widens a union that exhaustive consumers match on (jaci, k9-ui mapping): listed in the guide and in the Plato spec diff.

## 8. Follow-ups after R10 (not built; each needs an owner call)

- A configurable "enough decisions" threshold: the queue summary reports `refinement.decided_since` and a screen decides what is enough; a pack-level `review.refine_after` would let Plato say it once for every client.
- Order the missed targets in the evidence by state (never produced first), and drop `capped` ones the pack filed anyway.
- A step hook in `run_refinement` so the step log lines and a poller see each step as it finishes (today they are written when the loop ends).
- A run tracer for refinement runs (extraction runs emit none from the server today): one traced run per refinement with tags for pack, run id, stop reason and spent.
- Pack-owned list of edit targets beyond guidance and document kinds, once a pack asks for it.
