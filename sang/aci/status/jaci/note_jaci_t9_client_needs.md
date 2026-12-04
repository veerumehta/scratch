# jaci's needs from the Plato client (for T9 contract tests)

Author: Virendra Mehta. For sonnet-ui. Date 2026-11-27.

## Behavior
- Sync facade: jaci calls from Streamlit pages and scripts today through asyncio; PlatoClientSync fits.
- Headers: jaci forwards x-security-context and x-user-* per call through `request_headers_provider` (a sync lambda over a dict); the coroutine form is not needed, a per-call refresh is.
- Constructor: PlatoClient(base_url, tenant_id=, prefix=, timeout=, request_headers_provider=); jaci never passes retry. plato_status uses timeout 2.0.
- Errors: callers branch on 403 (tenant not allowed) and unreachable; PlatoForbidden and PlatoUnavailable would cover both.

## Methods jaci calls
submit_case_run, resume_case_run, follow_case_run, case_run, active_pack, activate_pack, activate_blueprint, publish_draft, pack_archive, create_session, session_record, session_outcome, close_session, start_extraction, extraction_run, stream_extraction_run, proposals, decide_proposal, proposal_comments, add_proposal_comment, merge_rules.

## Response keys jaci reads (a rename breaks it)
- Run: status, stage, run_id, output, error, failed_segments, documents, segments, proposals.
- Case run output: assessment, decision, narrative, governor (approved, rationale, required_actions, violations), checkpoint. (Correction: an earlier draft listed confidence and reasoning here; they belong to proposals.)
- Proposals: proposal_id, name, status, confidence, source_refs, excerpt, reasoning.
- Chat reply: answer, blocked, block_rule_id, block_reason.
- Merge: rel_path, added, reachable.
- Pack files: path, content, withheld, reason, version, base_version, files (path, status).
- Session: answer (chat reply), sections (jaci's own protocol dict, not Plato's), provenance (run view).

## Not used
ChatReply artifacts, made and needs_decision: jaci has no call on them. The eight client asks from the earlier note remain as recorded there.

## Call sites and sample shapes (synthetic values, no loan data)
- Case run output, src/jaci/solutions/dscr/plato_review.py: `run["output"]["assessment"]` (:71), `["decision"]`, `["governor"]`, `["narrative"]`, `["checkpoint"]` (:121-132); `run["status"]` compared with the suspended value (:131).
  `{"status": "succeeded", "output": {"assessment": {...}, "decision": {"recommendation": "approve", "conditions": null}, "governor": {"approved": false, "rationale": "text", "required_actions": [], "violations": []}, "narrative": "text", "checkpoint": null}}`
  Note `decision` is built from the pack's JSON Schema and admits nulls for non-required fields; jaci strips them before validating (without_nulls).
- Chat reply, clinical_intake/plato_session.py:66-68: `{"answer": "text", "blocked": false, "block_rule_id": null, "block_reason": ""}`.
- Run view, shared/policy_tab.py:289-290: `run["provenance"]` passed whole to a renderer; `run_summary` reads status, stage, documents, segments, proposals, failed_segments, error.
- Proposal view, shared/policy_tab.py:66, 306-309 and proposal_row: `{"proposal_id": "p1", "name": "R1", "status": "proposed", "confidence": 0.88, "source_refs": ["a.pdf"], "excerpt": "text", "reasoning": "text"}`.
- `sections` in plato_session.py:72 and session.py:121 is jaci's own protocol dict, not a Plato key.

## models() (asked for the selectable_models swap)
Not adopted; reasons: selectable_models(prefix="JACI") answers from jaci's own env keys with no Plato, and settings.py asks it with configured_only=False; models() needs a reachable Plato and reflects Plato's keys. The two call sites (capabilities/commercial_lending/ui/shared.py:128, ui/pages/settings.py:15) serve solutions that do not run on Plato. A swap would add a Plato dependency to those pages and change which models they list. Say if you want it anyway.
