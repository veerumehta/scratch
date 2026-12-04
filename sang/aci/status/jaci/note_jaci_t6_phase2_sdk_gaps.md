# jaci T6: what phase 1 moved and the SDK gaps for phase 2

Author: Virendra Mehta. For sonnet-runtime. Date 2026-11-27. Local commits only, nothing pushed.

## Phase 1 result
- Locked on plato abc53fc4 (2.7.9), jaci commit a110ca9; pin moves to the v2.7.9 tag once it exists.
- 1b42d5b: CRE registry reads core_policy_ids and overlay_map through jazzx_plato_client.packs (asks 4, 5 adopted 2026-11-27). Output identical to the SDK Pack on cre_underwriting_core; 116 CRE tests pass.
- extract_policy.py moved by the cloud jaci session (0d43d9b), not by this session.
- jazzx_sdk import lines: 526 before, 517 after.
- The other candidate files (ui/pages, shared/policy_tab, clinical) have no client equivalent for what they import; nothing else is a swap yet.

## What remains and why (by need, client has none of these)
- Typed Policy and Rule with a registry (about 21 uses): cre_underwriting/ui_helpers.py, policies/registry.py (PolicyRegistry, load_policies), tests/solutions/dscr/programs.py, aml, kyc_anthropic, clinical session. Phase 2.
- Offline rules engine: assessment.assess(Pack...), DefaultPolicyExpert.from_pack, assessment_spec. Phase 3.
- lint_pack, conductor_problems (about 4 uses), expanded conductor steps, policies by a `policies.registry` code pointer, Pack.resume, the ui/registry.py Pack handle. Phase 4.
- Pipelines with no client call: adopt_unit_links, import_jtbdset, read_markdown_guide, coverage (scripts/adopt_guide_links.py, scripts/import_jtbd_catalog.py).
- Document tools with no client call: unpack_zip, ensure_local_cache and record_push, DocumentAgent (shared/document_upload.py, packet_picker.py, cre document_intake.py).
- Handlers, build_assessment, local_fabric (cre case.py, jazz_assistant.py).
- UI: get_client_layer, reset_client_layer, selectable_models, platform_catalog.
- Library path (finance, expressions, fabric types): stays on jazzx_sdk by owner decision.
