# Sibling parity pass for 2.7.9 (read-only)

Method: `scripts/local/sister_repo_activity.sh --days 8`, then `git -C <repo> show` per commit; the japes side read on the `plato` checkout (bc460493) by grep and file read. Nothing was edited, run against a provider or pushed. Closed items in `note_sibling_parity_2_7_8.md` and `note_sibling_lens_review_2_7_8.md` are skipped; `plan_2_7_9_release.md` was read so assigned items are marked, not repeated. Sibling code is v1-shaped; each shape below is japes' own, with no sibling named in SDK code.

## Verdicts

| # | Lead | Verdict | Size | 2.7.9 |
|---|---|---|---|---|
| 1 | jazzx-assistant 95310ae: workspace claim also sent to the Assistant clients | **Real gap** (a host cannot add a client to a declared claim) | XS | yes |
| 2 | Unassigned items from the lens review (locator pass, scorer sync, exact count, workspace id format) | **Real gaps, not in the plan** | M, S, XS, XS | decide: see section 2 |
| 3 | macer 5b909972, 9110a18c, 5ff57203 (REPL, document tool typing) | Not applicable (no REPL tool) | none | no |
| 4 | macer 1b8840fe: join merged conditions to findings on `condition_id`, not title | Not SDK material; no title join in japes | none | no |
| 5 | macer 481eb889, e8bfb2aa, a366f4f6 | Covered or already assigned | none | no |
| 6 | macer cb8d00f3, 16a96d6d: document locator | Covered by lens item 6 (still unassigned); one detail added | M | see 2 |
| 7 | macer f9db2e5d, 5e4702e1 | Not SDK material | none | no |
| 8 | juno 114b17c07, f8da4070, 15068906 | Not SDK material; f8da4070 is lens item "exact count" | XS | see 2 |
| 9 | eval-service 9e9d6f2, e885952, 649044a, bc81b54, 12e4731, b31b544 | Covered, assigned, or not SDK | none | no |
| 10 | assistant bc10e63, 5c310fb, f17e231 | Not SDK material (gateway and service code) | none | no |
| 11 | knowledge_hub 6b3b08f0, 68fcd561, 06aaa1b4, 5d9322f1, da4193f1 | Not SDK material; one XS already in lens item "workspace id format" | none | see 2 |
| 12 | jazzx-assistant 976eced, 8ff74e1, 5fb76a8 | Already assigned (`ChatStageError` duplicate warning) or prompt and grounding content | none | no |
| 13 | Landed since the first look (to 2026-11-27) | Only macer 5e4702e1 (a test file) | none | no |

## 1. A host cannot add a client to a declared scope claim: real gap, XS

**What the sibling did.** The workspace claim (`sub_tenant_id`, header `x-sub-tenant-id`) goes only to the `kernel` client. The host has its own outbound clients (an Assistant message reader and writer, a Kernel agent lookup) and needs the claim on those too. `register_scope_claims` refuses a second declaration of one name or header (`scope_claims.py:78-87`), so the host copies the SDK claim with `model_copy(update={"clients": (*clients, "assistant")})` and declares that copy instead, before anything else declares the SDK's. That works only if the host's declaration is first and is the only one; if Plato or a pipeline step registers `WORKSPACE_CLAIM` earlier, the host's copy raises a clash at startup. Order-dependent startup is the bug shape.

**japes today.** `ScopeClaim.clients` is a fixed tuple on a frozen model, defaulting to `("kernel",)`; `WORKSPACE_CLAIM` declares `clients=("kernel",)` (`clients/kernel_workspace_claim.py:17`). Nothing in japes registers `WORKSPACE_CLAIM` today besides the host's own call (grep of `jazzx_sdk` and `plato`: no `register_scope_claims(` call outside the module), so the order risk is latent, not live.

**Consumer-neutral shape.** `add_claim_clients(name, *clients)` in `jazzx_sdk/scope_claims.py`: widen the `clients` of an already declared claim (or one declared later: keep pending additions and apply them on register), idempotent, refusing an unknown client name only if the module has a known set (it does not, so no validation beyond non-empty). A client name is already the key `client_header_allowlist` and `with_scope_claims` take, so nothing else changes. Alternative: let `register_scope_claims` merge `clients` when everything else in the two declarations is equal. Prefer the explicit function: a silent merge makes "refuses two different declarations" harder to state.

**Placement (rule 7).** Same module (`jazzx_sdk/scope_claims.py`, a cross-cutting core file by rule 7); test next to the existing scope-claim tests. A guide line beside the claim docs.

**Risk.** A claim reaching a new client is an outbound disclosure of the workspace id; the widening is the host's explicit call, and the test must show a claim does not reach a client that was not added. 2.7.9: yes (XS; the host is waiting on a workaround).

## 2. Lens-review items not in the 2.7.9 plan

The user closed the 2.7.x line: 2.7.9 carries all known work and nothing slips to a 2.7.10. Reading `plan_2_7_9_release.md` and `plan_2_7_9_scope.md` against `note_sibling_lens_review_2_7_8.md`, these items are in neither:

| Item (lens review section) | Size | Fresh evidence | Recommendation |
|---|---|---|---|
| Exact component count through the Kernel client (8) | XS | juno f8da4070 now ships the pattern: a count tool that pages the list endpoint through the shared-runtime route because SQL is refused there. The page-iteration helper is the SDK part. | Take: `count(...)` summing `iter()` with a cap that raises, in `clients/kernel_admin.py`. |
| Workspace id format in `WorkspaceKnowledgeHubClient` (8) | XS | knowledge_hub 68fcd561: the service now refuses a non-UUID workspace id (400) instead of serving base. Our client accepts any non-empty string (`knowledge_hub_client.py:2585-2596`), so a bad id fails late, at the service. | Take: validate as a UUID before the call (the claim already has `kind="uuid"`); check the Kernel view for the same. |
| Scorer manifest sync (8) | S | eval-service 9e9d6f2 moved the sync to configurable sources (still on an unmerged branch). The shape in the lens review stands: `ScorerSource`, `sync_scorers`, a reader protocol. | Take if the experiment-control group has room; else the first 2.8.0 item. |
| Locate-then-validate evidence pass (6) | M, opt-in | macer cb8d00f3: every page of a document is listed so the map carries exact line ranges and the file date; a bad name, page or anchor goes back to the model once, then is dropped. This is the validation half the lens review describes, now with a "retry once then drop" rule and a date field to add to `EvidenceLocation`. | Biggest quality idea; opt-in with a fallback. Needs a plan first. Candidate for the first 2.8.0 plan unless the user wants it in 2.7.9 (then it is the last item, after the experiment group). |
| Run-level aggregators; archived dataset policy (8) | M; decision | none new | 2.8.0 plans. |

None of these has a repro that needs a design decision except the locator and aggregators. The three XS and S items fit in 2.7.9 beside the Tier 1 client work.

## 3. Covered, assigned or not SDK material

- **macer 5b909972 (REPL deadline stop) and 9110a18c (REPL list/read return values; raising cores):** japes ships no code-executing tool, so a deadline that a bare `except` swallows has no home. One carry-over: japes' `read_document` returns an `Error: ...` string for a start line past the end (`tools/agent/dir_tools.py:239`), as the sibling's agent tool did. That is fine for a model reading the text; it only misleads a program that loops on the result, and no japes consumer calls the tool from code. Recorded, no action. If a REPL tool is ever added, the line-event monitor design stays the one to adopt (lens review, "sibling-specific").
- **macer 5ff57203:** `DocumentSource | str` annotations on tools whose callers pass strings. japes' directory tools take plain strings (`source: str`), so there is no enum mismatch to align.
- **macer 1b8840fe:** a service converter that joined two views on `(mnemonic, title)` and now joins on `condition_id` with a title fallback. japes has no such join (`condition_id` appears in `pack/eval_invoker.py`, `agents/adjudication/segment.py` and `pipelines/steps.py` as a carried key, not a join). The general rule it shows, never join on a non-unique display field when a stable id is carried, is worth one sentence in the pack authoring guide only if the pipeline steps ever join by title; they do not today. No action.
- **macer 481eb889:** covered by pack version pinning per run (`plato/api/runs.py`, 2.7.8 parity note section 6). **e8bfb2aa** (cost breakdown by prompt size and in traces) is the 2.7.8 pick 2, already built. **a366f4f6** is Tier 0 item 3.
- **macer f9db2e5d, 5e4702e1:** income-worksheet policy handling and a functional test; domain code.
- **juno 114b17c07 (standalone Jazz Apps):** copilot skill, draft-only write rules and a prompt eval set; product behavior. The manifest-restricted write (only listed fields, only existing personas, one revision per turn) matches what japes' guidance lifecycle and pack store already enforce through change classes, so there is nothing to carry. **15068906** (do not take test cases for a process eval because they say "process"): service tool argument parsing.
- **eval-service 649044a:** unwraps a dataset input nested one level under `input` when it holds overrides or a conversation list. The extra level comes from that service's field-builder datasets; japes datasets are typed per pack and `eval_invoker` has no such wrapper. **bc81b54** is lens item MLflow transient errors (assigned). **e885952** removes a dead guard. **12e4731** and **b31b544** closed in the 2.7.8 parity note.
- **assistant bc10e63 (page controls that guard calls; processes run as the app's coworker):** a gateway authorization check against Keto, with 403 and registration 422. Service code. **5c310fb, f17e231:** closed in the 2.7.8 parity note (the optimistic revision check on `DbAgentDefinitionStore.put` is assigned in Tier 2).
- **knowledge_hub 6b3b08f0, 68fcd561:** workspace-scoped global config, a unique-per-base-config constraint, `PLATFORM_DETAILS` variables; service schema and tenancy code. The one client-visible change is the UUID refusal, in section 2. **06aaa1b4, 5d9322f1, da4193f1:** service fixes (collection touch on delete, clone cleanup when enqueue fails, tenant backfill). The clone cleanup is a rule worth knowing, "an enqueue that fails frees the name it reserved"; japes' job and run enqueue paths do not reserve a name before enqueue, so there is no analogue.
- **jazzx-assistant 976eced:** adds a log filter that drops japes' step-failed warning for a declared stage error. That is the Tier 1 "skip duplicate warning for a deliberately classified `ChatStageError`" item; this commit is the repro the plan asked for (a `ChatStageError` raised by a stage whose own logger already reported it, under `jazzx_sdk.conductor.engine`, with the warning "step 'answer' failed; on_step_error handles it"). Pass it to sonnet-runtime with that logger name. **8ff74e1, 5fb76a8:** prompt, persona and grounding content.
- **jaci, client-api:** nothing in scope (jaci never comes from a japes session; client-api has no commits).

## Top picks for 2.7.9

1. **Add clients to a declared scope claim** (section 1): XS, removes an order-dependent host workaround.
2. **Exact component count** and **workspace id format** (section 2): XS each, ride along with the client work.
3. **Scorer manifest sync** (section 2): S, if the experiment-control group has room.
4. **Locate-then-validate evidence pass** (section 2): M, opt-in; the user decides between a last 2.7.9 item and the first 2.8.0 plan.
5. Hand the `ChatStageError` repro (section 3) to the Tier 1 owner.
