# note_layer_symmetry_and_folders_2_7_8

Author: Virendra Mehta · 2026-11-25 · read-only analysis of the v278 tree (part 2 of 2; part 1 is `note_plato_vs_sdk_2_7_8.md` in this folder). Decides nothing; sections C, A and B each end with the items worth a slice.

Method: AST import edges over every tracked `.py`, `lint-imports` run from the repo root (6 kept, 0 broken), code reads for the symmetry families. I re-checked four claims by hand (marked "checked"); the rest come from the three read-only audits and say so where something is unverified. No test, move or edit was run in the v278 tree.

## Summary

| Section | Rows | Real issue | Deliberate, covered or not worth churn |
|---|---|---|---|
| A. Folders (A1 table) | 14 | 6 (#1 to #6) | 8 (#7 to #14: marginal, no payoff, or already structured) |
| B. Symmetry (8 families) | 50 asymmetries | 22 drift, of which 6 groups are worth fixing (B1) | 28 deliberate |
| C. Layering | 12 | 7 (#1 to #7) | 5 (#8 to #12) |

## Corrections to the stats

- tests/ is not flat everywhere: 757 `test_*.py`, `conftest.py` and 8 helper modules sit in the root (766), and about 235 files already live in about 25 subfolders.
- `jazzx_sdk/pack` has 101 flat modules (102 with `__init__`) and no subpackage (checked); `server` has 40 flat (41 with `__init__`) and none (checked).
- 73 of 97 package `__init__` files import something. CLAUDE.md states "import nothing" only under Pipelines, and all five pipelines `__init__` files are clean; the rest are deliberate re-export surfaces, guarded by `tests/test_import_boundary.py`.

## A. Folder hierarchy

### A1. Violations of rule 7, by value

| # | Directory | Cluster (files) | Importer files | Cost | Verdict |
|---|---|---|---|---|---|
| 1 | `pack` (101 flat, 0 subpackages) | `catalog` (catalog, catalog_adopt, catalog_merge, catalog_proposals, catalog_reference_db, catalog_references; 38), `documents` (document_adopt, _merge, _proposals, _reference, _reference_db, _registry; 22), `rules` (rule_cases, _fix, _merge, _reads, _rows, _trial, _view; 23), `jtbd` (jtbd_align, _compare, _import, _match, _match_model, jtbdset_export, jtbdset_lint, job_references; 27), `lint` (lint, lint_comments, _fix, _remedies, _runs; 42), `corrections` (5; 16), `guidance` (guidance_sweep, guidance_uplift, guideline_extract, guidelines, guidelines_db; 24); smaller: blueprint (3), activation (3), figures (2) | 236 files import any pack module (176 tests, 27 plato, 32 sdk); about 25 quoted dotted paths in monkeypatch strings; 15 non-py files cite `jazzx_sdk.pack.assessment` or `evidence_tools` (seed-pack YAML comments, `ENCODING_NOTES.md`, docs); jaci, juno, macer and k9 import `assessment` (8), `check` (4), `schemas` (3), `store`, `roots`, `ledger`, `blueprint*` | Scriptable (rewrite imports, literals, YAML comments); `pack/__init__.py` re-exports (L18-37) and 7 `.importlinter` references by hand. Keep the externally used modules at the pack root. | Real, the one directory far past the limit with no structure. Do `rules`, `documents`, `catalog` first (no external users). |
| 2 | `evaluation` (48 flat, 6 subpackages) | `experiment/` already exists: experiments, experiments_db, experiment_comparison, comparison_export, path_comparison, variants, variants_export (24); new `scorers/` (adjudication_scorers, citation_scorer, classification_scorers, custom_scorers, custom_scorers_db, split_scorers, trial_scorers, scorers; 52); datasets, datasets_db, dataset_csv (38, 6 plato) | see column | Scriptable; keep `evaluation.feedback` (8 external) and `evaluation.scorers` (2 external) paths | Real, medium-high. Fold the experiment cluster into `experiment/` first. |
| 3 | `server` (40 flat, no subpackage) | routers: console_api, eval_api, expert_api, feedback_api, policy_extract_api, rule_fix_api, settings_api (64 importers, 9 plato); authoring: authoring_assistant, authoring_context, authoring_roles, eval_authoring_assistant (28, 13 plato); http plumbing: asgi_middleware, security_headers, prefix, sse, whoami, web, governed_http, inbound, uploads, run_routes, trace_routes (40, 22 plato) | `server/__init__` re-exports nothing, so only direct importers move | Real, medium; easy. |
| 4 | `agents` (22 flat + `interactive` 34) | `agents/providers/`: anthropic_common, anthropic_gateway, anthropic_native, anthropic_provider, fireworks, gemini_native, gemini_provider, openai_provider, kernel_model, models (10; 55 importers, 41 tests); inside `interactive`: session (session, session_db, recorder, turn_trace, tracing, stream_hooks, response, responses_compaction; 62), skill (7; 18), guard (gate, guardrail_kinds, safety, scope plus `approvals/`; 11) | 67 quoted dotted paths in agents tests, the most of any package | Providers: medium. It also gives the agent loop's providers a different parent than `llm/providers/` (anthropic, gemini, openai, local), which is a different role (loop vs transport) and now confusable by name. `interactive` splits: low-medium. |
| 5 | root modules | see A2 | 50 importer rewrites plus 5 `.importlinter` lines | Real, modest. |
| 6 | the 757 flat tests | see A5 | scripted | Real for navigability, high effort. |
| 7 | `tools/documents` (32; `pages/`, `processors/` exist) | local, local_cache, staging, conversion, rasterize, workbook (38); classifiers, classify, templates, split (18); docintel_azure, docintel_models, fallback_sources (10); extract, extraction, evidence, chunking (19) | jaci imports `local_cache` (8 files) | Marginal. Leave. |
| 8 | `llm` (22 flat; embeddings, gateway, providers exist) | cost*, model*, anthropic_wire and others | `llm.cost` and `llm.model_identity` are used by sibling repos | Not worth churn: no payoff. |
| 9 | `fabric/canonical` (27 + `store/`) | executors (6; 50), evidence (5; 57) | jaci imports `fabric.canonical*` about 120 times | Not worth churn. `tests/test_canonical_objects/` is the only misnamed item. |
| 10 | `clients` (17) | `kernel_*` (8 files), `knowledge_hub*` (3) | most consumers import via the package | Possible `clients/kernel/`; not required. |
| 11 | `pipelines/policy` (24) | jtbd* (7; 57 importers, 44 tests), job_* (4) | only `pipelines.policy.extract` is in PIPELINE_REGISTRY (`catalog.py:80`), so the rest can move; the registry strings must not | Medium-low. |
| 12 | `plato/api` (28 modules, 117 importers of the package, 68 of `plato.api.info`) | packs/authoring (about 10), ops (7), eval (3) | | Low-medium; optional. |
| 13 | `fabric` (7 flat, 10 subpackages) | | | Covered; already structured. |
| 14 | `pack` `__init__` | eager re-exports | | Deliberate (see Summary). |

### A2. The 15 root modules

| Module | Importers | Verdict |
|---|---|---|
| `__init__`, `_registry` (19), `_version` (5), `identity` (91), `models` (38), `scope_claims` (17), `failures` (164) | | core |
| `handlers` | 23, exported from `__init__:18` | core (extension contract) |
| `contracts` | 0 in the repo; probed by `tests/test_import_boundary.py:62`; ARCHITECTURE.md:44 | core (Tier-1 public surface) |
| `client_layer` (762 lines) | 32 (tests 18, mcp 3, plato 3, server 2, runtime 2) plus 10 external | stray: service wiring above llm, agents and fabric; function-level imports L545-651. Candidate `runtime/` (top tier, 2 modules). Cost: `__init__:189` lazy string, `.importlinter:72`, `ui/__init__:18`, 32 importers. Modest value. It must not go into `clients/` (lowest tier, `.importlinter` L141): inferred, not tested. |
| `platform_catalog` | 4 | stray; home `server/` |
| `events_domain` | 6 | borderline; its docstring reason ("avoid colliding with `events`") is stale, no `jazzx_sdk/events` exists. Needs `.importlinter` L172-175 edited. |
| `backend_names` | 5 (fabric 3, observability 2) | stray; imports nothing; home `config/` |
| `tenant_directory` | 6 | stray; home `authority/` plausible; has its own contract (L59-118) |
| `introspection` | 4 | stray; home `config/` or `observability/`; keep the `__init__:180` re-export |

The five strays together: about 50 importer rewrites plus 5 `.importlinter` lines, all scriptable; the root drops from 15 to about 10 and "root holds only core" becomes literally true. Payoff is the rule, not behavior: I would do it only with the `pack` split, in the same churn window. Also stray: `ui/` (1 module, a re-export of `client_layer`), `runtime/` (2), `closure/` (2), not weighed.

ARCHITECTURE.md:172-176 says root modules "import nothing from jazzx_sdk.*"; false today (`client_layer` 14 such imports, `contracts` 11, `platform_catalog` 4). One sentence to fix.

### A3. Naming (verified from file lists)

- Persistence suffix: 34 `<x>_db.py` beside `<x>.py` in flat packages; `fabric/db/` is a directory; `evaluation/feedback/db.py` and `runs/store_db.py` are two more spellings. Deliberate habit; renaming has no payoff.
- Singular vs plural: `evaluation/experiment/` vs `experiments.py`; `fabric/{collections,entities,docs}` vs `{blob,graph,rag}`. Fixed by A1 #2.
- Four spellings of document: `tools/documents`, `pipelines/document`, `agents/document`, `fabric/docs`. Not worth churn.
- `catalog.py` in 7 packages; `experts` has both `catalog.py` and `registry.py`. Different roles; leave.
- Duplicates: `mlflow` backends in `evaluation/backends` and `observability/backends` (deliberate, each behind its abstraction); `demos.py` in `plato/` and `plato/api/`; `schema_version.py` in `fabric/db` and `plato/boot`.
- Tests: `tests/test_evaluation`, `tests/test_tools`, `tests/test_canonical_objects` carry a `test_` prefix, the others do not; `tests/evaluation` does not exist.

### A4. Package `__init__` files that import

73 of 97: eager re-exports in about 60 packages (`agents/__init__:33-50`, `tools/__init__` 33 statements, `fabric/canonical/__init__` 18), lazy PEP 562 tables (`jazzx_sdk/__init__:189` with 101 dotted strings, `evaluation` 9, `llm` 5, `observability` 4), eager imports on the root (`jazzx_sdk/__init__:7,18,19,176,180`), `llm/__init__:50` imports `safety.sanitize`. Deliberate public surface. Rule 7's "import nothing" holds for pipelines only, where it is written; I would state that scope in CLAUDE.md rather than apply it everywhere.

### A5. The flat tests

- Mapping derived from each file's imports (about 72%, 547 of 757, map cleanly: one package holds at least 60% of imports; the rest take the plurality package; a heuristic, not a verified assignment): plato 93, fabric 91, agents 83, pack 69, evaluation 64, pipelines 64, tools 38, clients 33, llm 29, runs 17, modes 14, finance 13, server 12, authority 8, observability 7, conductor 7, experts 7, manifest 6, safety 6, about 22 more areas with 1-5 each. Root-module or mixed: 27. No sdk import at all (repo and packaging tests): 14.
- Hazards, each a scripted rewrite:
  1. Cross-test imports by dotted path (`tests.test_plato_packs_api` 62 files, `test_plato_pages_run` 25, `test_conductor_kinds` 29, and about 60 more).
  2. Eight root helpers: `db_backend` (116 importers), `page_scripts` (31), `scripted_agent_model`, `dscr_names`, `loop_snapshot`, `metered`, `finance_fixtures`, `process_launcher_contract`. The last two import bare (10 files), resolving through pytest's prepend rootdir path; subfolders already do this (`tests/processes/test_temporal_launcher.py:22`). Not run.
  3. `__file__` path math in 94 root files (80 treat `parents[1]` as the repo root, 33 use `.parent / "data"`): every move one level deeper needs `parents[2]`; scriptable only with care.
  4. `tests/conftest.py` imports plato (it carries `TODO(conftest-plato-env-suite-wide)`); `tests/agents/conftest.py` has an autouse `placeholder_openai_key`, which would silently apply to the 83 files mapped there. Decide before the move.
  5. CI sharding: `scripts/shard_weights.json` has about 841 path keys (re-key; unlisted files only lose balance); `scripts/shard_tests.py:42` uses `rglob`, so discovery works.
- Mechanical: yes (`git mv` plus a rewrite script; `git log --follow` survives, the diff is noisy and open branches conflict). Batches: plato (93), then fabric and agents. Needs one deliberate full-suite run, which the standing no-pytest-before-commit preference makes a request to the user.
- Value: high for navigability, no semantic change; effort high. Rule 7 says new tests go in subfolders and the old root stays; I would not move the 757 unless a session finds the root a real cost. Do the batch for `plato` only if A1 #1 happens.

### A6. plato

`plato/api` has 28 modules, just over the limit (clusters in A1 #12); the root (12), `wiring` (5), `boot` (4) are fine; `migrations` (45) is an alembic layout. `plato/data` (106 files) carries customer-named packs: deliberate, pack content. No customer-named `.py` file exists in `jazzx_sdk`.

## B. Symmetry

Counts: asymmetries / deliberate / drift = clients 9/5/4, fabric facets 7/3/4, ClientLayer 4/1/3, kernel stub 3/3/0 (one nit), process backends 8/6/2, LLM providers 9/5/4, pipeline registry 4/2/2, headers and tenant 6/3/3 (overlaps 1 and 3). Not examined: `jazzx_plato_client`, `js/plato-client`, `fabric.canonical` and `fabric.graph` stores, the live Temporal file.

### B1. Drift worth fixing (ordered by value for cost)

| # | Drift | Evidence | Fix |
|---|---|---|---|
| 1 | `ClientLayer._build_kernel_client` never passes `limits` although the docstring says "passed to all underlying clients" | `client_layer.py:163` says it, `:424` is the only use (checked: `limits` appears nowhere in the kernel builder) | 1 line plus 1 test, no API change |
| 2 | Conductor `status` and `cancel` catch only `PermissionError`; the other five calls answer any failure in the result | `processes/conductor.py:85,130` vs `:75,123,154,171,186` (checked). These are 2.7.7 code I left narrower on purpose; the docs sentence "every conductor read answers a failure in its result" covers the readers only, so the contract gap is the launcher docstring ("expected outcomes never raise") | about 6 lines plus a test; my slice if asked |
| 3 | Azure blob `get`/`delete` catch every `Exception` into `None`/`False`, so a denial reads as absent; the KH stores re-raise `KH_PASS_THROUGH` | `fabric/blob/store.py:80-88,95-100` | catch the not-found type only: about 10 lines plus a test |
| 4 | Three spellings of ensure-a-collection: `CollectionsStore.ensure` (race-safe, `WriteOutcome`), `RAGStore.collection_id(create=True)` (`rag/store.py:111`), `DocStore.ensure_collection` (`docs/store.py:491`); a bare `RuntimeError` at `collections/store.py:75` | | the two delegate to `ensure(...).ref`; `KnowledgeFabricError` for the bare one; about 30 lines, 2 files, public return unchanged |
| 5 | `estimate_cost` overrides in anthropic, anthropic_gateway, openai read usage keys the provider's own `usage` dict never emits (`cache_read_input_tokens` vs `cached_tokens`; OpenAI nested vs flat); nothing in the SDK calls `provider.estimate_cost` (the one hit, `evaluation/judge_cache.py:162`, is a different function) | `anthropic.py:274-276`, `anthropic_gateway.py:203-204`, `openai.py:463-470` | delete the overrides (dead code), about 15 lines; plus `local.py:78,84` literals `180.0`, `5.0` as named constants |
| 6 | Stale `ClientLayer` docstring (`:137-141` says Kernel and Process still need updating); duplicate `x-workspace-id` constant (`knowledge_hub_client.py:145` `WORKSPACE_HEADER`, `kernel_workspace_view.py:15` `WORKSPACE_ID_HEADER`); five registry entries without a builder have `steps` lists no test checks (`tests/test_pipeline_catalog.py:38-51`) | | a docstring, a shared constant, a parametrized test or a comment saying the lists are hand-kept |

### B2. Family notes

1. **Clients.** `token` (Kernel, positional) vs `bearer_token` (KH, keyword): cosmetic drift, a public break to rename; skip. KH swallows by default and raises on opt-in (documented); Kernel has both idioms (admin services raise `KernelAdminError`, legacy `get_agent`/`get_tool`/`list_tools` return `None`/`[]` at `kernel_client.py:262-277`): drift, leave and say so in the docstrings. Per-call headers: Kernel has `request_headers=` per method; KH uses a contextvar view (`_CALL_HEADERS`, `knowledge_hub_client.py:141-145`): deliberate (about 150 methods). KH has its own header hook (`:584-610`) beside the shared `_header_hooks.install_request_headers_hook`: about 25 lines to share, low value. KH timeout is a literal default rather than a named constant: 1 line.
2. **Fabric.** `blob` has no `ensure` (content-addressed `offload(dedup=True)`, `blob/store.py:63,117`): deliberate. `entities` return `None` on failure to mirror KH: deliberate. Delete returns `bool` in four facets and `None` in `docs` and `rag`: drift, trivial, changing it breaks callers that rely on raising; leave. Azure blob `put` does not validate the key where the local backend does: low risk.
3. **ClientLayer.** `raise_on_unavailable` only for KH: deliberate (Kernel has no strict mode; rule 5 says wait for a second need). Header scoping differs by service (Kernel: allowlist, scope claims, trace; KH: scope claims): deliberate (comment at `:226-231`).
4. **Kernel stub.** All eight admin services have identical public methods and signatures, `request_headers` included, guarded by `tests/clients/test_kernel_stand_ins_match_the_client.py`. The stub lacks the top-level surface (`MockKernelClient` covers it) and refuses `query`: documented, deliberate. Nit: no `__aenter__`/`close`, 6 lines. Return and raise behavior is compared by signature only; unverified beyond that.
5. **Process backends.** Idempotency scope (Flowable `(ref,key)`, Temporal `quote(ref):key` at `temporal.py:432`, Conductor `(tenant,ref,key)` at `conductor.py:80`), tenant handling (headers; optional memo provider; required provider), waiting state (`reports_waiting` False for Temporal, documented in `process_launcher_contract.py:24-29`) and the three reader sources are deliberate; the reader result models and the contract suite are shared. Temporal `definition` answers `found` for any non-empty ref: deliberate, documented. T3 (a `waiting_on` query) is the open way to close the waiting asymmetry.
6. **LLM providers** (no fireworks provider exists in the repo). Gemini omits the cache-creation usage keys and hard-codes `reasoning_tokens` 0 without the comment Anthropic's zero has (`gemini.py:234`): drift, low. Anthropic and Gemini set no explicit timeout (OpenAI `request_timeout()`, gateway `CLAUDE_TIMEOUT_SECONDS`): small drift. Embeddings adapters: no Anthropic one (no API, deliberate); the Gemini adapter builds from `api_key` only, no Vertex settings or timeout, unlike `GeminiProvider` (`gemini.py:79`): small drift. There is no chat provider error family (base docstring: "Exception on provider errors"): do not churn.
7. **Pipeline registry** (`pipelines/catalog.py:90-322`, 14 entries). Every module and entrypoint imports; aliases collide with no id. Five entries have blank builder and turn type (`policy_to_catalog`, `policy_to_document_list`, `case_to_verdicts`, `case_file_to_conditions`, `feedback_to_improvements`): deliberate, but the field comment does not say blank is legal. Entrypoint names are uneven (`run_case` is shared by two entries): public API, do not rename.
8. **Headers and tenant.** Tenant is not a request header in the clients (`X-Tenant-Id` only in a comment at `identity.py:238`; `x-sub-tenant-id` is the Kernel shared-workspace claim; process tenancy is the owner table): nothing to fix. `fabric.py:186` builds `EvalServiceClient` with no provider (identity from the per-call security context): probably deliberate, unverified.

## C. Layering

`lint-imports` runs from the repo root: 6 contracts kept, 0 broken (1130 files, 3932 dependencies). `.importlinter` L26 `sdk-never-imports-plato`, L34 `light-packages-stand-alone` (the clients copy SDK helpers rather than import; deliberate), L46 `common-never-imports-either`, L57 `tenant-directory-stays-at-the-edge` (56 hand-listed sources), L119 `sdk-layers` (51 ignore entries), L214 `backends-are-not-imported-by-their-abstractions`. CI: `.github/workflows/import-boundaries.yml:47` runs it on PRs and on pushes to dev, main and plato; nothing runs it from pytest or `scripts/push.sh`. `tests/test_plato_boundary.py:34-58` duplicates the sdk-to-plato rule as a text grep. Covered.

| # | Finding | Evidence | Verdict, size |
|---|---|---|---|
| 1 | The layers contract places only part of the tree: 17 top-level modules are in no layer (`_registry`, aggregate, backend_names, client_layer, closure, config (82 importers), contracts, formal, introspection, platform_catalog, processes, prompts, rules, scope_claims, ui, vocabulary, tenant_directory), so edges into and out of them are unchecked. `processes` has real importers in `manifest/spec_binding.py:262`, `pipelines/steps.py:23`, `agents/interactive/spec.py:15`, and plato (`plato/app.py:515`, `api/processes.py:21`), so it is a mid-tier package with no position | `.importlinter:119` | Real; M (place them, one pass against the graph) |
| 2 | The ignore list is the same 12 package pairs and 1 module pair written four ways; about 49 of 51 patterns match nothing, and `unmatched_ignore_imports_alerting = none` hides it; `identity -> observability` has no real edge left; the header comment (L122-130, "32 violating pairs -> 16", "26 modules in one cycle") is archaeology | `.importlinter:147-212`, confirmed by a run with alerting set to warn; all other pairs are still needed (re-run with every ignore deleted) | Real; XS (one pattern per pair, delete the stale one, alerting to warn, drop the comment) |
| 3 | The backends contract is narrower than its name: `forbidden` with source `jazzx_sdk` is vacuous (import-linter skips descendant targets; measured KEPT). Explicit sources found exactly one hit, `server/eval_wiring.py:220,225` (lazy `evaluation.backends.mlflow.prompt_optimizers`, a wiring site: deliberate but unregistered), and `observability/logging_config.py:141` (lazy `mlflow.env`) is unguarded | | Real; S (add the sources plus one ignore) |
| 4 | Tier inversions: `fabric -> agents.interactive` memory and response types (`fabric/fabric.py:234,237`, `conversation_store.py:42`; four ignores); `clients -> queue` privates (`japes_queue_client.py:28` imports `_build_provider_pair` and `_parse_message_content`); `clients -> conductor` (`kernel_client.py:550`, lazy `fan_out`) | | Real; M (move the memory types lower), S (make the queue helpers public), the conductor one is lazy and small |
| 5 | `pipelines <-> pack` is a de facto cycle (about 25 modules; `pipelines/steps.py` has 8 sites into `pack.assessment`) | | Real but L and no payoff unless one of the two splits for another reason: leave |
| 6 | Plato imports three SDK privates: `plato/demos.py:117` (`_manifest_of`), `plato/api/formal.py:30` (`_write_guard`), `plato/api/database.py:14` (`_SECRET_MASK`); 19 cross-package private imports inside the SDK | | Real, low; XS each (make them public) |
| 7 | The SDK carries Plato-named settings: `PLATO_DRAFT_FILE_MAX_BYTES` (`pack/draft_db.py:41`), `PLATO_ROLES_HEADER`, `PLATO_REVIEWER_ROLE`, `PLATO_AUTHOR_ROLE`, `PLATO_REVIEW_ALLOW_SELF_APPROVAL` (`server/authoring_roles.py:20-23`), `PLATO_DIRECTORY_URL` (`server/directory.py:23`), `PLATO_ACTIVE_PACK` (`pack/activation_db.py:5`), logger namespace `("jazzx_sdk","plato")` (`observability/logging_config.py:13`) | | The one honest leak, but a config rename is breaking: only on a stated need |
| 8 | `jazzx_sdk/server` (41 modules) is Plato-flavored host code in the SDK, and plato imports from it | | Deliberate while Plato is the only host; do not move |
| 9 | `runs/wakeup.py` holds `PgWake` (Postgres LISTEN/NOTIFY) beside `RunWake`; `models.py:30,142` uses "flowable" as an example value | | Cosmetic; split only if touched |
| 10 | String and lazy imports (`importlib` in 11 SDK files: lazy export tables, `pack/pack.py:43`, `pipelines/resolve.py:58`, `config/extras.py:28`, `plato/wiring/contract.py:137`) are invisible to import-linter | | Deliberate; probes in `tests/test_import_boundary.py` cover the eager path |
| 11 | The SDK imports `jazzx_plato_client` (`pack/roots.py:14`, `clients/plato_client.py:6`, `evaluation/feedback/sink.py:122`); the client never imports the SDK | | Covered |
| 12 | Customer names (Acra) in the SDK: six files, docstrings and comments only | | Deliberate (pack names carry the customer) |

Not verified: the Dockerfile, any pre-push hook beyond `scripts/push.sh`, plato-to-SDK private imports beyond the grep patterns, and the layer effects of moving root modules (read from `.importlinter` L56-141, not run).

## Top items by value

1. C2: prune the layers ignore list (XS) and turn alerting on; C3: widen the backends contract (S). Pure config, no risk.
2. B1 #1, B1 #2, B1 #3: `limits` to Kernel, conductor `status` and `cancel` answer failures in the result, Azure blob denial no longer reads as absent (each 1 to 10 lines plus a test).
3. A1 #1: `pack` into `rules`, `documents`, `catalog` first (M-L, scripted, no external users); the remaining clusters later.
4. C1: place the 17 unplaced modules in the layers contract (M); it also decides where `client_layer` and `processes` live.
5. A1 #3 and #2: `server` into routers, authoring and plumbing (M), `evaluation/experiment` fold-in (M).
6. B1 #4 and #5: one ensure-collection path (S); delete the dead `estimate_cost` overrides (S).
7. C4: `fabric -> agents.interactive` memory types lower (M); `japes_queue_client` private imports made public (S).
8. A2 and A1 #4: the five root strays (S, scripted), and `agents/providers/` (M); the flat-tests move (L) waits on a stated need.
