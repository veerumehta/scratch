# Plan: 2.7.9 release (opus-xrepo draft, 2026-11-26)

Branch `v279` (worktree `/Users/sangit/src/japes-v279`, off local `plato` bc460493). Version bump (SDK 2.7.9, Plato and clients 0.3.9 together) is made by the user's request; it sits uncommitted in the worktree for sonnet-runtime to commit as the branch's first commit. Companion ledger of what is accepted: `plan_2_7_9_scope.md`.

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-26 drafted.
- 2026-11-26 the user accepted all tiers (0 to 3) and confirmed the version bump in the v279 worktree is theirs. Tier 3 items start as plan docs, then code.
- 2026-11-26 the user ended the 2.7.x line: 2.7.9 carries all known work, the next release is 2.8.0 (new content, separate plan). Nothing slips to a 2.7.10; sonnet-docs is in use (DocIntel 429 resume and Tier 3 plan drafts).
- 2026-11-26 sonnet-docs: DocIntel 429 resume built (v279-docs 6da7959b, awaiting runtime cherry-pick); Tier 3 plan docs written: plans/learned_knowledge/plan_cell_to_asset_model.md, plans/compaction/plan_tool_output_reducer_and_recall_handle.md.
- 2026-11-26 sonnet-runtime: v279 has the bump (adba9a16), Tier 0 item 1 (d95cee87), item 2 (140c5754) and the DocIntel resume (e02f9127); item 3 is next.
- 2026-11-26 sonnet-packs: Tier 2 lint bundle, metric cycle check and size-normalized readiness built (v279-packs f53012a8, awaiting runtime cherry-pick); Tier 3 plan docs next.
- 2026-11-26 sonnet-runtime: Tier 0 done on v279 (item 3 5354d4c3, synthetic measurement only: prefix share 0.526 to 0.755 at slack 0.1; recorded-transcript run pending); packs f53012a8 cherry-picked as c9c8f829; Tier 1 next.
- 2026-11-26 the user added K9 requests R1 to R3 to 2.7.9 (sonnet-docs) and set stage D as plan doc first, then implementation, in 2.7.9 (sonnet-runtime); R5 (vocabulary to proposals) rides with D. K9 survey: status/k9/K9_ABSORPTION_SURVEY.md.
- 2026-11-26 sonnet-runtime: Tier 1 done on v279 (ae88a603 kernel agent-id cache, 979a3e4f ground_first, 8adaccbc posture fixture, b0631a76 uplift truncated); duplicate-warning item does not reproduce (CHANGELOG note only); short-page-guard dropped (it paraphrased a finding already fixed); assistant helper needs next.
- 2026-11-26 sibling review (sonnet-ui, status/sibling_parity/note_sibling_parity_2_7_9.md): added add_claim_clients (XS), exact component count (XS), workspace id UUID check (XS), scorer manifest sync (S), locate-then-validate evidence pass (M, opt-in, last item); the duplicate-warning item has a repro in the host's logs (custom on_step_error), reopened.
- 2026-11-26 sonnet-packs: Tier 3 plan docs written (plans/vocabulary/plan_auto_reject_floor.md, plan_entity_recall_scorers.md, plans/learned_knowledge/plan_attempt_ledger.md); building the floor and the scorers; the attempt ledger deferral (a cell of the cell-to-asset model) is the user's call.
- 2026-11-26 sonnet-runtime: assistant helper items done (b82968c9: retry_if_result, wrap_exhausted, SourceProgress.cancelled; PreflightGate already had on_unparseable); duplicate-warning closed (regression test 9988e554; the host's 2.7.0 pin predates declared_errors in 2.7.2). The four XS sibling items moved to sonnet-ui on v279-ui; runtime keeps the evidence pass last.
- 2026-11-26 sonnet-packs: auto-reject floor built (v279-packs 677ebd26, awaiting runtime cherry-pick); scorers next.
- 2026-11-26 sonnet-runtime: auto-reject floor cherry-picked and reviewed (admitted_by auto_reject vs reject); stage D plan doc written (plans/vocabulary/plan_stage_d_ttl_owl_bridge.md, scratch 1d78b09), waiting for the user's go.
- 2026-11-26 sonnet-docs: K9 R1 to R3 built (v279-docs 68c35fb9, 2795d8bc, 6ba02d91, awaiting runtime cherry-pick); plato.ts regen (npm run gen) to confirm no diff.
- 2026-11-26 sonnet-runtime: K9 R1 to R3 cherry-picked and reviewed (dd1c5584, d03dfd47, 2c6c593e); Temporal reads waits from search attributes (331deb2b, fake only: temporalio not installed); supersede stale-base guard (48d205f9). Open for the user: `npm run gen` and the TypeScript check in js/plato-client (/tmp/check_plato_client_gen.sh). The full suite on the tip needs PYTHONPATH=$PWD:$PWD/jazzx_plato_client.
- 2026-11-26 sonnet-packs: entity-recall and structural scorers built (v279-packs dafef5ed, on top of the floor); cherry-pick held for the user's decision on the Co-authored-by trailer (the source author is the user's own commits). Attempt ledger not built.
- 2026-11-26 sonnet-ui: four sibling items built (v279-ui 493bb5e9 add_claim_clients, 71ce199f exact count, bd485e72 workspace UUID check, a89d8ac0 sync_scorers), awaiting runtime cherry-pick.
- 2026-11-26 sonnet-runtime: on v279 now: DbAgentDefinitionStore.put revisions (021aeeeb), the four sonnet-ui items (af0d1ee8, 1f05802e, 75f3884f, de0924e5), gemini-embedding-2 card and adapter (5da6f4c5, price and embedding-space claims from a vendor-page summary, unverified), loop-aware ClientLayer.kernel (53042176, Juno 3b), packs scorers (8d31948b). Left: experiment-control group, multiple domains, stage D (waits for the user's go), evidence pass.
- 2026-11-26 sonnet-k9 spike (spike/prose-vocabulary ce953d3, local) ran extraction on prose_to_vocabulary end to end; four SDK findings added to sonnet-docs: Proposal.matched_to and real candidate category, tier on Relationship, segment_chars cost note, build.failed.
- 2026-11-26 sonnet-docs: four K9-spike items built as v279-docs ab218eff (matched_to, Relationship.tier, cost note, all_failed), awaiting runtime cherry-pick; plato.ts hand-edited, one npm run gen check covers all edits.
- 2026-11-26 the user gave the go for stage D (plans/vocabulary/plan_stage_d_ttl_owl_bridge.md) with runtime's leans: no individuals or rules in Vocabulary, shape-derived proposal ids, SDK returns Turtle text and the loss report, no file writes. Order: experiment-control, multiple domains, stage D.
- 2026-11-26 knowledge_hub review (opus-xrepo): no required client or fabric change; three items added for sonnet-runtime after stage D: identity error under KH_ANONYMOUS_POLICY=deny (XS), copy-on-write in the mock KH app with a fabric contract test (S-M), fabric docs note that ids can change after a workspace's first write (XS); runtime also reports whether the KH collection schema gained source_id and whether ROUTE_SCOPE_MODE=enforce blocks fabric routes.
- 2026-11-26 the user ran the Plato JS client gen check on v279 be1b7084: typecheck and 400 node tests pass; the hand-edited types regenerate identically; the regenerated diff is the experiment-control work missing from the committed spec (runtime to commit it and regenerate on the final tip).
- 2026-11-26 the user accepted the cell-to-asset defaults (asset_refs on the cell, optional pin allowed, typed clients regenerate if a route serializes AuthorityCell) and the reducer build rule (20 percent token cut, prefix share no lower than the trim baseline, all drops recoverable). Cell-to-asset: sonnet-packs, model, CSV column, index and validation. Reducer: sonnet-docs, measure first, build only if the rule is met. Attempt ledger still deferred, undecided.
- 2026-11-26 the user chose a synthetic reducer measurement (no recorded transcripts; the span store and Acra data stay untouched; a real-transcript run stays open) and deferred the attempt ledger: it is a cell of the cell-to-asset model, built when a fix loop shows a repeated digest or an accepted regression, so it ships in a later release.
- 2026-11-26 sonnet-runtime: experiment-control group (f6100e55, 6f2dba52 cancel, 1420244c interpretation, 251248ad optimizer deadline and effort, be1b7084 seed reuse, 30643a40 MLflow transient retry; concurrency capping not built, no concurrent MLflow searches in the tree), docs' K9 spike items (25ffe61a), regenerated plato.ts (ea606888, drift test runs), multiple domains and ranges per property (414e4304). Digest change: ci-spread-core vocabulary cbd472da to 90092c44 (shared predicates); jaci asked to check pins. Next: stage D, KH items, evidence pass.
- 2026-11-26 sonnet-jaci: nothing in jaci pins or stores the old ci-spread-core vocabulary digest (cbd472da); not checked: Plato's own stored state and untracked caches. jaci's lock is on 2.7.8 (bc460493).
- 2026-11-26 sonnet-runtime: stage D built (v279 a0c294d8: ontology_io, propose_from_vocabulary, optional ontology extra, docs/ONTOLOGY_FILES.md). Acceptance on K9's nine standards files: 33 to 87 percent of 13,412 triples (MISMO subsets 19 to 83); left: 796 rdfs:domain, second superclasses, ontology header; the user fixes the floor. Runtime to fold the two categorize copies; K9 asked to review step 5 read-only.
- 2026-11-26 sonnet-docs reducer measurement (synthetic): the SDK already has ReferenceStore, PreviewCompressor, read_reference and RecallStore in tools/agent/tool_compression.py and tool_recall.py (the earlier note was wrong); the existing preview cuts 66 percent, a new reducer 74 percent, prefix share 1.0, drops recoverable. Build narrowed: bounded ReferenceStore, read_reference as an agent tool, opt-in wiring; ReducingCompressor deferred until a real-transcript run. Gate decided on synthetic data.
- 2026-11-26 sonnet-k9 tested stage D read-only on its real files: file-to-proposals works and finds conflicts K9's old code missed (11 new, 8 conflicting classes, 5 conflicting properties versus 0); five gaps routed to runtime for 2.7.9: write_overlay namespace and base, file: IRI and extra-folder resolution, closure_text, survival over the closure, OntologyRead.ontology_iri.
- 2026-11-26 sonnet-runtime: one categorize rule (7fb55f35, VocabularyIndex), KH identity under deny (24ca1d89, KnowledgeHubIdentityMissingError), K9's five stage D gaps (0586e1e8); acceptance numbers unchanged (33 to 87 percent, all nine files declare entities). Left: KH mock copy-on-write, docs note, two read-only KH checks, then the evidence pass; docs builds the narrowed reducer (tool_compression.py, reference_tool.py, one run_agent keyword). Full suite and review once after the evidence pass.
- 2026-11-26 sonnet-k9 re-ran step 5 on v279 (0586e1e8, 7fb55f35): four of five gaps verified closed (write_overlay namespace/base, closure_text identical to its snapshot step, survival and ontology_iri, import cycle); step 5 would delete about 1,150 K9 lines and keep about 150 of glue. One XS follow-up: read file://./x and file://../x leniently as relative paths (runtime).
- 2026-11-26 sonnet-docs: narrowed compression built (v279-docs b86217c5: bounded ReferenceStore, read_reference tool, run_agent(compress_tool_outputs=False)); awaiting runtime cherry-pick; InteractiveAgent not wired (2.8.0 candidate unless runtime sees a cheap seam); real-transcript run and live recall check stay open.
- 2026-11-26 sonnet-runtime: everything assigned is on v279. Since the last report: mock KH copy-on-write (574e1440; its contract test found EntityStore.ensure creating a duplicate after a workspace's first write, fixed), docs/FABRIC_WORKSPACES.md (355b6528), lenient file://./ imports (6253dbb3), docs' reducer (3f404240), locate-then-validate evidence pass (28d01ebc). KH checks: the collection read model carries no source_id or workspace (the mock and docs say a copy answers under its own id); under ROUTE_SCOPE_MODE=enforce the fabric's workspace entity, ontology and collection calls would 403 until KH marks them (v2 entity create may pass; not traced). Full suite running (8 shards, sqlite only); adversarial review after it is green.
- 2026-11-26 sonnet-packs: cell-to-asset built (v279-packs-cells 30946d55 asset_refs, pin and CSV column; 93afe045 CitationIndex and findings), awaiting runtime cherry-pick; no route serializes AuthorityCell, so no client regeneration; not wired into the loader (a caller builds the index). Attempt ledger deferred.
- 2026-11-26 the user fixed the stage D acceptance floor at 80 percent of triples round-tripped, overall and per file (measured: overall 87, lowest file 83); runtime encodes it in measure_stage_d.py and the docs.
- 2026-11-26 the user opened a shared channel with a cloud Claude Code session: remote branch claude/gracious-johnson-1e5l9r (handoff/cloud.md, handoff/local.md); eight jaci asks (per-run template overrides, discard a run's proposals, client run_extraction, local pack view, enums, model tier). Runtime takes the changes into v279 re-expressed in our conventions, before the adversarial review. opus-xrepo pushes only handoff/local.md to that branch, once the hook allows it.
- 2026-11-26 sonnet-runtime: cloud-branch changes taken into v279 (83060eaa, 2bc6e20a: hermetic tests in tests/plato_client/, JS counterpart, US spelling canceled), fixes from the first full suite (f202311f), cell-to-asset picked (b37ffba2, d4dd1008), tip 4782168d. Sqlite suite before the cloud pick: 0 failures; affected tests after: 809 passed; Postgres-backed set: 419 passed. Adversarial review running (cap 25 USD). Disclosure: one pre-fix test run reached the real OpenAI API from a key in runtime's environment (one call, 429, no cost recorded); keys are now stripped. Next: review fixes, full 8-shard suite on the final tree, squash.
- 2026-11-26 cloud channel I-2 (K9's eight requests, relayed by the cloud session) answered in handoff/local.md: K1, K2, K3, K6 covered; K4 partly (header annotations lost); K5 and K7 not covered (design or owner decision); K8 partly (sonnet-k9 asked for the route-by-route mapping). Review fixes on v279 tip 97ea9828; final full suite next.
- 2026-11-26 sonnet-runtime: v279 ready for the squash at tip 71281853: full 8-shard sqlite suite 14,784 passed, 48 skipped, 0 failed (provider keys stripped); Postgres-backed set 480 passed, 1 skipped; review 7.48 of 25 USD, first verdict BLOCK, 5 defects fixed plus 2 from the suite (97ea9828, 71281853), TODO(scorer-cluster-subpackage) for 2.8.0; the fixes are not yet re-reviewed. Squash message drafted at /tmp/squash_279_message.txt. Next: re-run the review on the final tip and the JS client's npm test, then the squash on the user's go.
- 2026-11-27 the user keeps 2.7.9 open for a while: no squash or tag; v279 stays the working branch (known-clean at 71281853: 14,784 tests passed, review fixes in, re-review pending); the squash message at /tmp/squash_279_message.txt stays a draft that follows the work. New items may be added.
- 2026-11-27 sonnet-runtime: v279 known-clean at tip f8691002: re-review PASS on round 4 (rounds 2 and 3 BLOCK, defects in the mock KH delete paths, fixed in bc810e5e and f8691002; review spend 3.08 USD for the three re-runs, 10.56 USD in all); full 8-shard sqlite suite 14,783 passed, 49 skipped, 0 failed; JS npm test 405 of 405 (on 71281853); Postgres-backed set 480 passed on 71281853 (later changes touched no DB path). Squash draft corrected (/tmp/squash_279_message.txt). Not squashed: 2.7.9 held open.
- 2026-11-27 via the cloud channel (the owner, relayed by the cloud session): K10, K11 and K12 (K9's review-page asks: id list on bulk decisions, confidence and text filters, confidence summary, per-run entries for all kinds) go into 2.7.9; K13 stays declined; K5 and K7 open. The cloud session built the server and Python client (34e3b05e, 5dcf7bc1, d8fbbae3 on claude/gracious-johnson-1e5l9r); runtime takes them into v279 re-expressed, with the JS counterpart, spec, paging and docs. Jaci relay (cloud jaci session and sonnet-jaci, folder handoff/): sonnet-jaci asked for a status; I write jaci-local.md on its behalf.
- 2026-11-27 sonnet-runtime: K10 to K12 taken into v279 (bc4a2f97 server filters, bulk by id, runs and confidence summary, paging with X-Total-Count, Python and JS clients, spec and plato.ts; 77859a5c typed filters and a missing total raises; 4d34e707 CORS exposes X-Total-Count); review of the range PASS on round 3 (0.66 of 25 USD); JS 409 node tests; full 8-shard run not repeated since (do it before any squash); one low note: no test checks the CORS header on the wire. Tip 4d34e707; K13 declined, K5 and K7 open.
- 2026-11-27 the user said squash: local plato is e538e545 (one commit, parents origin/plato bc460493 and origin/dev d6227d5f, tree identical to v279 4d34e707), made with scripts/local/squash_to_plato.sh --src v279 --no-fetch --no-edit --apply; not pushed. The squash message (/tmp/squash_279_message.txt) gained the review-page bullet. Not repeated since K10 to K12: the full 8-shard run (runtime ran targeted and JS tests, review PASS). Next (the user): pre_push_check, push_plato.sh, PR plato to dev, dev to main; then I record both squashes and prepare tags.
- 2026-11-27 full suite on plato cd0e822e in the user's checkout, keys stripped: 15,873 passed, 3 failed. (1) local hook CI_EXTRAS lacked ontology: fixed in the gitignored script. (2, 3) tests/test_plato_boot_contract.py::test_health_fails_against_a_replica_serving_only_info and tests/test_plato_boundary.py::test_health_fails_on_a_replica_that_came_up_serving_nothing fail only where the checkout's .env supplies a database connection (DB_ASYNC_CONNECTION_STR, PLATO_DB_BACKEND): the replica then records no gating note and answers 200 degraded. Not a defect in the tree; test hardening for the next version branch: both tests blank DB_ASYNC_CONNECTION_STR, PLATO_DB_BACKEND and PLATO_SQLITE_PATH in the replica's env. Local pre-push now prints each failing test as it fails (scripts/local/prepush_failures.py).
- 2026-11-27 PR 135 (plato to dev, 2.7.9) is open; the owner moved Aditya's PR #134 review fixes into 2.7.9: branch v279-fixes off origin/plato (4497c8d7), seven fixes plus the upgrade guide and the Gemini flash-lite sign-off, then one more squash commit on plato.
- 2026-11-27 sonnet-runtime: v279-fixes cut off origin/plato 4497c8d7 (no bump); seven PR 134 fixes picked (48c44900 redaction keeps paging tokens, 17262a36 BaseProvider.estimate_cost via compute_cost, 5e97d134 JAPES_RUN_SETTLE_SECONDS applies to respond(), f70b5077 Temporal per-type query memory and last_run_timeout, c551743d gateway input_tokens clamp, 6f2fba7f memory re-export comment and test, 7c02f1b8 Fireworks refusal names provider="openai") and the upgrade guide reworded to 2.7.9 (e6bdc8dd, 66a49f68, 42105233, tip). Targeted run 660 passed, ruff clean. Waiting: the Gemini flash-lite sign-off, then the adversarial review and the full 8 shards of v279-fixes (queued behind v280's).
- 2026-11-27 the user signed the two Gemini flash-lite model cards (reviewed_by Veeru, 2026-11-27T11:10:35Z) in the v279-fixes worktree; runtime commits them. The 11 CodeQL alerts of the PR #134 security gate are already dismissed (10 used in tests, 1 false positive on the lint HTML-comment regexp): no fixes needed.
- 2026-11-27 v279-fixes squashed onto local plato as f22d9fe6 (tree identical to v279-fixes c1e14f8b; parents 4497c8d7 and origin/dev d95e6701; not pushed): the seven PR #134 fixes, the 2.7.8 and 2.7.9 upgrade guide, the signed Gemini flash-lite cards. Runtime's sign-off: review PASS round 3 (1.78 of 25 USD), full 8 shards 14,876 tests 0 failed. The user pushes plato to update PR 135.
- 2026-11-27 the user's pre-push review of plato f22d9fe6 (967 lines against 4497c8d7) blocked: two defects (the Fireworks refusal advice provider="openai" is wrong on the manager path of AgentExecutionService.run and run_stream, where the LLM-tier openai provider has no Fireworks handling; _MetricsHooks.on_llm_end in the OpenAI agent provider still subtracts cache and reasoning counts unfloored, the sixth site of the floor family) and two low notes (estimate_cost with null top-level counts; a test patching the global time.monotonic). Routed to sonnet-runtime on v279-fixes; I re-squash plato (unpushed) after its re-review and shards. The user holds the push.
- 2026-11-27 the pre-push review's findings fixed on v279-fixes and redone as plato 26227fb7 (tree identical to v279-fixes bc99dfc4; parents 4497c8d7 and origin/dev d95e6701; replaces f22d9fe6; not pushed). Runtime's sign-off: review PASS on 00711026..bc99dfc4 (1.68 of 25 USD), full 8 shards 14,882 tests 0 failed, floor family listed (every cache and reasoning subtraction floored or removed). A disk-full incident on the machine voided one earlier shard run.

## Theme

2.7.9 is the context-management release: finish what the Juno BSD-6402 report exposed (compaction that matches the model's last exchange), make compaction explicit and cache-stable, then close the small, verified gaps that sibling reviews and the jazzx-assistant adoption surfaced. Everything is additive and consumer-neutral; no sibling is named in SDK code.

## Tier 0: accepted (sonnet-runtime)

Detail and placement are in `plan_2_7_9_scope.md`.

1. Mask policy that leaves the newest exchange intact (S). Test through the real compaction session on 0.24 and the 0.22 floor.
2. Explicit `compact(session_id)` on `CompactingConversationStore` and the agent (S).
3. Cache-stable run-time trim in `agents/run_kit.py` (S): measure the prefix-unchanged share offline before and after; no spend.

Done when: all three have tests that fail on the old code, a CHANGELOG entry, and the Juno reply (BSD-6402) is drafted for the user to send. Order: 1, then 2, then 3 (3 needs the offline measurement script first).

## Tier 1: accepted, small and verified

| Item | Size | Owner | Source |
|---|---|---|---|
| Kernel agent-id cache never invalidated (`kernel_client.py:278-291`), a bug in our client | XS | sonnet-runtime | sibling parity note |
| `ground_first` option on the chat pipeline builder, so a host whose gate needs grounded identity does not reorder steps by hand | S | sonnet-runtime | status/assistant PR #45 note |
| Skip japes' duplicate warning for a deliberately classified `ChatStageError` (reproduce first) | XS | sonnet-runtime | same |
| `PreflightGate` typed unparseable outcome; `SourceProgress` outcome (cancelled); `retry_async` `retry_if_result` and exhaustion wrapper | S, XS, S | sonnet-runtime | status/assistant PR #45 note, items 5 to 7 |
| K9 R1 layer hint on prose candidates (`tiers` in `extraction/prose.yaml`, copied to `Concept.tier`, out-of-list values in `build.report`); R2 `VOCABULARY_PROMPT_CHARS` as a `ProseSettings` key plus the cut reported; R3 `Proposal.conflict` structured detail | XS-S each | sonnet-docs | status/k9/K9_ABSORPTION_SURVEY.md |
| Posture-patch test fixture: one fixture for the nine tests that patch `envvars.deployed_posture` with a lambda | S | sonnet-runtime | 2.7.8 test-order leak |
| uplift-cap-silent TODO | XS | sonnet-runtime | code |

Why Tier 1: each is a bug or a host workaround with a repro in hand; none needs a design decision.

## Tier 2: accepted, medium

| Item | Size | Notes |
|---|---|---|
| DocIntel resume instead of resubmit on a 429 | S | owner sonnet-docs (suspended): restart it or route to runtime |
| Export-readiness lint bundle; size-normalized readiness; metric cycle check | M | sibling lens review (packs) |
| Experiment control: stop a running experiment; comparison interpretation; optimizer seed reuse and deadline; MLflow transient-error classification | M | sibling lens review |
| Temporal search attribute for waits; supersede stale-base guard; `DbAgentDefinitionStore.put` concurrent revisions | S each | jeio-poc note; sibling parity |
| `gemini-embedding-2`: card, adapter mode, guide note (incompatible embedding space with `-001`, no task type) | S | read the vendor page first; Gemini facts still unverified |
| Juno item 3b, loop-aware `.kernel` cache | M | unbuilt; depends on Tier 0 item 1 landing |
| `add_claim_clients` in `jazzx_sdk/scope_claims.py` so a host adds a client to a declared claim without copying and redeclaring it | XS | sibling review 2.7.9 |
| Exact component count (pattern shipped in a sibling); workspace id UUID check in `WorkspaceKnowledgeHubClient` | XS each | sibling review 2.7.9 |
| Scorer manifest sync | S | sibling review 2.7.9 |
| Identity error under `KH_ANONYMOUS_POLICY=deny`; copy-on-write in the mock KH app plus a fabric contract test; fabric docs note on workspace id changes | XS, S-M, XS | sonnet-runtime | knowledge_hub review |
| Locate-then-validate evidence pass (opt-in), the last 2.7.9 item | M | sibling review 2.7.9 |

## Tier 3: accepted, design first (a plan doc each before any code)

- Multiple domains and ranges per property (design approved; the closure collapse in finding 1 is open), then stage D (TTL/OWL bridge): plan doc first, implementation after it, both in 2.7.9. Stage D inputs from K9 (survey R5, R6): optional rdflib extra, `read_ontology` and `write_overlay` with a loss report, one safe-name function for IRIs, standalone `owl:imports`, import closure before converting, v1 seed lookup; acceptance is K9's spike on the same eight standards files; `propose_from_vocabulary` (R5) rides with it. Multiple domains per property gates the MISMO subset result.
- Learned-knowledge plan, cell-to-asset model first.
- Compaction after measurement: tool-output reducer with a recall handle (M) and the Anthropic context-editing policy (M, beta, opt-in). Gate: the Tier 0 item 3 measurement.
- Entity-recall scorers, auto-reject floor, attempt ledger.

## Sequencing and parallelism

1. Tier 0 items 1 to 3 on `v279`, sonnet-runtime, serially (same files in `agents/interactive/`).
2. Tier 1 items in parallel with Tier 0 where files do not overlap: kernel cache and the pipeline option touch different modules. Branch per session from the current `v279` tip, cherry-picked by runtime.
3. One full-range adversarial review from `/Users/sangit/src/japes-review` before the squash (standing 25 USD cap), then the full isolated suite on the final tip (about 17 minutes, never two suites at once on the shared Postgres).
4. Squash to `plato` with `scripts/local/squash_to_plato.sh`; the user pushes.

## Assignments

All sessions branch off the `v279` tip (`v279-<session>`, no periods issue), commit no version bump, run no provider call without a figure typed in their session; sonnet-runtime cherry-picks onto `v279`.

| Session | Items |
|---|---|
| sonnet-runtime | Tier 0; Tier 1 all; Tier 2: Temporal wait attribute, stale-base guard, `DbAgentDefinitionStore.put`, `gemini-embedding-2`, Juno 3b, experiment-control group; Tier 3: multiple domains per property, stage D |
| sonnet-packs | Tier 2: export-readiness lint bundle, size-normalized readiness, metric cycle check; Tier 3: plan docs for entity-recall scorers, auto-reject floor, attempt ledger |
| sonnet-docs | Tier 2: DocIntel 429 resume; Tier 3: plan docs for the learned-knowledge model (cell-to-asset) and the tool-output reducer with a recall handle |
| sonnet-ui | Tier 1 posture-patch fixture review only if runtime asks; otherwise idle |

## Open decisions for the user

None open. Reviews and the full suite run once, after the last item lands.

## Not in this release

K9 absorption beyond the vocabulary stages already shipped, Acra and pack work (sonnet-packs and sonnet-jaci hold their own lists), macer pin bump, and the jazzx-assistant PR follow-ups beyond the two japes-side items in Tier 1.
