# jaci's input for sizing T6 phase 2 (typed Policy and Rule)

Author: Virendra Mehta. For sonnet-runtime and opus-xrepo. Date 2026-11-27. Counted by script over jaci's import statements (src, tests, scripts, ui), jaci `dev` + 2 local commits.

## Headline
The count barely moves. 517 `jazzx_sdk` import lines now; the Policy/Rule family (Policy, Rule, PolicyRegistry, load_policies) is 17 of them (19 with Expression, ComparisonOperator, RuleAction in two tests). After phases 1 and 2, if everything asked were built: about 498 remain (517 minus 19). The "21 uses" in my earlier note was an estimate; the exact figure is 17 import lines, 19 with the expression types, across 23 files (some files hold other canonical names too). Only 8 files would stop importing jazzx_sdk entirely. The remaining ~498 are finance (68), expressions (11), fabric types other than Policy and Rule (Decision, Evidence, Outcome, PolicyProfile, about 150), agents, modes, tools, pipelines, handlers, llm, Pack in tests.
Typed models alone are not enough: those 8 files also need `PolicyRegistry` and `load_policies` (resolution and lookup by id) from the client, not just the two classes.

## (1) Typed Policy and Rule uses
Attributes actually read, by file (file:line):
- cre_underwriting/ui_helpers.py:280-316: `policy.rules`, `policy.policy_id`, `rule.rule_id`, `rule.description`, `rule.condition` (reads `.operator.name` and `.value` to format "≥ 1.25x"). Needs registry `.policies`. Stops importing jazzx_sdk: yes (one import line).
- pack/policy_registry.py:118-165: `policy.status.value`, `rule.parameters` (legacy_alias, sunset_date, superseded_by). Deprecated shim. Stops: yes.
- aml/policies/registry.py:56-60: `rule.parameters` (same keys), `get_rule`. Uses Policy, PolicyRegistry, Rule, load_policies. Stops: yes.
- kyc_anthropic/policies/registry.py: same four names, same pattern as aml. Stops: yes.
- cre_underwriting/policies/registry.py: PolicyRegistry, load_policies, `get_policy(id)`. Stops: yes (it already takes core ids and overlay map from the client).
- ci_spread/policies/loaders.py:52-80: `Policy.model_validate(dict)` after dropping `_provenance`; `load_policies(path)` for core, conventions and deal special instructions. Stops: yes.
- ci_spread/policies/registry.py:17: PolicyRegistry. Stops: yes.
- scripts/extract_policy.py:207: `Policy.model_validate(dict)` to check the authored YAML. Stops: yes, but the cloud session owns the file.
- scripts/adopt_guide_links.py:19, 63: `Policy.model_validate`, `policy.model_dump(mode="json", exclude_none=True)`. Stops: no (adopt_unit_links, coverage, read_markdown_guide).
- tests/solutions/dscr/programs.py:10: Policy, PolicyProfile, `model_copy(update={"fact_catalog": None})`. Stops: no (Pack, assessment_spec).
- tests/unit/test_review_ranking.py, test_corrections.py: build `Policy`, `Rule`, `Expression`, `ComparisonOperator`, `RuleAction` by hand as fixtures. Stops: no.
- tests/solutions/dscr/test_dscr_pack_assessment.py:12 (`load_policies`), test_dscr_eligibility.py:172 and test_source_view.py:152 (PolicyRegistry), test_policy_canonical.py, tests/integration/test_canonical_objects_integration.py: registry and loader use. Stops: no for most (other canonical imports).
- capabilities/commercial_lending/policies.py, source_view.py, schemas/policy.py and schemas/__init__.py, clinical_intake/session.py and ui/demo_page.py: Policy-family imports beside Decision, Evidence, Outcome, ScriptedLLM. Stops: no.
Fields not read by any jaci code: action, priority, source_refs, determines, replaces. `condition` is read only to format a threshold string (operator name and value). jaci builds Rule and Expression by hand only in two tests.
A rule engine call jaci also makes on these objects (evaluate, resolve) is in the closed library path, so it stays.

## (2) conductor_problems and lint_pack
- lint_pack: no call site in jaci (zero hits in src, tests, scripts, ui).
- conductor_problems: three, all asserts that the result is `[]`: tests/unit/test_cre_pack.py:50-55, tests/unit/test_ci_pack_schemas.py:47-52, tests/solutions/dscr/test_dscr_document_ingest.py:29. Each passes a loaded `Pack`. A route that takes the pack folder or archive and returns a list of problem strings (or a dict with such a list) would do; the assert would read the list. The first test also calls `check_pack_archive` with `PUBLISH_BLOCKING` finding codes (`.pack_id`, `.findings[].code`): a result dict works if it carries those fields.
- The same files import Pack for other asserts (test_dscr_document_ingest uses kinds.case_plan, input_model, _start), so they would still import jazzx_sdk.

## (3) Counts
- Now: 517.
- After phase 1 as done: 517 (the registry commit is already in the 517).
- If phase 2 typed Policy/Rule/registry/loader were built and adopted everywhere possible: about 498; 8 files stop importing jazzx_sdk entirely.
- If lint_pack and conductor_problems also moved: about 495, no further file drops.
Phase 2 as scoped does not change the owner's picture: the library dependency stays. Its value is the 8 authoring-side files (registries and loaders) losing the SDK, plus a smaller surface for the schemas jaci loads.
