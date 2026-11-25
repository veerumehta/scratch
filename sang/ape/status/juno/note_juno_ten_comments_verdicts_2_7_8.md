# Juno's ten comments on 2.7.7: verdicts against v278

Author: Virendra Mehta. Source: the ten comments from the Juno team on their move to 2.7.7 (juno #450 and #451), relayed by the coordinator. Each was checked against `v278` code before a verdict; the comments are advisory. Sizes: XS under 30 lines, S under 100, M under 300, with tests.

| # | Ask | Verdict | Size |
|---|---|---|---|
| 1 | `tools.iter(source="native")` never ends | Real. Fixed in `5c3060b9` | done |
| 2 | async `workspace_mode` | Accept narrower: a per-call `mode=` on `kernel_for`. Built | done |
| 3a | a Kernel URL for shared workspaces | Accept. Built (`shared_kernel_url`) | done |
| 3b | a host Kernel that works across event loops | Accept narrower: route `.kernel` through the loop-aware cache with a pass-through view. Not started; planned separately | M |
| 4 | a host-built `Agent` | Push back on a ready `Agent`; most of the need is covered today; the narrow gap (`openai_client=`) is built | done |
| 5 | cancelling `respond_stream` leaves tool tasks | Real, including a skill sub-agent. Built | done |
| 6 | `on_event` repeats the deltas | Push back on tagging; the split is documented | done |
| 7 | `compact()` at turn end | Later; needs their need stated against the session they hold | S |
| 8 | openai-agents 0.23+ | Report only; no bump needed | none |
| 9 | resume a started run | Later; no plan exists | L |
| 10 | `SKILL.md` skill packages | Later; shares ground with an assistant plan | L |

## 1. `tools.iter(source="native")` loops forever (fixed)

Kernel's own route says it: `source=native` "ignores pagination, filtering, ordering, and include_deleted" and returns every native tool (plus the discovered MCP tools) on each request. `_pages` stopped only on a short page, so with 100 or more native tools every page was full and the listing never ended. Reproduced on the real generated client over a mock Kernel that answers as the route does, with a request cap that turns the loop into a failure.

The family, as the plan asked: every `_pages` caller (agents, tools, steps, tool invocations) and every source variant.

- `source="native"` is one request (`_Service._whole`), and the caller's `skip` and `limit` are applied to the answer. A warning says `query`, `orderby` and `include_deleted` are ignored by Kernel.
- `_pages` stops on a page equal to the one before it (any route that ignores `skip`), and logs it.
- `source="all"`: Kernel applies `skip` and `limit` to each source, so `skip` and `limit` are per source there and a window holds up to `limit` tools of each. Every item of a page is yielded; cutting a page at `limit` would drop items that no window sees again (a first version did, and a review caught it).
- `StubKernel` lists native tools as Kernel does (non-deleted, unordered).

Four of the new tests fail on the old code; the two-window test on `source="all"` and the no-limit test guard the all-source rules.

## 2. `workspace_mode` is sync, Juno's lookup is async

`ClientLayer.kernel_for` is a sync method that returns a handle; `_mode_of` calls `workspace_mode(workspace)` inline. Taking an async callable would make `kernel_for` async, which breaks every caller that holds the result, or would need a second async method that duplicates it. The layer's other override kwarg, `request_headers_provider`, is sync as well (it runs inside an httpx hook).

Verdict: accept narrower. `kernel_for(workspace_id, *, mode=None)`: the host awaits its own lookup and cache (its Builder Studio call) and passes the mode it found; `workspace_mode` stays the sync default for hosts with a local registry. No async code enters the SDK, and the host keeps its cache where its data is. `mode` is checked against the two known values as `_mode_of` does. `invalidate_workspace_kernel` takes the same keyword. Size XS, with tests for both modes and a bad value.

## 3. One `kernel_url` for host and shared; `ClientLayer.kernel` is not per event loop

Both are true. `.kernel` builds one `KernelClient` and caches it on the layer (`_kernel_client`); a connection pool belongs to the loop that first used it, so a second `asyncio.run` in a worker reuses a pool bound to a closed loop. `kernel_for` already solved this: `WorkspaceKernels` keyed by running loop, then URL, with idle eviction.

- **3a, a separate shared URL.** `kernel_for` serves a shared workspace from `kernel_url`, the same URL `.kernel` uses. Accept: `ClientLayer(shared_kernel_url=)`, defaulting to `kernel_url`, so existing hosts change nothing. Size XS.
- **3b, a loop-aware host client (not started).** Accept narrower, as its own item. The sketch:
  1. A `HostKernel` view in `clients/kernel_workspace_view.py` beside `ScopedKernel`: it holds `resolve: () -> KernelClient` and no headers, and forwards every attribute and call to the resolved client. `ScopedKernel` cannot serve: it adds workspace headers and raises `WorkspaceScopeError` for a method with no `request_headers`, which `call_tool` is.
  2. `ClientLayer.kernel` returns `HostKernel(lambda: self._kernels().get(self._kernel_url))` when `kernel_url` is set, so the client is per running loop and per URL through the same `WorkspaceKernels` cache `kernel_for` uses; the mock and import-failure fallbacks keep their current single object. `_kernel_client` and the close path at the end of the layer move to the cache.
  3. A host Kernel and a shared Kernel at one URL share one client; at different URLs (3a) they are two.
  Eviction risk, the reason it is M and not S: the cache closes a client after `KERNEL_CACHE_IDLE_SECONDS` (900 s) with no call, and above `KERNEL_CACHE_MAX_WORKSPACES` (32) per loop. A plain cached client returned from `.kernel` would be closed under a long-lived holder (a service that keeps `ctx.runtime.kernel` for the process). The view avoids this by asking the cache on every call, as `ScopedKernel` does, but then identity changes: `layer.kernel is layer.kernel` holds, a held reference is the view and not a `KernelClient`, so `isinstance(..., KernelClient)`, `kernel_client._raw_client` and similar reads on a holder break. Before building: grep every holder (`mcp/kernel_tools`, `agents/kernel_model`, `experts/discovery/default`, Plato and the consumers; whether they keep it past one call was not checked), decide whether the view forwards `__class__`-style checks or the holders change, and give the host client a longer idle limit or none (it is the layer's main client, not a per-workspace one). Tests: two `asyncio.run` calls each get a working client; a held view still works after the idle limit retired its client; `close()` on the layer closes the host client of every loop. Until it lands, a per-loop `KernelClient` built by the consumer is a sound workaround.

## 4. A host-built `Agent`

The concern in the ask is right. A ready `Agent` skips `AgentExecutionService.openai.build_agent`, and with it `resolve_model` (retry wrapper, provider choice), `with_cost_tier` (flex pricing) and the gateway route (the OpenAI client is the gateway's when the route is on); those three are read in `build_agent`. The turn's model-call ledger, which fills the response's usage, is created beside it in `_build_agentic`; whether it reaches a host-built `Agent` was not traced, so treat the usage and cost of such a turn as unverified rather than known wrong.

What already covers the stated needs, all on 2.7.7:

| Juno needs | Seam today |
|---|---|
| model settings | `model_settings` on the constructor, and `RunConfig.model_settings` |
| hooks | `hooks` on the constructor (run hooks) |
| guardrails | the spec's guardrail catalog, plus `RunConfig` input and output guardrails |
| dynamic instructions | `persona_suffix` as a callable, resolved when the run reads its instructions |
| a gateway client | the AI Gateway route (`use_gateway`, host-supplied route), which swaps the client under the same wrappers |
| the model object | `RunConfig.model` or `model_provider` (an Agents SDK feature) |

One gap remains that is narrow: a host that has its own `AsyncOpenAI` (its gateway client) and wants japes to build the model on it with retry, tier and metering intact. `resolve_model` already takes `openai_client=`, but `AgentExecutionService` builds its `OpenAIProvider` from the key and the route only. Recommend: `AgentExecutionService(openai_client=)` handed to the provider, which then resolves models on it. That is the smallest extension that keeps the LLM layer in the path. Built as `AgentExecutionService(openai_client=)`; Anthropic and Gemini providers were left (not asked for; Claude through the gateway uses the gateway's client).

If a ready `Agent` is still wanted after that, the cost is explicit: it would be an opt-in `agent_factory` documented as outside metering, cost and the governance hooks, and I would not recommend it.

## 5. Cancelling `respond_stream` (built)

Real, and the sub-agent case reproduces. The Agents SDK's streamed result, when its consumer is cancelled, cancels its tasks but returns without awaiting them ("queue-wait cancellation should return without awaiting long-running tasks"), and japes did not wait either. Repro on openai-agents 0.24 with a scripted model and a 0.5 s async tool, directly and through a skill sub-agent: the log read `tool started`, `consumer ended`, `tool cancelled`, so the tool outlived the turn by a window in which it could still write.

Fix: the two streamed runs (`respond_stream` and the streamed-reasoning run) end the run in a `finally` (`_settle_run`): when the run task is still going it is cancelled and awaited, for at most `RUN_SETTLE_SECONDS` (5 s), with a warning if it does not end. A finished run is left alone. Tests: the cancelled consumer returns only after `tool cancelled` (direct tool and skill sub-agent; both fail on the old code), the bound with a stand-in run that never ends, a finished run not cancelled, and an uncancelled stream unchanged. The blocking `respond` already ended its tools first (same log, pinned by a test), so it needed nothing. Limits, stated in the guide: a tool that ignores cancellation (a call blocked in a worker thread) cannot be stopped by asyncio and is not waited for beyond the bound; `aclose()` between events takes the same path as a cancel and was not exercised separately.

## 6. `on_event` and the deltas

By design (2.7.7 record): `on_event` is a tap on the Agents SDK run, so it sees every raw event including the text deltas, while `respond_stream` also yields its own text events. A consumer that reads both counts the tokens twice, and one that reads only `on_event` misses text the run did not produce: a guardrail block, a card question. The follow-up run that turns a prose question into a card is not streamed to `on_event`; that is documented in the 2.7.7 entry and intended (it is not the user-visible run).

Push back on tagging each delta. The raw events are the Agents SDK's, and wrapping them with a source is the wider event type 2.7.7 chose not to add. What is missing is a sentence in the docs: read text from the events `respond_stream` yields and use `on_event` for tool, reasoning and agent-update events. The sentence is in the `respond_stream` docstring and in `docs/AGENT_TURNS.md` (a streaming section). Built.

## 7. Compaction between turns

A session a host builds per run never compacts between turns: the compaction state lives on the session object (stated in `build_responses_compaction_session`). Japes' own path binds a store-backed `ConversationStoreSession` per turn through `bind_conversation`; the compaction policy (`CompactingConversationStore`, `ResponsesCompaction`) is configured on the spec and the store, and when it fires was not traced for this note. A host-injected session (`session_factory`) is the client's own, with no compaction retry (a comment in `_build_agentic` says so).

An explicit `compact()` at turn end would mean japes calling the host's session, which it does not own. Later: it needs Juno to say which session object they hold, because the narrow answer (a documented `await agent.compact(session_id)` that runs the store's compaction policy for a japes-bound session) does not help a host-injected one. If they bind through japes' store, S; if they inject their own session, it is the host's call to run its session's compaction. Ties to their BSD-6402; ask for the ticket's repro before building.

## 8. openai-agents 0.23 and later

Japes declares `openai-agents >= 0.22.0` (a floor, no cap), locks 0.24.0, and the 2.7.7 host-run tests and the interactive suites were run on both 0.24 and 0.22.0. So japes does not plan a move because it is already on 0.24 in the lock; the `< 0.23` cap is Juno's own, and it resolves against japes' floor (0.22.x is supported and was exercised). No test in japes puts masked or filtered stored history through the compaction path on 0.24, so Juno's observation (compaction skipped when stored history does not match exactly; tool error detail dropped) is untested on our side. Nothing to bump. If Juno wants 0.24, the ask for them is a repro of the masked history, and ours is a test that runs a store-backed session with masked tool outputs through compaction on the lock version. Size S for the test; the fix, if the test shows one, is unknown until it runs.

## 9. `TurnRun` resuming a started run (later)

No plan covers it. The nearest are the Conductor's suspend and resume for a single run (noted in the deferred-patterns design note as not for a turn) and the Kernel salvage plan's resume markers on invocations. A turn is one model loop, and a resume needs a checkpoint of tool results and a replay-safe tool contract; the Temporal-backed launcher is the closer fit for durable resume. Leave for the platform patterns work.

## 10. `SKILL.md` skill packages (later)

Plans that touch it: the Juno scan (their 35 skill packages with `SKILL.md`), the models and prompts cross-repo plan (their own `prompt.md` and `SKILL.md` format), and the memory scoping plan (procedures live in `SKILL.md`). Japes' side today is `skill_defs` and `skills/<name>` profile folders with prompt references, and processes as direct-tool skills. No plan exists for references, scripts, a sandbox or MCP per skill in a package. A design note comparing Juno's package format with `skills/<name>` would be the first step, shared with the assistant team; not 2.7.8.
