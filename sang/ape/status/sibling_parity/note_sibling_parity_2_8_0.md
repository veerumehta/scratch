# Sibling parity refresh for 2.8.0 (read-only)

Method: `git log --all --since=14.days.ago` per sibling (local refs only, no fetch; macer `japes-2.7.4` read with `git log japes-2.7.4`), then `git show` per commit that looked generalizable. The japes side was read on the `v280` worktree (6e474d55), which already holds the 2.7.9 items, so "japes lacks it" was checked there by grep and file read. Items closed in `note_sibling_parity_2_7_8.md`, `note_sibling_parity_2_7_9.md` and `note_sibling_lens_review_2_7_8.md` are skipped. Nothing was edited, fetched or run against a provider; no loan data was opened. Sibling code is v1-shaped; the shapes below are japes' own and name no sibling.

## Verdicts

| # | Lead | Verdict | Size | Note |
|---|---|---|---|---|
| 1 | juno 0164cb0c: tool-call JSON arguments repaired before refusal | **Real gap**, plus a latent bug in one japes adapter | S (~60 lines + tests) | adapt |
| 2 | macer 1836a912: a section runs on its own model and effort | **Real gap** (one model per adjudication spec) | S (~70 lines + tests) | adapt |
| 3 | eval-service 6e0120b: trace lookup fails fast instead of retrying minutes | Partial; japes' read is by run id and not shown to hit it | XS to S | watch |
| 4 | assistant a8aecc4, 8394050: upstream error to served status rule | No served-status mapper in japes; no Plato route needs one yet | S | watch |
| 5 | eval-service 71f4407: a learning edit may widen a schema, never narrow it | No schema-compat predicate in japes; no caller applies model-proposed schema edits | XS | watch |
| 6 | macer 593a493b, dcc3e40e: parallel resumable push and pull | Dataset-mirror CLI code, not SDK surface | none | skip |
| 7 | Everything else (table below) | Covered, already on `v280`, or service/product code | none | none |

## 1. Tolerant JSON for tool-call arguments: real gap, S

**What the sibling did.** `load_json_arg` first takes the leading well-formed value (trailing junk after it is dropped), then, before refusing, repairs a code fence, a trailing comma, a missing comma between members (inserts it at the parse error position, at most 8 times) and Python literals (`ast.literal_eval`: single quotes, `True`, `None`), and returns a value only if it has the expected type. Reason: a refused argument costs the model a whole turn, and in the sibling it also discarded an already-approved human decision.

**japes today.**
- `function_tool_from_schema` parses with strict `json.loads` and returns an error result for anything else (`agents/function_tools.py:37-40`). Safe, but every near-miss is a wasted turn.
- The gateway adapter does worse: `tool_input = json.loads(call.function.arguments or "{}")` with `except ValueError: tool_input = {}` (`agents/adapters/anthropic_gateway.py:540-545`). A malformed argument string runs the tool with **empty input** and no signal to the model. That is a correctness hazard independent of the sibling's idea (a tool with optional fields would execute on defaults).
- `llm/structured.py:extract_json` strips fences and takes the outermost brace span, but fails on a trailing comma, a missing comma or Python literals. Same family, same gap.
- grep for `raw_decode`, `literal_eval`, trailing-comma handling in `jazzx_sdk` and `plato`: none besides the above. Not verified: whether the native Anthropic and Gemini adapters hand over already-parsed dicts (so they have no string to repair); I read only the two sites above.

**Consumer-neutral shape.** `repair_json(raw, expect=dict) -> Any | None` in `llm/structured.py`: bounded repairs only, returns `None` when no repair yields a value of the expected type, so genuinely malformed input is still refused. `extract_json` calls it after its brace-span step fails. A small `parse_tool_arguments(raw) -> tuple[dict | None, str | None]` (value, or the text to hand the model) used by `function_tools.py` and the gateway adapter; the gateway stops substituting `{}` and returns the error text as the tool result, as `function_tools` does. A repair logs one warning with the parser's message (tolerant first: proceed, record).

**Placement (rule 7).** Same module as `extract_json` (`jazzx_sdk/llm/structured.py`; `jazzx_sdk/llm/` holds 43 tracked files, past the 25-module line, so no new module and no new top-level file; if structured.py grows past reason, the first split is a `llm/structured/` subpackage, not now). Tests in `tests/llm/` next to the structured-output tests (the flat root only if that folder does not exist: check before adding). Credit: the repair set is the sibling's idea re-expressed; if the code is carried over rather than re-written, credit the author of juno `app/copilot/skills/tool_defs/json_args.py` (git log: Sudarshan Kumar) in the docstring and a `Co-authored-by` trailer.

**Risk.** A repair can change meaning (a missing comma inserted in the wrong place). Mitigations: only the parse-error position is touched, a type check on the result, the original text kept in the warning. A test must fail on the old gateway path: malformed arguments must not execute the tool.

## 2. Per-segment model and reasoning effort: real gap, S

**What the sibling did.** A JSON setting maps a section name to `{model_name, reasoning_effort}`; that section's job runs inside a derived run context so its cost, tracing and retries use its model; other sections keep the defaults; default empty means no behavior change.

**japes today.** `AdjudicationAgentSpec` carries one `model`, `reasoning_effort`, `verbosity`, `max_output_tokens` for every segment (`agents/adjudication/spec.py:118-130`); `agent.py:167` and `:228` build the `ReasoningAgent` from `self.spec.model` once, then fan out over segments (`agent.py:175`). Segments are named, and `bin_by_section` names units `<section>#<n>`. Per-mode model overrides exist in the pipeline (`pipelines/steps.py:289-292`), per-step models in `pack/case_runs.py:93-96`, and trial overrides in `server/agent_overrides.py`, but nothing narrows below the adjudication step. A pack that wants a stronger model on its hardest section pays for it on every section or splits the pipeline.

**Consumer-neutral shape.** `segment_models: dict[str, SegmentModel]` on `AdjudicationAgentSpec` (`SegmentModel`: `model`, optional `reasoning_effort`, `verbosity`, `max_output_tokens`), keyed by segment name; a key that matches no segment is a spec error at load (fail early, not silent). The per-segment closure in the fan-out builds its agent from the override and falls back to the spec. Cost needs no change if metering already prices per call by model (`agents/metering.py:model_for_call` is imported by `pipelines/steps.py`); not verified that replicated segments record the model per call rather than per run, so the first test is a two-segment run with two models whose cost lines differ. Config is pack data, so Plato's pack editor sees it with no code (rule: config over code).

**Placement.** `jazzx_sdk/agents/adjudication/spec.py` and `agent.py` (15 tracked files in the package, below the line; no new file). Test beside the adjudication tests (match the package path).

**Risk.** Experiment variants vary `model` at the spec level; decide whether an experiment's model override also replaces `segment_models` (suggest: an explicit override wins over every segment, stated in the docstring). Credit if carried: macer 1836a912 (git log author not read here; check before a trailer).

## 3. Bounded MLflow trace lookups: watch, XS to S

**What the sibling did.** The invocation-trace lookup filtered on a tag with no index; when MLflow's database cancelled the query, MLflow answered 503 and its client retried 120 s at a time for about 6.5 minutes. The lookup now sends the REST search once (`max_retries=0`, short timeout from a setting) over HTTP tracking URIs and keeps the client path for local stores.

**japes today.** `mlflow_run_to_canonical_trace` calls `client.search_traces(run_id=run_id)` (`observability/backends/mlflow/bridge.py:184`) with MLflow's default retries, and `env.py` pins only `MLFLOW_HTTP_REQUEST_TIMEOUT` (120 s) at flush time. The sibling's trigger was an unindexed tag filter; japes filters by run id, which MLflow indexes, so the same cancellation is unlikely. Not measured. The sibling's fix reaches into MLflow's private REST helpers (`mlflow.utils.rest_utils`), which breaks across versions, so adopting it as written would be fragile.

**Verdict: watch.** If a japes caller (a trace read on a request path) is seen blocking, the idiom is `concurrency.call_within` with a named setting plus `MLFLOW_HTTP_REQUEST_MAX_RETRIES` set for that read; say in the docstring that the inner retry thread is not cancelled.

## 4. Upstream error to served status: watch, S

**What the sibling did.** A shared helper maps a downstream answer to the status the service serves: the caller's own refusals (400, 422, 409, 413, 429) pass through; a downstream failure or a refusal of this service's credentials (401, and 403 when it concerns the service, not the caller) is 502; a timeout is 504; the body is `application/problem+json`; the downstream text of a credential refusal stays in the log. The helper lives in the shared common package, which is not initialized in the assistant checkout here (`common` shows as uninitialized), so I could not read it. Unverified.

**japes today.** Clients already classify (`KernelNotFound`, `KernelRejected` for 400/409/422, `KernelUnavailable` for connection failure or 5xx in `clients/kernel_admin.py:51-73`; the Knowledge Hub client has request, access and unavailable errors). Plato routes map their own error types (`plato/api/formal.py:32,147`, `processes.py`, `directory.py`), and japes' `common` (v0.8.0) has no `core/problems`. There is no shared "client error to served status" function, and no Plato route forwards a Kernel or Knowledge Hub error today (grep of `plato` and `jazzx_sdk/server` for the client error types finds no route handler).

**Verdict: watch.** The rule is right and a host serving Kernel answers will want it; build it only when the first Plato route or a host asks, as `jazzx_sdk/server/plumbing/` helper beside the other route plumbing (list the directory first, then say whether it joins). The one sentence worth keeping now: a credential refusal from a dependency is the service's failure (502), not the caller's 401/403.

## 5. Monotone schema edit check: watch, XS

eval-service 71f4407 lets a learning run edit an output schema only if the new schema keeps every key, value and list item of the old one (an enum value or property may be added). japes has no such predicate (grep for superset, monotone, backward-compatible checks finds only unrelated hits), and no japes caller applies a model-proposed edit to a typed schema (guidance and pack changes go through change classes and approval). Adopt only when a learning loop starts editing schemas: `schema_only_widens(old, new)` beside the change-class code, about 25 lines.

## 6. Commits reviewed and judged no-gap

| Commit(s) | Lead | Why no gap |
|---|---|---|
| kernel 279d50de, 0369a604, 6ccd61ee, 1a236f9b | credentials on spans; drop rejected params | Closed in the 2.7.8 note; `v280` records redacted tool inputs and outputs (`observability/agent_hooks.py:29-33`, `redact_structure`) |
| kernel 752beb47 | setup failure leaves an invocation in progress | A service flow fix. japes' `runs/` and experiments already reap stale work (`runs/store.py:297`, `experiment/experiments.py:256` `reclaim_stale`) and `ExperimentRunner.cancel` exists (`:562`) |
| kernel 0f6a2850; knowledge_hub da4193f1; assistant de1a481 | backfill `tenant_id` after a tenant migration | Service migrations. Plato's tables carry `tenant_id` NOT NULL from the first migration (`plato/migrations/versions/0001_initial.py:38`), so there is no nullable window to backfill |
| kernel 1adf9069, 59f97bf2; d73ce52b, 930b57ac, ba654462, 68115ef3 | Redis ORM cache TTL; workspace config upload and download | Service-internal |
| kernel 5a3a3fba (ADI rate limiting and retry) | rate-limit retry | Same as lens review item 1; japes resumes a poll 429 from the continuation token (`tools/documents/docintel_azure.py:327-361`) |
| eval-service fece271, 6e0120b (see 3), 7418064, c7b32a1 | unstarted runs on worker timeout; bulk export with 413 and a raw-size cap | Stale and unstarted runs covered as above; bulk export is a service endpoint (the cap is one named multiple of a limit, nothing to carry) |
| eval-service 4a1c690, 9e10f7e, c1c6b46, c10f17c, 831bf87, 58bc4a1, be6b5dd and the PRD-13..16 learning run (about 20 commits) | learning service: feedback in, candidate release out, golden-set regressed/improved/unchanged | Pipeline-specific service built on Temporal; japes has the comparison and per-case regression classes (`evaluation/guidance_ab.py`, `experiment/comparison.py`) and the guidance lifecycle. Only the schema-widen rule (5) is generalizable |
| eval-service 9e9d6f2 | scorer sync from configurable sources | On `v280` as `evaluation/scorers/custom_sync.py:38` (`sync_scorers`) |
| eval-service e02f4d9, 6ce826a, c5c1d5c | serve the Kernel and Knowledge Hub clients from the SDK behind a flag | A consumer adopting japes; no SDK ask visible |
| eval-service fece271 (second half) | queue content arrives already parsed | `queue/processor.py:105` `parse_message_content` takes both |
| knowledge_hub 99f93a42, f5f3181c, 68fcd561, 6b3b08f0, 06aaa1b4, 5d9322f1, a813d045 | copy-on-write of Host collections in a workspace; workspace global config; touch and clone cleanup fixes | Service schema and tenancy code; japes' mock models the copy-on-write (`clients/mock_workspace_copies.py`); workspace id format and claim items closed in the 2.7.9 note |
| knowledge_hub e6b71e0b | MCP tool calls pass identity and workspace scope | Service-side MCP forwarding; japes mounts MCP only on demand |
| assistant 3942d15, 8394050, a8aecc4 | see 4 | Watch only |
| assistant bc10e63, 4ff2be6, f6ff916, 0b89c05, 5c310fb, f17e231, 1f230d6, 029b0fb, f0ecb12 | page controls, standalone apps, gateway route, team closure, workspace forwarding, multipart bundle upload | Service code; gateway route exists in japes; `upload_agent_config` wraps the multipart body itself (`clients/kernel_admin.py:477`) |
| jazzx-assistant d7135f7, 4812842, 976eced | adopt `PreflightGate`; unparseable verdict | The consumer works around a refusal-on-unparseable default with a sentinel; `v280` already has `on_unparseable="raise"` and `GateVerdictUnparseable` (`agents/interactive/gate.py:28,74`). Migration note for the consumer, no SDK change |
| jazzx-assistant 95310ae, 1deb278, 5fb76a8, 8ff74e1 | workspace claim on own clients; ontology ids; prompts | Closed in the 2.7.9 note (`add_claim_clients` is on `v280`, `scope_claims.py:92`) or prompt content |
| macer 1626c64d, 27263b9d | input trim for cache hits | On `v280`: remembered state and a slack fraction (`agents/run_kit.py:498-577`), lens item 3 |
| macer 8569362f, 6988c5fb | batch results keyed by rule id; provider-safe ids | japes matches batch verdicts by `rule_id`, not position (`agents/adjudication/segment.py:160-168`), and sanitizes schema names (`llm/structured.py:schema_name`). One residual: the sibling makes each rule a required schema field so a short answer fails the schema; japes allows a missing rule and reports it as such. Not a defect |
| macer 861e8204, ee9de15e, cbc7d913, 3d2f33df, f4e842d3, b39bfefc, 3a532348, 4cc24ea3 | borrower-token swap, section instructions, inline documents, condition grouping, ontology tests | Domain or pack content |
| macer 25f9a508, 044ca68a, 504bb59a, 1a549598 | scenario e2e with a mock model server; test moves | Consumer test infrastructure; japes has a keyless scripted model (`llm/scripted.py`) |
| macer 593a493b, dcc3e40e, b0bfb0ca, ef5e88d0 and the export-loan commits | parallel, resumable dataset push and pull | See below |
| macer 5b065d25, 49d84ff8, 4cb9c045, e8bfb2aa, 481eb889, 55c3fae1, 7cf91e2a | REPL list and stop; response.incomplete; cost breakdown; catalog lock; path containment | Covered in the 2.7.8 and 2.7.9 notes |
| juno 130c9dc9, 82360022, 0cdc6455, 31c54daf, c4627dc6, 53533552, d2076a96, 8be61a2b, ea47e214, 73a8a67a, 7b8953ea, 114b17c0, 215abc5c, 445609ed, 786b9819, 35ad33dc, 357b84e7, 88e1c7f3 | builder copilot: repair loop, pattern suites, instruction trims, repository search, ontology scope, count via the Kernel API | Product behavior; the count pattern was lens item "exact count" (on `v280`: `kernel_admin.py:220,295`) |
| client-api | none in 14 days | none |

**macer resumable transfers (skip).** The commit makes a file-tree mirror (index file of digests, fsspec store) copy 16 files at a time, records only files that arrived in the index and raises after (so a re-run resumes), stops starting new files after the first error with a flag rather than future cancellation, and has pull refuse index entries that resolve outside the target. japes has no directory-mirror surface (the nearest is `tools/documents/local_cache.py`, a filename to document id manifest hydrated from the hub). Two small rules to keep in mind if one is ever added: a transfer that fails part way writes what arrived before raising, and an index read from a remote is untrusted for path containment. `local_cache.py` builds paths from manifest filenames; the manifest is git-committed and local, so I judge it trusted and did not test it for `..` entries (unverified, no action).

## Top picks for 2.8.0

1. **Tolerant tool-argument JSON, and stop running a tool on `{}` after a parse failure** (section 1): S, includes a latent bug in the gateway adapter.
2. **Per-segment model and effort in the adjudication spec** (section 2): S, pack data, no new module.
3. Watch items 3, 4 and 5 stay unbuilt until a japes caller or a host shows the need.
