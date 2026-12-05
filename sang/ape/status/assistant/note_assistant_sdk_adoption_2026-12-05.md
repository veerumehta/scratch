# jazzx-assistant: where it can adopt more of the SDK (2026-12-05)

Survey of jazzx-assistant `main` (edf60fd, pins japes 809b50b6, the 2.7.0 adoption) against japes `v283`. Read-only; rows marked inferred were not read to the end.

## Adopt now, no SDK change (the consumer's work, small each)
- `clients/eval_service.py` (httpx, forwards only `x-security-context`): use `clients/eval_service_client.py` `EvalServiceClient` (has `request_headers_provider`, `find_similar`) and `evaluation/feedback/render.py` (`clamp_top_n`, `render_feedback_block`).
- `clients/assistant/reader.py:165-205` manual retry loop: `jazzx_sdk.concurrency.retry_async` (their writer already uses it).
- `clients/kernel.py:84-92` per-call `x-security-context`: `ClientLayer.kernel` / `KernelClient(request_headers=)`. A read-only `get_agent_by_name` on `KernelClient` is inferred, not confirmed.
- `clients/app_config.py`: `fabric/global_config/store.py` `GlobalConfigStore` (absent vs unreachable).
- No outbound `traceparent` from any client: one shared headers provider with trace context (2.8.3 adds outbound trace context in the SDK).
- First step: repin from 809b50b6 to v2.8.2 or later (provider/model chat specs, gateway fixes, `canceled` state).

## SDK additions
- In 2.8.3 (owner approved 2026-12-05): (A) adoption doc section on one `request_headers_provider` for every client, plus the static-feedback template text as a public constant next to `render_feedback_block`; (B) a typed Knowledge Hub write error (`.status`, `.transient`) from `strict()` on every write path, after verifying what `strict()` surfaces today (their conversation store retries every write because "the client erases HTTP status").
- QUEUED for 2.8.4 (owner: "queue 3 and 4"):
  3. A generic bounded event sink for websocket hosts: drops ephemeral frames and keeps durable ones for slow readers ("the answer always wins"), with drain. Their `ingress/ws/sink.py` (311 lines) is the shape to generalize; the SDK has no equivalent (`channels/websocket.py` is an outbound notification channel).
  4. Admission and drain on `SessionReaper` (`agents/interactive/session.py`): `max_sessions` and `drain(timeout)`, so a host can drop its own session registry (`ingress/ws/session/registry.py`).
- Later, only if a second consumer wants it: a local-directory read, list and grep tool pack in `tools/` (cancellation-safe, POSIX extended regex, subprocess timeout with a reap step).
- Not worth taking: their custom `BaseSettings` (service-specific); their MLflow turn tracing (they correlate by tag; they do not call `attach_incoming_trace_context`).
