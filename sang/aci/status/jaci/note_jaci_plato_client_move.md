# jaci: the move onto the Python plato-client (analysis, read-only)

Author: Virendra Mehta. Written 2026-11-27 by the local jaci session (sonnet-jaci) at the request of japes-01. No jaci change was made for it, no provider call, no spend, no loan data. Facts come from jaci at `origin/dev` `80333e6` (locked on japes 2.7.8 at plato `bc460493`), japes 2.7.9 (`26227fb7`) and `japes-v280` (version 2.8.0). What I could not establish is marked "not established".

## 1. Inventory: what still depends on japes outside the plato-client

Totals (import statements of `jazzx_sdk`, excluding `scripts/local/.reviews/`): 526 lines. By area: `src` 284 lines in 118 files, `tests` 222 lines in 81 files, `scripts` 14 lines in 7 files, `ui` 6 lines in 5 files. `config/` has 28 files that mention `jazzx_sdk`, but the ones I sampled are comments (for example a conductor `impl:` note), not imports. `app.py` has none. DSCR has none: `src/jaci/solutions/dscr` runs only on Plato and imports only `jazzx_plato_client`.

By submodule (lines, files, split):

| Purpose | Submodules | Lines / files | Where |
|---|---|---|---|
| Canonical types and fabric (policies, rules, decisions, traces, evidence, local fabric, knowledge fabric) | `fabric` (and `clients`, `client_layer`, `ui`) | 156 / 79 (+ 6 / 5 for `ui`) | src 75, tests 79 |
| Financial spreading (pure functions) | `finance` | 68 / 46 | src 28, tests 40 |
| In-process agent stack | `agents`, `modes`, `handlers`, `conductor`, `experts`, `tools` | about 170 / about 100 | mostly src; `capabilities/commercial_lending`, `ci_spread`, `cre_underwriting`, KYC, earnings, portfolio, insurance, threat intel |
| Pack object (load a pack from disk) | `pack`, `manifest` | 32 / 20 | tests 27 import lines (15 `Pack.from_manifest` call sites in 12 test files), scripts 2, ui 1, src 2 |
| Policy authoring and importers | `pipelines`, `server.policy_extract_api` | 22 / 15 | scripts 5 (`extract_policy.py`, `adopt_guide_links.py`, `import_jtbd_catalog.py`), src 10, tests 7 |
| Expression and state-machine libraries | `expressions`, `statemachine` | 13 / 8 | `capabilities/commercial_lending` |
| LLM selection and prompts | `llm`, `prompts`, `platform_catalog`, `evaluation` | 29 / 26 | settings page, `common/utils`, evaluators, tests |
| Launcher and misc | `server`, `queue`, `events_domain`, `authority`, `models`, `automation`, `connectors` | about 17 / 14 | `jaci.main` (`serve`), threat intel, insurance |

Not imports but still coupling:
- Lock and pin: `pyproject.toml:29` pins `japes[server,documents] @ ...git@plato`. `uv.lock` has japes 2.7.8 at `bc460493` (2.7.9 not yet taken). `jazzx_plato_client` and `jazzx_eval_contracts` ship inside the japes distribution since 2.7.5, so the client cannot be installed without the SDK today.
- `Dockerfile:70` checks `import jazzx_sdk, jazzx_plato_client, jaci` and `Dockerfile:3` runs `jaci.main -> jazzx_sdk.serve`; `.github/workflows/tests.yml` tracks japes.
- Path tricks: `Dockerfile:100` `PYTHONPATH=/app:/app/src:/app/config`; `tests/conftest.py:12-13` inserts `src` and `config`; six tests insert `scripts` or `tests/eval` on `sys.path`; two eval runners insert the repo root; `src/jaci/solutions/earnings_anthropic/run_*.py` insert `src`; `tests/integration/test_canonical_objects_integration.py:8` documents `PYTHONPATH=../japes` (stale; it names a file that does not exist). The `ui` package needs `PYTHONPATH=.` for page tests.
- The `.venv` runs japes editable from the checkout (`japes.pth`), so local tests can run a different japes than the lock.

## 2. Replacement by group (plato 2.7.9 and v280 client surface)

The Python client has 103 methods on `PlatoClient` plus the authoring mixin. The client surface is identical in 2.7.9 and v280 except: 2.7.8 to 2.7.9 added `cancel_experiment`; v280 adds an `archived` filter to `proposal_summary`, a changed `archive_run` signature, and 8 lines in `contracts.py` (59 lines of diff in `_authoring.py`).

| Group | Plato-client method that replaces it | Gap |
|---|---|---|
| CRE case run | `submit_case_run`, `follow_case_run`, `resume_case_run`, `case_run` (already used) | none |
| CRE document intake (`document_intake.py`) | `upload_document`, `classify_document`, `read_document`, `documents`, `document_content` | not established: which of them the `mesa-verde` tenant serves for CRE document types |
| CRE assistant chat (`property_case_page.py:120-169`) | `assistants`, `create_session`, `chat`, `session_*` | needs a CRE assistant (profile) on Plato; none exists |
| CRE in-process assessment and covenant table (`case.py:136`, `demo_page.py`, `property_case_page.py:90`) | `assess` (pack rules over a loan application) | not a swap: jaci applies its own `covenant_policy` to T12 spread values; the pack's `assess` takes the pack's inputs. Needs a decision on what the table shows |
| Platform page (`ui/platform_view.py`) | `catalog()` | not equivalent: it returns the kinds a pack may name; jaci shows modes, experts and canonical objects with descriptions. Missing: a route returning that descriptive catalog |
| Settings model list (`ui/pages/settings.py`) | `models()` | different meaning (models a Plato run can use, not jaci's own in-process model); would make Settings depend on a live Plato |
| Authoring scripts (`scripts/extract_policy.py`, `adopt_guide_links.py`, `import_jtbd_catalog.py`) | `start_extraction`, `start_policy_to_pack`, `proposals`, `decide_proposal`, `merge_rules`, `publish_draft`, `import_jtbdset`, `lint_jtbdset`, `run_pack_lint`, `adopt_into_draft`, `coverage` | they all need a live Plato and a reviewer identity; the offline importer path has no client-free equivalent |
| Pack publish (`scripts/publish_packs_to_plato.py`) | `packs.publish_pack` (already used) | none |
| Canonical types (`fabric.canonical`: `Policy`, `Rule`, `PolicyRegistry`, `load_policies`) | `contracts` types `Decision`, `Trace`, `Outcome`, `Evidence`, `PolicyAssessment` | gap: no typed `Policy` or `Rule` in `contracts`; no loader for a pack's policies. Shapes were not compared |
| Pack object in tests (`Pack.from_manifest`, 15 call sites in 12 test files) | `check_pack`, `describe_pack`, `pack_contents`, `pack_rules`, `pack_vocabulary` | each needs a published pack on a Plato; unit tests need an offline read of a pack folder |
| In-process agent stack for the other solutions (`ci_spread`, KYC, KYC Anthropic, earnings, portfolio, insurance, threat intel, `commercial_lending`) | `submit_case_run`, `chat`, `assess` | no pack, tenant or assistant for them on Plato; `ci-spread-core`, `cl_of_core` and `cl_sp_core` have no `PACK_TENANTS` entry |
| Clinical intake in-process session (`session.py`, `ui/demo_page.py`) | `create_session`, `chat` (already the Plato option) | the in-process path is the keyless demo; the rule says no in-process paths, so removing it is a decision |
| `finance`, `expressions`, `statemachine` | none | pure libraries, no route fits |
| `serve()` launcher (`jaci.main`) | none | not a Plato concern |

The eight asks (as the Japes cloud session wrote them, built into 2.7.9; jaci is locked on 2.7.8, so none can be in use yet). Checked against jaci:

| Ask | Used in jaci? | Where it would apply |
|---|---|---|
| 1 per-run template overrides (reads, units, template) on `start_extraction` and `start_policy_to_pack` | not yet | `scripts/extract_policy.py:280` builds `JtbdTemplate(reads, units)` in process; `shared/policy_tab.py:103` calls `start_extraction` without a template |
| 2 `run_extraction` (start, wait, proposals, `ExtractionFailed`) | not yet | the Policy tab starts a run and polls `extraction_run` and `proposals` itself (`policy_tab.py:100-112`) |
| 3 `discard_run_proposals` and `run_extraction(discard=True)` | not yet | no jaci caller; would suit a scripted extraction that should not leave rows in the review queue |
| 4 `describe_local_pack(pack_dir)` | not yet | see the comparison below |
| 5 `core_policy_ids(pack_dir)` and `overlay_map(pack_dir)` | not yet | jaci reads `Pack.core_policy_ids` and `Pack.overlay_map` at `cre_underwriting/policies/registry.py:32-34` and `tests/solutions/dscr/programs.py:26-44`; direct candidates |
| 6 "No module named common.core" (explained, no code) | not applicable | jaci does not hit it |
| 7 `RefusalClass` and `OutcomeType` as plain client values | not yet | jaci uses the SDK's `fabric.canonical.refusal.RefusalClass` and `outcome.OutcomeType` (7 src files, 5 test files) to build SDK `Refusal` and `Outcome` objects; the client enums alone do not replace those objects, and whether `contracts.Refusal` and `contracts.Outcome` take the same construction was not compared |
| 8 `parse_model_tier` as a client function | not yet | `solutions/kyc/conductor.py` and `solutions/ci_spread/conductor.py` pass the SDK's as `model_tier_parser=`; the two have the same signature `(str) -> (str, bool)`, but the client version is case-insensitive and the SDK's was not read for that, so equal behavior was not tested. `selectable_models` stays in `ui/pages/settings.py` and `capabilities/commercial_lending/ui/shared.py` (`models()` is its source on Plato) |

`describe_local_pack`, `core_policy_ids` and `overlay_map` against jaci's `Pack.from_manifest` uses. Covered: `pack_id`, version, domain, segment, `regulatory_context`, `certification_status`, `policies` (as raw dicts), `policy_sources`, `core_policy_ids`, `programs` (the overlay map), `profiles`, `ontology`, `catalog`, `conductor` (manifest form), `modes`, `evidence_types`, `document_types`, `playbooks` metadata, `skills`, `human_checkpoints`, and `playbook_content`. That serves the tests and code that only read those fields: the overlay-map and core-policy-id readers (about 6 sites), pack identity and segment, playbooks and ontology reads, and the conductor-shape checks. What it lacks for the other uses:
- Typed `Policy` and `Rule` objects with a registry (`policy_registry`, about 21 uses): the reader returns dicts. This is the largest gap.
- The rules engine: `assessment.assess(Pack...)` (DSCR platinum and standard tests, `pack_assessment.py`) and `DefaultPolicyExpert.from_pack` run the pack's rules in process; no reader can replace that, only a Plato `assess` call.
- `lint_pack` / `check` (4 uses) and `conductor_problems`: validation, not description.
- `schemas`, `metrics`, `default_program` and `depends_on` packs are left out by design (3 uses of `.schemas`).
- The conductor's `steps` path is unexpanded, which the CRE and CI conductor tests read.
- A `policies.registry` code pointer supplies policies the reader does not see (CRE and CI use one).
- `Pack.resume` (1 use) and the `ui/registry.py` `Pack` object that the page methods call.

## 3. What cannot go through a client, and the options

Cannot go through a client: `Pack.from_manifest` and `lint_pack` at 15 test sites (they read a pack folder with no server); local pack authoring on disk (`scripts/`, the `.japes` markdown cache, `JtbdTemplate`, `checked_units`); `finance` (68 lines in 46 files), `expressions` and `statemachine`; the canonical types used as plain Pydantic models in schemas; the launcher.

Options:
1. Keep a thin japes dependency (recommended now). Move the pin to a tag, keep only the pure libraries and the offline pack loader, and treat everything else as a Plato call. Lowest risk; the dependency stays but shrinks to named modules.
2. Publish a standalone client that does not ride inside the japes distribution, plus a small `pack`/`policy` types package. Removes the install coupling (`jazzx_plato_client` bundled in japes since 2.7.5, and pip refuses a second distribution owning the same directory). Needs japes to split the package; the types package needs `Policy` and `Rule` contracts first.
3. Move code into jaci: copy `finance` and the expression evaluator. That forks maintained code and breaks the rule that solution code should shrink; I would not do it for `finance`.

## 4. Test strategy once jaci talks to Plato

Today: jaci's unit tests already run the real `PlatoClient` over `httpx.MockTransport` (the client accepts `transport=`), for example `tests/unit/test_cre_plato_review.py` and the DSCR adapter tests, plus 10 `requires_plato` tests that skip without a reachable Plato (`tests/integration/test_plato_pilots.py`). Four of those are live-model persona tests that need a typed dollar figure.

Proposed: recorded responses as JSON fixtures per route for the unit tests (cheap, offline, shape-checked against `contracts` models); `scripts/plato-local.sh` for the integration set; keep live-model tests opt-in with a typed dollar limit.

Not established: whether japes ships a mock Plato server. I found `tests/plato/` running the ASGI app in process, and `docs/LOCAL_TESTING.md` covers handler tests and a Postgres case, but no standalone mock server or recorded-response kit.

What I need from japes: a recorded-response or contract-fixture kit for the routes jaci uses (case runs with a suspended run, documents, sessions, `whoami`, `models`); a statement of whether a mock Plato server exists; the offline pack reader (see 6).

## 5. Tenancy, auth and identity headers

What jaci sends today (`src/jaci/solutions/shared/plato.py`):
- `X-Tenant-Id`: the pack's tenant from `PACK_TENANTS` (acra-lending, mesa-verde, acme-hospital, barclays, pulte, and now `revolution` for `revolution_home_mortgage_policy`), else `JACI_PLATO_TENANT_ID`, else the `X-Tenant-Id` the gateway put on the page's request. All five existing tenants are on the Plato allow-list; `revolution` was set by the user on the `PLATO_TENANTS` value (not verified live).
- Identity: the page caller's `x-security-context` and any `x-user-*` headers, forwarded through `request_headers_provider` (`plato.py:181`, `:200`, `:231`; also `ci_spread/feedback.py:55`). Outside a page (scripts, tests) no identity is sent.
- Bearer token: only when `plato_token` is set in jaci settings; it is placed in an `Authorization` header via the same provider, not via a client argument.
- Retry: none. jaci never passes `retry=RetryPolicy(...)`, and the client default timeout is 30 s (stream read 300 s). The four persona timeouts on 2.7.5 are consistent with that default, but the cause is unproven.

What the client requires: `PlatoClient(base_url, *, tenant_id, prefix, timeout, request_headers_provider, transport, retry)`; `tenant_id` is required but may be `None`; the client holds no identity of its own and sends no token. Plato refuses a tenant not on `PLATO_TENANTS` with 403 (2.7.6 and later), and authoring and review calls need `x-user-id` (a UUID) and roles, which jaci's forwarded headers supply only behind the gateway.

Gaps: no jaci call passes `retry`; the "none given" tenant case relies on a gateway header jaci cannot see; the no-pack calls (status probe, Policy tab) take whatever the gateway sets.

## 6. Size, order, risks, go or no-go

Size: of 211 files that import the SDK, about 29 (CRE 11, scripts 7, `ui` 5, `shared` 3, clinical 3) sit on code that the client can plausibly serve; about 180 are libraries (`finance`, `expressions`, `fabric` types, `Pack` in tests) or solutions with no pack on Plato.

Order:
1. Take 2.7.9 (or 2.7.8) tag pin and relock (lock-only).
2. Pass `retry` for GETs and long reads on case runs and chat; re-run the persona tests.
3. Decide the CRE covenant table; then move CRE document intake and chat (needs a CRE assistant and the document types on `mesa-verde`).
4. Authoring scripts to the client authoring methods.
5. Give each remaining solution a pack, tenant and blueprint before touching its code.

Risks: removing the SDK entirely is blocked by the pure libraries and the offline `Pack` at 15 test sites; the covenant table changes what users see; the clinical in-process demo has no Plato substitute without a key; each pack change needs a `pack_version` bump and a republish.

Go or no-go: go for moving the pack-backed solutions and scripts onto the client (CRE first), no-go on "no `jazzx_sdk` at all" until japes offers an offline pack reader, typed `Policy` and `Rule` contracts, and a library path for `finance` and `expressions`. Option 1 (thin dependency) is the realistic end state for 2.8.0.

Open list and this move:
- Publish `acra_dscr_policy` 0.3.1: independent of the move; it needs the user's yes and an `acra-lending` tenant on the target Plato.
- Pin to 2.7.8 or 2.7.9 and relock: do it first. 2.7.9 adds `cancel_experiment` and changes the `ci-spread-core` seed vocabulary digest (nothing in jaci pins either digest). Tag pins need a `v2.7.x` tag on the remote (none for 2.7.8 on 2026-11-26).
- Nullable-field decisions (yes/no defaults, `acquisition_date`, `monthly_liabilities_usd`, `field_sources.yaml`): independent of the client move, but any resulting pack change needs a bump and a republish, and the types guard test (`df0ec53`) covers the template.
- `revolution-pack`: merged into `dev` (`80333e6`) with the `revolution` tenant. No code depends on the SDK there beyond the importer scripts; it still needs a blueprint, a `PLATO_TENANTS` entry confirmed on the target Plato, and a publish.

japes 2.8.0 items this implies: an offline pack reader and validator in the client or a small standalone package (replaces `Pack.from_manifest` at 15 test sites); typed `Policy` and `Rule` contracts; a documented library path for `finance` and `expressions`; a route returning the platform catalog (modes, experts, canonical objects); a recorded-response kit and the `.env` replica caveat for tests; the client distribution split from the SDK; a `retry` default or guidance for long reads.
