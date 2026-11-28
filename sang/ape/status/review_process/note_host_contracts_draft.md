# Host contracts: how each consumer actually calls the SDK (draft, opus-xrepo, 2026-11-27)

Purpose: the context a reviewer reads to judge an SDK change (japes, package `jazzx_sdk`) against how hosts call the code today. Facts come from reading each consumer's checkout at `/Users/sangit/src/<name>`; every claim has a `file:line`; anything not found is marked UNKNOWN. Paths below are relative to the consumer repo (for jazzx-assistant, to `src/jazzx_assistant/`, written `ja:`). Import counts are an AST pass over every `.py` (tests included), distinct modules and distinct names, run on the checkout as it sits.

## Pins at a glance

| Host | Pin | Where | Locked version |
|---|---|---|---|
| jazzx-assistant | git rev `ae974845...` | `pyproject.toml:53`, `uv.lock:1377` | 2.5.7 (`uv.lock:1376`) |
| macer | tag `v2.7.7` | `pyproject.toml:29`, `uv.lock:1697` (commit 3c46da1) | 2.7.7 |
| juno | commit `3c46da1...` | `pyproject.toml:70` (comment says v2.7.7) | 2.7.7 (by comment) |
| assistant | branch `plato` (floating) | `pyproject.toml:73`; lock `poetry.lock:2163-2164` resolves `6d88ea61...` | 2.7.4 (`poetry.lock:2101`) |
| jaci | branch `plato`, extras `server,documents` | `pyproject.toml:29`; `uv.lock:1540` resolves `bc460493...` | 2.7.8 (`uv.lock:1539`) |
| jeio-poc | commit `061b29ad...`, extra `mcp` | `pyproject.toml:40`, `uv.lock:1358` | 2.6.4 (`uv.lock:1357`) |

Reading: no host is on 2.7.9; jazzx-assistant is four minor versions behind (2.5.7). The two floating-branch hosts (assistant, jaci) pick up whatever plato holds at their next lock.

## jazzx-assistant

1. Cancellation and drain. Every grace is a 5 s constant, sized to one store write plus its retry.
   - `ja:ingress/ws/turn/coordinator.py:87` `_TERMINAL_GRACE_SECONDS = 5.0`; used at `:513` (cancel while the question is being recorded: `asyncio.shield`, then `asyncio.wait({task}, timeout=5)`, then `uncancel`) and `:789`/`:791` (cancel during the terminal phase; on expiry the client gets `persistence_failed`, `:426-432`).
   - `ja:ingress/ws/session/registry.py:326` `_CANCEL_GRACE_SECONDS = 5.0`; `drain()` (`:269`) waits up to `turn_hard_timeout_seconds` (default 300 s, `config/settings.py:219-221`) for in-flight turns (`:287`, `:297`), cancels the rest, then gives them 5 s for their `finally` blocks (`:310`), then 5 s for follow-ups such as the title write (`:316`).
   - Shutdown order: `ja:ingress/server/app.py:91-92` flips `/ready` to draining, then runs `registry.drain`, all before japes closes the client layer (comment `:89-90`).
   - Socket flush: `ja:ingress/ws/turn/coordinator.py:1132` `sink.drain(ws_terminal_flush_seconds)`, default 5.0 (`config/settings.py:311-313`); session expiry flush 2.0 (`ja:ingress/server/app.py:213`).
   - Consequence for the SDK: any SDK wait that runs inside a cancelled turn's `finally` shares a 5 s budget with the host's own store write. The writer's 2 s per-request timeout is chosen so two attempts plus the first backoff fit in 5 s (`ja:clients/assistant/writer.py:27-28`: 4.25 s).
2. Polling. No `wait_process` or SDK status polling found (grep of `src`). The queue worker loop is japes' `JazzXRuntime`: `poll_interval=settings.poll_interval` (`ja:ingress/queue/runtime.py:43`), default 5 s (`config/settings.py:81-84`), `visibility_timeout` default 2700 s (`:73-76`, passed at `ingress/queue/runtime.py:22`). Own polls: session reaper every 60 s (`config/settings.py:265-267`); the HTTP turn-poll endpoint is the host's own (`ingress/http/router.py:303`).
3. Totals. The host prices through the SDK but on aggregated usage: `ja:core/engine.py:610-619` takes `reply.usage` (parent plus specialists), floats it, and calls `compute_cost_from_metrics(usage, config.model_name)` (import `core/engine.py:16`) once on the sum, writing `cost_usd` to the span; failure is swallowed (`:621-622`). The comment at `:615-617` relies on japes warning once per process for an unpriced model. It does not use `usage()["cost_usd"]`.
4. Retry and timeout it passes. Into the SDK: nothing found (no `RetryConfig`, `max_retries`, `RetryStrategy` in `src`). Its own: the `RetryPolicy` at `ja:ingress/server/services.py:138` and `persistence/conversation/store.py:214-220` is the host's persistence retry (`kh_write_attempts=3`, `kh_write_backoff_seconds=0.25`, `config/settings.py:199-208`); hard turn timeout via `asyncio.timeout(deadline)` (`ingress/ws/turn/coordinator.py:726`); eval-service and kernel reads 5.0 s defaults (`config/settings.py:452-454`, `:471`); assistant read 5.0 s x3, write 2.0 s x2 in grace (`config/settings.py:163-180`).
5. Identity. Reads only `x-security-context` inbound (`ja:ingress/auth/identity.py:61`, never `x-user-*`, doc `:6-24`); binds it via `jazzx_sdk.security_context(...)` and `propagated_headers(...)` (`:56`, `:229-230`). Outbound: no `request_headers_provider` on the runtime, so japes' default provider forwards identity (comment `ingress/queue/runtime.py:34-37`); the Assistant writer forwards `x-security-context` through `request_headers_allowlist` (`clients/assistant/writer.py:97`); reader, eval-service and kernel clients set `x-security-context` explicitly (`clients/assistant/reader.py:167`, `clients/eval_service.py:213`, `clients/kernel.py:92`). No tenant header found; it relies on the Knowledge Hub decoding `x-security-context.userId` (`identity.py:19-24`). It deliberately does not use japes' identity decode (lossy UUID coercion, `identity.py:26-36`).
6. Imports: 20 modules, 55 distinct names, 104 `from` statements across 59 files (162 name occurrences). The expected ~118 did not reproduce here (the figure fits jaci's 113 modules, see below). `uniq -c` over the `from ... import` and `import ...` lines, grouped:
   - Core and host: `jazzx_sdk` 24 (top-level names), `handlers` 1, `identity` 1, `queue` 1, `runtime` 2, `server` 1, `client_layer` 1.
   - Streaming: `streaming` 34 (incl. `import jazzx_sdk.streaming` 1), `streaming.publisher` 1.
   - Agents: `agents` 11, `agents.interactive` 5, `agents.interactive.session` 1, `agents.models` 1.
   - Fabric and clients: `fabric` 8, `fabric.docs` 2, `clients` 1, `clients.knowledge_hub_client` 6.
   - LLM and tools: `llm.cost` 2, `llm.manager` 1, `tools` 1.
   - Most-imported single module: `jazzx_sdk.streaming` (34 statements; the streaming event and publisher types are the host's widest SDK surface).
7. Pin: see table.

## macer

1. Cancellation and drain. Job mode, one message per process: `runtime.run_once()` (`src/macer/japes/main.py:1647-1648`, docstring `:1609-1613`). SIGTERM cancels the main task (`:1642-1647`, `loop.add_signal_handler`); the handler's `except BaseException` terminates the MLflow run as KILLED (`:847-850`, `:1541`). Exit 143 on cancel (`:1677-1679`). The platform grace is 30 s per its own check script (`scripts/prod_sigterm_check.py:44` `STOP_GRACE_S = 30`). No explicit SDK drain window; whatever `run_once` does on cancel runs inside that 30 s. UNKNOWN: how much of it the SDK needs.
2. Polling. None (no `wait_process`); one `run_once`, then exit. `visibility_timeout` 2700 (`src/macer/runtime/config/defaults.yaml:137`, passed `main.py:1622`); `max_messages` 1, "no effect in job mode" (`main.py:1623-1625`).
3. Totals. The host prices itself with its own table: `src/macer/utils/cost.py` (`MODEL_PRICING`, `compute_cost_breakdown` at `:673`, per-component math `:710-724`). It takes only Fireworks identity and prices from the SDK: `sdk_cost.is_priced` / `get_model_pricing` (`cost.py:613-615`), `fireworks_model_id` (`:29-32`, used `:653-654`); a custom deployment prices at zero (`:648`, `:652-654`). SDK `compute_cost*` and `usage()["cost_usd"]` are not used. Risk: any change to `jazzx_sdk.llm.cost` row fields (`input`, `output`, `cached_input`, `cache_creation`, read at `cost.py:616-621`) or to `is_priced` breaks Fireworks pricing.
4. Retry and timeout. It builds OpenAI clients itself with its own timeouts: standard 500 s, flex 900 s (`src/macer/agents/__init__.py:75`, `:80`, used `:166-169`); its own `RetryingModel` with `max_attempts=settings.llm_max_retries` (`agents/__init__.py:301`, `:318`, `:332`; `src/macer/models/retrying.py:134-144`). The SDK pieces used are routing and model identity: `gateway_target`, `prepare_gateway_route`, `set_gateway_route` (`agents/__init__.py:19-24`, `runtime/ai_gateway.py:23-24`), `FireworksModel`, `fireworks_client` (`agents/__init__.py:18`). No `RetryConfig` import.
5. Identity. Provider on the runtime: `request_headers_provider=_get_request_headers` (`main.py:1633`) sends `x-security-context` from a contextvar set per message (`:106-107`, `:323-327`, `:127-129`) plus a W3C `traceparent` from the active OTel span (`:131-137`). No `x-user-id`, no tenant header.
6. Imports: 11 modules, 28 names, 34 statements, 25 files. `clients` 13 (almost all `KnowledgeHubClient`, in TYPE_CHECKING blocks), `llm.gateway.route` 4, `llm.model_identity` 4, `clients.knowledge_hub_client` 2, `client_layer` 2, `llm.gateway.common` 2, `agents.fireworks` 2, `models` 2, `jazzx_sdk` 1 (`Handler`, `HandlerContext`, `JazzXRuntime`, `QueueSettings`, `ResponseMessage`, `main.py:24-30`), `handlers` 1, `llm` 1.
7. Pin: see table.

## juno

1. Cancellation. Its own stop wrapper around the SDK's interactive run: "the SDK cancels its run without waiting for the host tools it started" (`app/copilot/interactive_host.py:24-26`); `cancel()` cancels the task and running tools (`:224-228`); the `finally` gathers them with no timeout (`:274-281`, `await asyncio.gather(*stopping, return_exceptions=True)`), so a stop waits unbounded for host tools. Relies on `InteractiveAgent.respond_stream(...)` with `on_event` and a final `event.done` carrying `response` (`:236-247`). UNKNOWN: any SDK-side drain interplay.
2. Polling. None of its own against the SDK (no `wait_process`). Rest unknown.
3. Totals. The host does its own: per-LLM-call token capture in an `agents` SDK hook (`app/copilot/cost_hooks.py:115-160`, reads `usage`, `input_tokens_details.cached_tokens`), persisted to its own table (`app/copilot/skill_service.py:3269-3295`), with its own pricing-cliff threshold (`cost_hooks.py:20`, `:185-190`). Takes nothing priced from the SDK.
4. Retry and timeout. Two layers, neither a japes retry type: model retry is the `agents` SDK's `ModelRetrySettings` (`skill_service.py:174-187`: 3 retries, 0.5 s to 8 s backoff, statuses 408/429/500/502/503/504). Run-level recovery calls `jazzx_sdk.agents.run_kit.run_with_recovery(run_once, feedback=, name=, on_retry=)` (`app/core/agent_runner.py:101`, `:121-123`), catching `IncompleteOutputError` from `jazzx_sdk.agents.models` (`:100`) and re-raising the original `APIStatusError` (`:126-127`); `sdk_recovery=False` opts out (`:51`). Context-window fallback: `is_context_window_error`, `run_with_context_window_fallback` (`skill_service.py:37-40`). Kernel and KH client timeouts: not set in `app/core/jazzx_clients.py` (UNKNOWN: SDK defaults apply).
5. Identity. `ClientLayer(knowledge_hub_url=..., request_headers_provider=get_request_headers)` (`app/core/jazzx_clients.py:72-74`): forwards the request context's `x-user-id`, `x-security-context`, `x-user-*`, `x-request-*` on every outbound request (comment `:61-66`); no bearer token (`:67-70`). Kernel clients get no identity headers: `request_headers_provider=_no_identity_headers` (`:109-111`, `:140`, `:166`), with per-call headers passed as `request_headers=` (`:315`) and workspace scope headers added by the host.
6. Imports: 9 modules, 15 names, 15 statements, 8 files; mostly lazy (inside functions). `agents.interactive` 2, `agents.interactive.responses_compaction` 2, `agents.models` 2, `agents.run_kit` 1, `client_layer` 2, `clients` 2, `clients.kernel_admin` 1, `clients.kernel_admin_types` 2, `jazzx_sdk` 1. The `KernelAdminError` and `AgentUpdate`/`ToolSpec` types are used (`jazzx_clients.py:309`, `:365`, `:424`).
7. Pin: see table; juno's `knowledge-hub-client` is pinned to the same rev japes pins (`pyproject.toml:67`, comment "poetry needs one").

## assistant

1. Cancellation. UNKNOWN for SDK runs: no `CancelledError` or `.cancel()` handling around `InteractiveAgent` or `run_chat_turn` (`app/uaf/runtime.py:356-377`, `app/conversation/message_manager/chat_handler.py:370`). The only cancel handling found is its SSE hub (`app/sse/stream_hub.py:190-276`), not SDK calls.
2. Polling. Its own poll of Kernel invocations, not an SDK wait: `app/uaf/runtime.py:635-645` loops `get_agent_invocation` until SUCCESS/FAILED/CANCELLED with `poll_interval` default 0.5 s (`:561`, `:573`) and `poll_timeout` default 120 s (`:562`, `:574`), both overridable per definition. A process-API call uses `timeout_seconds` default `process_api_timeout_seconds` = 30 (`app/core/config.py:23`, `:83`; `app/uaf/runtime.py:764-774`, `pollInterval` 500 ms).
3. Totals. UNKNOWN: no `usage` or `cost` handling found in the files that import `jazzx_sdk` (grep of `app`); it appears to take none from the SDK.
4. Retry and timeout. Passes none to the SDK. Interactive turn: `max_turns` 30, `stream` True (`app/uaf/runtime.py:287-288`). Chat turn: `on_step_error=None` ("preserve the current exception behavior", `chat_handler.py:372-376`); `persistence="none"` (`:338`).
5. Identity and scope. `ClientLayer(kernel_url, knowledge_hub_url, request_headers_provider=get_request_headers)` (`app/core/sdk_client.py:68-73`). Outbound allowlist only: `x-security-context`, `x-request-project-id`, `x-sub-tenant-id` (`app/core/downstream_headers.py:13-19`); passed as `request_headers=` on invokes (`chat_handler.py:124`) and `_headers=` (`app/assistant/api.py:95`). Registers SDK scope claims at import: `register_scope_claims(WORKSPACE_CLAIM)` and `register_claims_provider(sdk_scope_claims)` (`sdk_client.py:53-59`), so the SDK sends `x-sub-tenant-id` to kernel (`:46-47`); imports `jazzx_sdk.authority.context` for effect (`:12`) and `jazzx_sdk.scope_claims.validate_claims` is referenced in comments (`app/workspace/context.py:102`). No `x-user-id` forwarded (`downstream_headers.py:3-7`).
6. Imports: 11 modules, 31 names, 25 statements, 13 files. `clients` 8, `agents.interactive` 4, `streaming` 3, `client_layer` 2, `clients.kernel_admin` 2, `scope_claims` 2, `agents.interactive.response` 1, `authority` 1, `clients.kernel_invoke` 1 (`build_request`), `clients.kernel_workspace_claim` 1 (`WORKSPACE_CLAIM`), `pipelines.chat.engine` 1 (`ChatTurn`, `run_chat_turn`, `build_chat_pipeline`, step builders). Deep imports from `pipelines.chat.engine` and `clients.kernel_workspace_claim` are the least stable.
7. Pin: see table (floating branch).

## jaci (breadth only, quick pass)

1. to 5. Cancellation, polling, totals, retry and identity: UNKNOWN (not read in depth). Grep found no `wait_process`, `usage()`, `compute_cost`, `RetryConfig` or drain code in non-test source; `cost_usd` appears only in UI and scripts reading stored metrics (`ui/common/data_loaders.py:42-44`, `scripts/analyze_eval.py:119`). `Dockerfile:3` runs the SDK server in four `JAPES_RUN_MODE` shapes via `jaci.main`.
6. Imports: 113 modules, 394 distinct names, 190 files, the widest consumer by far. Heaviest: `fabric.canonical` 32 (plus `.values` 23, `.evidence` 26, `.refusal` 15, `.profiles` 11, `.authority` 9, `.policy` 7), `finance` 43 (plus `.structure` 6, `.metrics` 5), `conductor` 18, `tools` 16, `modes.schemas` 16, `pack` 20, `handlers` 12, `agents.service` 13, `fabric` 13, `experts.policy.default` 10, `agents.interactive` 10, `agents` 9, `pipelines.*` about 25 across 10 modules, `evaluation*` about 14. Full list: rerun `python3 imp.py <repo>` (AST pass kept in the session scratchpad).
7. Pin: see table. jaci's own docs say its venv is not editable against the japes checkout (CLAUDE.md), so the lock is what ships.

## jeio-poc (quick pass)

1. to 5. UNKNOWN beyond: runs japes agents under Temporal (`src/runtime/harness/japes.py:34-37` imports `AgentDefinition`, `InteractiveAgent`, `InteractiveAgentSpec`, `AgentExecutionService`, lazily); Temporal cancel maps to `asyncio.CancelledError` (`src/platform_sdk/adapters/temporal.py:104`, `:116`). Run polling in its demos is by HTTP status, not SDK (`experiments/compare_backends.py:36-39`). No identity or cost handling on the SDK found.
6. Imports: 4 modules, 4 names, 5 statements, 2 files: `agents.definition_store` 2, `agents.interactive.agent` 1, `agents.interactive.spec` 1, `agents.service` 1. All deep imports.
7. Pin: see table (2.6.4, deep imports; any move of those four modules breaks it).

## Unknowns to confirm

- jazzx-assistant: whether the 118 figure counts something this pass did not (name occurrences give 162, statements 104, modules 20).
- Polling of SDK read paths (`wait_process`, process `status()`, lists): no host imports `jazzx_sdk.processes` or calls them (grep of assistant `app`, jazzx-assistant, macer, juno), so the cadence a host would put on them is UNKNOWN. assistant's own start-and-wait is an HTTP call to Kernel's endpoint with `pollInterval` 500 ms (`app/uaf/runtime.py:763-774`), not an SDK poll.
- macer: how long `JazzXRuntime.run_once` takes to unwind on SIGTERM versus the 30 s grace (`scripts/prod_sigterm_check.py:44`).
- juno: Kernel and KH client timeouts (none set in `app/core/jazzx_clients.py`), so SDK defaults apply; any SDK-side wait inside `interactive_host.cancel`.
- assistant: cancellation behavior of `InteractiveAgent.respond_stream` and `run_chat_turn` under client disconnect; usage and cost handling anywhere outside the files that import `jazzx_sdk`.
- jaci: cancellation, polling, retry, identity (not read); jaci's real-world calls through `agents.service` (13 imports).
- jeio-poc: Temporal activity timeouts versus SDK waits.
- Whether any host other than jazzx-assistant prices aggregated usage through an SDK function (only it was found to).

## Changes that would break a host

- A longer SDK settle or flush wait inside a cancel path: jazzx-assistant allows 5 s total per cancelled turn for the store write plus retry (`coordinator.py:87`, `registry.py:326`, `writer.py:27-28`); macer has 30 s for the whole process (`prod_sigterm_check.py:44`). Any added wait must stay well under those.
- Cost semantics: `compute_cost_from_metrics(usage, model)` is called by jazzx-assistant on summed usage (`core/engine.py:618-619`); per-request pricing, tier thresholds or a new refusal for unpriced models change its number or raise (it swallows exceptions, so it would silently drop `cost_usd`).
- `jazzx_sdk.llm.cost.is_priced`, `get_model_pricing` row fields (`input`, `output`, `cached_input`, `cache_creation`), and `jazzx_sdk.llm.model_identity.fireworks_model_id` and `FIREWORKS_DEPLOYMENT_SEP`, `FIREWORKS_PREFIX`: macer prices Fireworks from them (`utils/cost.py:613-621`, `:653-654`).
- Removing or renaming `request_headers_provider` on `ClientLayer`, `KernelClient`, `request_headers_allowlist`, `propagated_headers`, `security_context`, or the default provider's forwarding of `x-security-context` and `x-user-id` (jazzx-assistant, juno, assistant, macer all depend on it).
- `request_headers=` and `_headers=` per-call kwargs on kernel clients (juno `jazzx_clients.py:315`, assistant `api.py:95`, `chat_handler.py:124`).
- Scope-claim registry: `register_scope_claims`, `register_claims_provider`, `WORKSPACE_CLAIM`, `x-sub-tenant-id` emission (assistant `sdk_client.py:53-59`).
- `run_with_recovery` signature, `IncompleteOutputError`, and the original-exception re-raise contract (juno `agent_runner.py:100-127`); `run_with_context_window_fallback` and `is_context_window_error` (juno `skill_service.py:37-40`).
- `JazzXRuntime(handler, queue_settings, poll_interval, knowledge_hub_url, request_headers_provider)`, `run_once()`, `QueueSettings` fields, `HandlerContext.security_context` (macer `main.py:1620-1648`, `:323`; jazzx-assistant `ingress/queue/runtime.py:20-44`).
- `jazzx_sdk.streaming` names (jazzx-assistant, 34 import statements, plus assistant `InvocationStartEvent`, `LLMChunkEvent`, `StreamPublisher`, `set_stream_context`, `clear_stream_context`) and the publisher `event_transformer` hook (`core/progress/relay.py`, comment `ingress/queue/handler.py:123-124`).
- Deep module paths: `pipelines.chat.engine`, `clients.kernel_workspace_claim`, `clients.kernel_invoke`, `agents.interactive.responses_compaction`, `agents.run_kit`, `agents.definition_store`, `agents.service`, `llm.gateway.route`, `llm.gateway.common` (the 83-module move in 2.7.8 is the same kind of change).
- `InteractiveAgent` / `InteractiveAgentSpec.from_dict` / `respond_stream(on_event=...)` event shape with `done` and `response` (assistant `uaf/runtime.py:271`, `:356-377`; juno `interactive_host.py:236-247`; jeio-poc).
- Bumping the floor of any pin: hosts are on 2.5.7, 2.6.4, 2.7.4, 2.7.7 and 2.7.8, so a removal in 2.7.x reaches them only at their next lock, and a plato-tracking host (assistant, jaci) takes it without a code change on its side.
