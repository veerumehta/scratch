# Juno's ten comments on 2.7.7: verdicts against v278

Author: Virendra Mehta. Source: the ten comments from the Juno team on their move to 2.7.7 (juno #450 and #451), relayed by the coordinator. Each was checked against `v278` code before a verdict; the comments are advisory. Sizes: XS under 30 lines, S under 100, M under 300, with tests.

| # | Ask | Verdict | Size |
|---|---|---|---|
| 1 | `tools.iter(source="native")` never ends | Real. Fixed in `5c3060b9` | done |
| 2 | async `workspace_mode` | Accept narrower: a per-call `mode=` on `kernel_for` | XS |
| 3a | a Kernel URL for shared workspaces | Accept | XS |
| 3b | a host Kernel that works across event loops | Accept narrower: route `.kernel` through the loop-aware cache with a pass-through view | M |
| 4 | a host-built `Agent` | Push back on a ready `Agent`; most of the need is covered today; one narrow gap | S |
| 5 | cancelling `respond_stream` leaves tool tasks | Partly real; accept narrower | S |
| 6 | `on_event` repeats the deltas | Push back on tagging; document the split | XS |
| 7 | `compact()` at turn end | Later; needs their need stated against the session they hold | S |
| 8 | openai-agents 0.23+ | Report only; no bump needed | none |
| 9 | resume a started run | Later; no plan exists | L |
| 10 | `SKILL.md` skill packages | Later; shares ground with an assistant plan | L |

## 1. `tools.iter(source="native")` loops forever (fixed)

Kernel's own route says it: `source=native` "ignores pagination, filtering, ordering, and include_deleted" and returns every native tool (plus the discovered MCP tools) on each request. `_pages` stopped only on a short page, so with 100 or more native tools every page was full and the listing never ended. Reproduced on the real generated client over a mock Kernel that answers as the route does, with a request cap that turns the loop into a failure.

The family, as the plan asked: every `_pages` caller (agents, tools, steps, tool invocations) and every source variant.

- `source="native"` is one request (`_Service._whole`), and the caller's `skip` and `limit` are applied to the answer. A warning says `query`, `orderby` and `include_deleted` are ignored by Kernel.
- `_pages` stops on a page equal to the one before it (any route that ignores `skip`), and logs it.
- `source="all"`: Kernel applies `skip` and `limit` to each source, so a merged page can exceed the size asked for. The old loop yielded past `limit` there; it now stops at `limit`.
- `StubKernel` lists native tools as Kernel does (non-deleted, unordered).

Five of six new tests fail on the old code; the sixth (all sources, no limit) guards the termination rule.

## 2. `workspace_mode` is sync, Juno's lookup is async

`ClientLayer.kernel_for` is a sync method that returns a handle; `_mode_of` calls `workspace_mode(workspace)` inline. Taking an async callable would make `kernel_for` async, which breaks every caller that holds the result, or would need a second async method that duplicates it. The layer's other override kwarg, `request_headers_provider`, is sync as well (it runs inside an httpx hook).

Verdict: accept narrower. `kernel_for(workspace_id, *, mode=None)`: the host awaits its own lookup and cache (its Builder Studio call) and passes the mode it found; `workspace_mode` stays the sync default for hosts with a local registry. No async code enters the SDK, and the host keeps its cache where its data is. `mode` is checked against the two known values as `_mode_of` does. `invalidate_workspace_kernel` takes the same keyword. Size XS, with tests for both modes and a bad value.

## 3. One `kernel_url` for host and shared; `ClientLayer.kernel` is not per event loop

Both are true. `.kernel` builds one `KernelClient` and caches it on the layer (`_kernel_client`); a connection pool belongs to the loop that first used it, so a second `asyncio.run` in a worker reuses a pool bound to a closed loop. `kernel_for` already solved this: `WorkspaceKernels` keyed by running loop, then URL, with idle eviction.

- **3a, a separate shared URL.** `kernel_for` serves a shared workspace from `kernel_url`, the same URL `.kernel` uses. Accept: `ClientLayer(shared_kernel_url=)`, defaulting to `kernel_url`, so existing hosts change nothing. Size XS.
- **3b, a loop-aware host client.** Accept narrower. Returning a cached per-loop client from `.kernel` as is would let the cache's idle eviction (900 s) and cap close a client a long-lived holder still has: `kernel_model` and the expert discovery take `ctx.runtime.kernel` and keep it. `ScopedKernel` is the right shape (it asks the cache on every call) but it adds workspace headers and raises `WorkspaceScopeError` for a method that cannot carry them, which `call_tool` cannot; so the host view needs a pass-through variant with no headers. Then `.kernel` returns that view when `kernel_url` is set; the mock fallbacks stay as they are. Risk: `.kernel` is the most-used property in the layer, so the work includes checking every holder (`mcp/kernel_tools`, `agents/kernel_model` and `experts/discovery/default` take `ctx.runtime.kernel`; whether they keep it past one call was not checked) and a test that two `asyncio.run` calls each get a working client. Size M. Until then Juno's per-loop `KernelClient` workaround is sound.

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

One gap remains that is narrow: a host that has its own `AsyncOpenAI` (its gateway client) and wants japes to build the model on it with retry, tier and metering intact. `resolve_model` already takes `openai_client=`, but `AgentExecutionService` builds its `OpenAIProvider` from the key and the route only. Recommend: `AgentExecutionService(openai_client=)` handed to the provider, which then resolves models on it. That is the smallest extension that keeps the LLM layer in the path. Size S. Not built, as asked.

If a ready `Agent` is still wanted after that, the cost is explicit: it would be an opt-in `agent_factory` documented as outside metering, cost and the governance hooks, and I would not recommend it.

## 5. Cancelling `respond_stream`

`respond_stream` has no cancellation handling: no `result.cancel()`, no wait for the run's tasks, no `finally` around the stream loop. Repro on openai-agents 0.24 (the lock) with a scripted model and a 0.5 s async tool:

- Cancelling the consuming task cancels the tool, but after the consumer has already returned: the log reads `tool started`, `consumer ended`, `tool cancelled`. So there is a window in which the turn is over and the tool is still running, which is the report's symptom for a tool that writes.
- A tool that swallows `CancelledError`, and a sync tool run in a worker thread, cannot be cancelled by asyncio at all (asyncio's rule, not reproduced here).
- Closing the generator with `aclose()` between events was inconclusive in the repro (the tool finished before the next event arrived).
- A skill sub-agent reached through `as_tool` was not reproduced: Juno's report says it keeps going, and ours shows an async tool is cancelled. A repro from Juno with their skill would settle it.

Accept narrower: in the streaming agentic run (the generator around `Runner.run_streamed`), on `GeneratorExit` or `CancelledError` call `result.cancel()` and await the run's task (shielded, with a named bound) before leaving, so that when `respond_stream` returns or raises no run task of that turn is left. This closes the window; it cannot stop a thread. Size S, with two tests (consumer cancel, generator close) that fail on the current code through the log order above.

## 6. `on_event` and the deltas

By design (2.7.7 record): `on_event` is a tap on the Agents SDK run, so it sees every raw event including the text deltas, while `respond_stream` also yields its own text events. A consumer that reads both counts the tokens twice, and one that reads only `on_event` misses text the run did not produce: a guardrail block, a card question. The follow-up run that turns a prose question into a card is not streamed to `on_event`; that is documented in the 2.7.7 entry and intended (it is not the user-visible run).

Push back on tagging each delta. The raw events are the Agents SDK's, and wrapping them with a source is the wider event type 2.7.7 chose not to add. What is missing is a sentence in the docs: read text from the events `respond_stream` yields and use `on_event` for tool, reasoning and agent-update events. Accept that sentence in the docstring and the interactive guide. Size XS.

## 7. Compaction between turns

A session a host builds per run never compacts between turns: the compaction state lives on the session object (stated in `build_responses_compaction_session`). Japes' own path binds a store-backed `ConversationStoreSession` per turn through `bind_conversation`; the compaction policy (`CompactingConversationStore`, `ResponsesCompaction`) is configured on the spec and the store, and when it fires was not traced for this note. A host-injected session (`session_factory`) is the client's own, with no compaction retry (a comment in `_build_agentic` says so).

An explicit `compact()` at turn end would mean japes calling the host's session, which it does not own. Later: it needs Juno to say which session object they hold, because the narrow answer (a documented `await agent.compact(session_id)` that runs the store's compaction policy for a japes-bound session) does not help a host-injected one. If they bind through japes' store, S; if they inject their own session, it is the host's call to run its session's compaction. Ties to their BSD-6402; ask for the ticket's repro before building.

## 8. openai-agents 0.23 and later

Japes declares `openai-agents >= 0.22.0` (a floor, no cap), locks 0.24.0, and the 2.7.7 host-run tests and the interactive suites were run on both 0.24 and 0.22.0. So japes does not plan a move because it is already on 0.24 in the lock; the `< 0.23` cap is Juno's own, and it resolves against japes' floor (0.22.x is supported and was exercised). No test in japes puts masked or filtered stored history through the compaction path on 0.24, so Juno's observation (compaction skipped when stored history does not match exactly; tool error detail dropped) is untested on our side. Nothing to bump. If Juno wants 0.24, the ask for them is a repro of the masked history, and ours is a test that runs a store-backed session with masked tool outputs through compaction on the lock version. Size S for the test; the fix, if the test shows one, is unknown until it runs.

## 9. `TurnRun` resuming a started run (later)

No plan covers it. The nearest are the Conductor's suspend and resume for a single run (noted in the deferred-patterns design note as not for a turn) and the Kernel salvage plan's resume markers on invocations. A turn is one model loop, and a resume needs a checkpoint of tool results and a replay-safe tool contract; the Temporal-backed launcher is the closer fit for durable resume. Leave for the platform patterns work.

## 10. `SKILL.md` skill packages (later)

Plans that touch it: the Juno scan (their 35 skill packages with `SKILL.md`), the models and prompts cross-repo plan (their own `prompt.md` and `SKILL.md` format), and the memory scoping plan (procedures live in `SKILL.md`). Japes' side today is `skill_defs` and `skills/<name>` profile folders with prompt references, and processes as direct-tool skills. No plan exists for references, scripts, a sandbox or MCP per skill in a package. A design note comparing Juno's package format with `skills/<name>` would be the first step, shared with the assistant team; not 2.7.8.
