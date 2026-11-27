# Plan: 2.7.9 scope (opus-xrepo, 2026-11-26)

Starts from `origin/plato` after the 2.7.8 squash lands. Nothing here is started. Branch `v279` (no periods, per the branch-name rule) is cut off plato only when
2.7.8 is on main and recorded; the version bump is the branch's first commit, made by sonnet-runtime after the user says so in that session.

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-26 drafted. The user accepted the first three items (compaction); the candidate list below is not accepted until the user says so.
- 2026-11-26 the user confirmed the scope is the three compaction items only; no candidate is accepted. A larger 2.7.9 plan is to be built out next.
- 2026-11-26 superseded for scope: the user accepted all tiers; the live plan is `plan_2_7_9_release.md`.

## Accepted

From `status/compaction/note_compaction_and_context_management_2_7_9.md` (sonnet-ui, f0ef31a); all small and additive, verify against the code before building:

1. **Mask policy that leaves the newest exchange intact** (S). `MaskingConversationStore.load` masks the outputs the model just produced, so openai-agents 0.24 auto
   compaction (which digest-matches stored items to the latest model exchange) never matches and skips with a warning: the likely cause of Juno's BSD-6402. Needs a
   test through the real compaction session on 0.24 and on the 0.22 floor (0.22 was not readable when the note was written: confirm the claim there first).
2. **Explicit `compact(session_id)`** on `CompactingConversationStore` and the agent (S), for a japes-bound session; a host-injected session stays the host's object.
3. **Cache-stable run-time trim** in `agents/run_kit.py` (S): remembered drops plus slack so a prefix stays unchanged between calls. Measure the prefix-unchanged
   share offline on recorded transcripts before and after (no spend).

Placement: edit `agents/interactive/memory.py` in place unless the structure moves have landed (then `agents/interactive/context/`); the trim stays in `run_kit.py`.
Reply to Juno about BSD-6402 only on the user's word, after item 1 is built.

## Candidates, not yet accepted (the user decides)

- Kernel agent-id cache never invalidated (`kernel_client.py:278-291`, XS, a bug in our client); DocIntel resume instead of resubmit on a 429 (S).
- Compaction after a measurement: reducer plus recall handle (M), Anthropic context editing policy (M, beta, opt-in); leave the headroom dependency.
- Sibling lens review picks (`status/sibling_parity/note_sibling_lens_review_2_7_8.md`, `..._packs_2_7_8.md`): cache-stable input trim, stop a running experiment, comparison
  interpretation, optimizer seed reuse and deadline, MLflow transient-error classification, export-readiness lint bundle, size-normalized readiness, metric cycle check,
  stage D (TTL/OWL bridge, needs the multiple-domains decision), entity-recall scorers, auto-reject floor, attempt ledger.
- Multiple domains and ranges per property (design approved, closes the closure collapse), the learned-knowledge plan's cell-to-asset model, Juno item 3b (loop-aware `.kernel`).
- Temporal search attribute for waits; supersede stale-base guard; `DbAgentDefinitionStore.put` concurrent revisions.
- Test-order fixture for the nine tests that patch envvars.deployed_posture with a lambda (extract_estimate, boot_contract x3, agent_config, policy_authoring, vocabulary_review x2, alias_proposals): one fixture instead of a patched module attribute (found in the 2.7.8 test-order leak, see the CHANGELOG).
- `gemini-embedding-2` (multimodal, 8,192 tokens, one aggregated embedding for several inputs, an embedding space incompatible with `gemini-embedding-001`, no task type): a card, an adapter mode and a guide note; read the page before building.
