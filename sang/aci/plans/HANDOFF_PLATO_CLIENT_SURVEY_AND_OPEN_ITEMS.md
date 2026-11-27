# Handoff: Plato-client survey and open items (2026-11-26)

Author: Virendra Mehta

State of `dev` when this was written: japes locked at 2.7.8 (`bc460493` on `plato`, commit `44050f7`), six commits ahead of `origin/dev` before the push (`ecef67d`, `928b710`, `da0419b`, `09e7807`, `df0ec53`, `44050f7`). `revolution-pack` has one local commit, `b0542d8` (the `revolution` tenant). `pyproject.toml` still pins `japes@plato`; the target is a `@vX.Y.Z` tag pin once `v2.7.8` exists on the remote (it did not on 2026-11-26).

## Where jaci still imports `jazzx_sdk`

Counts are files that import it, from import statements only. Which paths actually run was not traced.

| Area | Files | Uses |
|---|---|---|
| `capabilities/commercial_lending` | 35 | `fabric`, `finance`, `expressions`, `conductor`, `statemachine` |
| `solutions/cre_underwriting` | 11 | document intake, assistant chat, in-process assessment, policy registry |
| `solutions/ci_spread` | 11 | `fabric`, `agents`, `experts`, `finance` |
| `kyc`, `kyc_anthropic`, `earnings_anthropic`, `portfolio_monitoring`, `insurance_diligence`, `threat_intel` | 4 to 7 each | `modes`, `handlers`, `conductor`, `agents` |
| `solutions/aml` | 7 | schema types, `ConductorPipeline` |
| `modes`, `schemas`, `common`, `pack` | about 4 to 7 each | type and prompt imports |
| `scripts` | 7 | policy extraction and import tools, `Pack` |
| `ui` | 5 | `Pack`, `platform_catalog`, model list, client layer |
| `solutions/clinical_intake` | 3 | in-process session (`ScriptedLLM`, `local_fabric`) |
| `solutions/shared` | 3 | document cache, `fabric`, client layer |
| `solutions/dscr` | 0 | already on the Plato client |

## What the Plato clients can serve

The Python client (`jazzx_plato_client`, bundled in japes) has no SDK dependency: packs, case runs, documents, assistants and chat, sessions, authoring, models, catalog. The JS client (`js/plato-client`) has the same methods in camelCase; it matters only for a web front end behind a gateway (a browser's tenant and user headers are claims, not proof).

Candidates, in the order proposed:

1. UI catalog and models (`ui/platform_view.py`, `ui/pages/settings.py`). Checked: not a swap. `platform_catalog` is a static description of modes, experts and canonical objects; the client's `catalog()` returns the kinds a pack may name. `selectable_models` feeds jaci's own in-process `JACI_LLM_MODEL`; the client's `models()` lists what a Plato run can use and would make Settings need a live Plato. No change made.
2. CRE in-process assessment (`case.py:136 case_assessment`, `ui/demo_page.py`, `ui/property_case_page.py`, `tools/registry.py`, `experts/policy.py`). Not a swap either: it applies jaci's own `covenant_policy` to values from the T12 spread, and the pages render that covenant table. The pack's `assess` takes a loan application and runs the pack's rules. Needs a decision: should the covenant table show the pack's `policy_assessment`?
3. CRE document intake (`document_intake.py`): `DocumentAgent` and `ingest` map to `upload_document`, `classify_document`, `read_document`. Not checked: what Plato serves for the CRE tenant.
4. CRE assistant chat (`ui/property_case_page.py:120-169`): `InteractiveAgent` and `AgentExecutionService` map to `create_session` and `chat`. Needs a CRE assistant on Plato.
5. Authoring scripts (`scripts/extract_policy.py`, `adopt_guide_links.py`): map to `start_extraction`, `proposals`, `merge_rules`, `publish_draft`.
6. Pack loading (`ui/registry.py`, `cre_underwriting/policies/registry.py`): `Pack` could become `describe_pack`, `pack_contents` or plain YAML, depending on what the pages read.

Probably not replaceable yet:

- Canonical types (`fabric.canonical`: `Policy`, `Rule`, `Decision`, `Trace`, `Outcome`): the client `contracts` has `Decision`, `Trace`, `Outcome`, `Evidence`, but no `Policy` or `Rule` was found. Shapes not compared.
- Offline importer (`scripts/import_jtbd_catalog.py`, `import_jtbdset`): the client has `JtbdImportResult`; a server route may exist, not checked.
- Compute libraries (`finance`, `expressions`, `statemachine`): libraries, not services. `commercial_lending` and `ci_spread` depend on them heavily.
- Solutions with no pack or tenant on Plato: `ci_spread`, `kyc`, `kyc_anthropic`, `earnings_anthropic`, `portfolio_monitoring`, `insurance_diligence`, `threat_intel`. Nothing for the client to call yet.

Clinical intake keeps its in-process path as the keyless demo; the project rule says no in-process paths, so flag it before removing.

## Open items

Needs the user's yes or decision:
- Publish `acra_dscr_policy` 0.3.1 to the local Plato (committed in `09e7807`, not published; Plato versions are immutable).
- Nullable yes/no defaults (group a only), `acquisition_date`, `monthly_liabilities_usd`, and sonnet-docs' `field_sources.yaml` raw fields.
- A typed dollar figure before the four live persona tests run (`tests/integration/test_plato_pilots.py::test_each_persona_reaches_its_gold_decision_on_plato`). They timed out with `httpx.ReadTimeout` on 2.7.5 against a 2.7.6 Plato; cause unproven, 30 s client default is the first suspect.
- Move the japes pin to the `v2.7.8` tag when it exists, then relock (lock-only, no version bump).
- When `revolution-pack` lands on `main`; no Plato publish of Revolution has been recorded.
- CRE pack `cre-underwriting-core` 0.1.2: `unreachable_input` error for `economic_occupancy`; MAA and CFI overlay ids do not match their program names; `rule_repeated_across_programs`. Fixing needs a `pack_version` bump (ask first). The approve and resume path has not run live (the one live run was blocked at the governor).

Pre-push state: the 2026-11-26 check failed only on three live OpenAI tests (`429`, project spend limit): `test_live_extract_acord28_reconciles_with_stale_limit_gap`, `test_live_extract_loe_pulls_run_rate_premium`, `test_apply_insurance_loe_clears_case_flag`. The other 1177 tests passed and the review verdict was PASS.

Open low review notes (not authorized to fix): AML `without_nulls` at `aml/plato_review.py:61`; dropped CRE test coverage (MAA rent roll, market study, sponsor financials, `LoanApplication` validation); the registry test does not load the pack; `narrator_gate` plain subscripts; the Phase 0 `fabric.docs.put` debug log at `pipeline.py:71`; the Jobs-tab "not reachable" wording for withheld answers.

Older open items: Pulte 0.2.2 unpublished and a Pulte re-import needs a bump and a yes; tenants for `ci-spread-core`, `cl_of_core`, `cl_sp_core`; the YETI `.japes` staged-name path and a `ci-spread-core` bump decision; the CI workflow tracking `@dev` with an `[litellm]` mismatch.

## Not in the cloud checkout

`CLAUDE.md`, `docs/plans` and `docs/status` are symlinks to `~/src/.scratch/sang/aci/`; `.env`, the editable japes install and local Plato are local. Never read or commit the real Acra borrower data, loan data or the Pulte VM.
