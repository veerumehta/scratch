# 2.8.3 scope candidates

Assembled 2026-12-04 from the 2.8.2 candidates note (what 2.8.2 did not take), the 2.8.2 review's deferred findings, the sibling review of 2026-12-03 and 2026-12-04, and the standing open items. Order within a group is a suggested rank, not a decision. Items marked OWNER need the owner's call before work starts.

## A. Suggested core (small, tied to what 2.8.2 shipped)

1. **Gateway identity for Plato.** A `japes-plato` virtual key, created by the gateway admins and added to `ai_gateway_api_keys` in `terraform-azure-jaxi`; Plato still shares the reasoner key. OWNER (needs the admins). Not code until the key exists.
2. **Audit the person's rulings.** `TODO(plato-review-routes-unaudited)`: the review router takes one audit store but Plato's is tenant-bound; add a per-request `audit_store_for` across the router's three ruling sites (approve, reject, merge) and `auto-process`; settles `TODO(audit-event-tenant-unset)`.
3. **Agreement check failure signal.** `TODO(agreement-checker-failure-signal)`: a failed checker reads as "never selected"; add an explicit marker (page record, review reason, engine meter).
4. **Learned rejections keyed by provider.** `TODO(learned-rejection-key-model-only)`: the memory is per process and keyed by model only; key by provider and base URL (and decide whether per tenant matters).
5. **PDF on every path.** `AnthropicNativeModel` and the native Gemini agent model do not handle a `PdfPart` at all; `TODO(anthropic-native-model-direct-client)` (agent-tier `AnthropicProvider` built directly bypasses the gateway). Decide: refuse loudly or support.
6. **Flowable.** `TODO(flowable-step-tree-requests-unbounded)` (sequential, unbounded request count in `steps_v3`); align process status with the app service's new reads (variables from history, a run that caught an error is FAILED, a 409 `process_unavailable` for an unbound process); `analyze_bpmn` reads start-form inputs (juno) for definition search.
7. **Knowledge Hub auth alignment.** The hub now treats a verified bearer as verified without an actor or context token, counts mismatches once per request, and scopes SME views only when roles are known. Check our KH client and Plato's header forwarding (2.8.0) for a service-to-service call that sends no `x-user-roles`.
8. **Claude PDF check.** Untested for want of a key in sessions (script `/tmp/run_claude_pdf_checks.sh`, a few cents of the 5 USD cap); decides `supports_pdf` on the Claude cards. OWNER (runs it with the key).
9. **Model-card format: fast tier.** The vendor page lists a fast tier (for `gpt-5.4-mini` 1.50 / 0.15 / 9.00) that `ModelPricing` has no field for; decide whether to carry it.
10. **Card clean-up.** Retired rows still in `model_data.json` (`o1-pro`, `o1`, `o1-mini`, `o3-mini`, `claude-3-haiku`); `gemini-omni-1.1-flash` and `-1.2-flash` rows (modality-dependent output rate, one `output` field cannot hold it). OWNER: remove or keep.

## B. Gateway coverage

- Gemini and Fireworks are allowlisted bypasses (`TODO(gemini-direct-google-client)`, `TODO(fireworks-own-base-url)`); `docs/AI_GATEWAY.md` says Gemini is not routed. OWNER: whether the gateway should route them (it is OpenAI-shaped). Until then they stay allowlisted.
- Confirm `.env.qa`'s `-rnd` host is QA's gateway tier (the file records it; the owner remembers it as QA's).

## C. Document processing (owner: `sonnet-docs`)

- Page merge (study done, not built in 2.8.2): needs the owner's go.
- `engine.fallback` re-reads failed pages with the engine as written; a pack naming the same DocIntel model twice still re-reads (closed in `accepted.md`).
- `vision_budget` on the page record is the agent's running account; a per-document figure if a consumer needs one.
- `InteractiveAgent` honors a learned `temperature` but does not retry a 400.

## D. Automated refinement (K9 proposal items D, E, F), needs a design pass first

- D refine step; E feed decided proposals back into guidance; F emergent concepts from cross-document recurrence. The old K9 code never worked and is not a base.
- OWNER decisions gating it: release of a held proposal by the dependency pack's owner (route b); one set of confidence bands (K9 0.9 / 0.7, server 0.8 / 0.5, C's `accept_at` / `reject_below`), held in the pack profile; whether `place` alone is enough.

## E. k9 and k9-ui clean-up (`sonnet-k9`, after the owner's say)

- k9-ui Policies Browse and Evaluations still call `/regulations/*` (404 since v0.7.9); Policies Upload posts `document_type="regulation"`; the KG page reads files on disk.
- k9-ui branch `dynamic` (never merged) and k9 `stash@{2}`: keep or discard. Retire `/proposals/auto-process` once automatic review is in use; remove the made-up `quality_score` 0.7; stale `K9_REFINEMENT_*` lines; half-functional `sync-status` and `/repair`; the auth sender in k9-ui (the client now has `from_env`); uncommitted k9 data and the unmerged `spike/prose-vocabulary`.

## F. Knowledge Hub (blocked on the hub or on checks)

- Triples through `filter_entities` need indexes on `triple.subject` and `triple.predicate` and a case-semantics decision; `canonical_trace.pack_id` and `canonical_policy.pack_id` need indexes (the hub caps indexed entity fields at 5 globally).
- Check our server-side filtering by index (2.8.1) against the hub's `LoanProject.external_loan_id` index fix (migration 0062), and our `filter_entities` ordering and mock against the hub's numeric order-by with nulls last.

## G. Ideas from siblings (no decision, take if cheap)

- Scoped SQL function allowlist (juno): for any SDK tool that runs a caller's SQL.
- Judge aggregation: keep a not-scored result out of `answer_quality` and the optimization metric (eval-service); check ours.
- Policy-to-JTBD validation report: macer `jtbd_lint` POL001 (quote must be in the passage, answers cached by content).
- Bulk KH writes in batches of 16, resumable (macer data push/pull).
- Evidence-check prompt rules for the Acra condition work (macer).
- Consumers moving onto the SDK (juno behind flags, eval-service `bsd-6453-sdk-kh`): watch for gaps. `kernel` workspace overlay (unmerged) may change what `KernelClient.generated_client` sees.

## H. Housekeeping and open items

- Plato `0.4.0` tag never created; cause of `core.bare=true` unknown; migrate the local `:8000` database from `0047` to `0048` after a `pg_dump`; visual pass on the T9, T10, T11 pages; CodeQL on PR 139.
- Python-rule isolation on ACA (seccomp profile or an external executor) before any loan-file rule execution.
- `jaci` repin: v2.8.1, then 2.8.2.
- Dependabot: the `mlflow` alert closes when 2.8.2 reaches `main`; check again after.
- The shared structured-output parser lowercases any one-word letters-only string (enum normalization), so a one-word free-text value such as a title comes back lowercased; unconfirmed as a problem for a real consumer.
- ruff errors in `common/tests` (`test_decorators`, `test_keto_org_roles`), outside the japes range.
- Review-closed notes carried in `accepted.md` (forwarder duplication, metered-class identity, 408 reading) need no action unless they bite.
