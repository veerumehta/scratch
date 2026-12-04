### jazzx_sdk/agents/interactive/agent.py:67 (AdityaPoddar2410)
**High: the settle wait runs inside a host's own cancellation window.**

`_settle_run` is also awaited in the `finally` of the reasoning-delta stream that `respond()` uses on the agentic path (line 1690), not only in `respond_stream`. On cancellation it blocks up to `RUN_SETTLE_SECONDS` (5 s) for a tool that ignores cancellation (anything in a worker thread) before the host's own `finally` blocks run.

jazzx-assistant drains by cancelling in-flight turns and giving their `finally` blocks 5 s to persist the terminal `interrupted` outcome to Knowledge Hub. With a stuck tool, this wait consumes that whole window and the record is left `pending`, which is exactly what the grace window exists to prevent.

Suggest: make the budget a setting (env var, 5 s default) or a constructor argument on `InteractiveAgent` so a host can set it below its own grace, and say in the `respond_stream` docstring and `docs/AGENT_TURNS.md` that the wait applies to `respond()` too.

### jazzx_sdk/failures.py:150 (AdityaPoddar2410)
**High: every field ending in `token` is scrubbed, including paging tokens.**

The suffix rule plus `token` in `SENSITIVE_KEY_NAMES` makes `continuation_token`, `page_token`, `next_token` and `cancel_token` all read as credentials (checked on this commit: `redact_secrets('{"continuation_token": "abc123"}')` → `[redacted]`). Through `scrub_for_span` / `scrub_attributes` / `redact_structure` that now removes them from tool-span outputs, run params, `log_dict` artifacts and span I/O, so a paging bug can no longer be reproduced from a trace.

Suggest: match the generic words (`token`, `secret`, `credential`) on the whole name only and keep the suffix rule for the compound names (`access_token`, `api_key`, `x-api-key`), or allowlist the paging names; add a test that `continuation_token` survives `scrub_for_span`.

### jazzx_sdk/llm/providers/openai.py:460 (AdityaPoddar2410)
**High: `estimate_cost` removed from four providers; the base class now silently answers `0.0`.**

This method (and the same one on `anthropic.py`, `anthropic_gateway.py`, `gemini.py`) is public on `BaseProvider`, and `BaseProvider.estimate_cost` is a concrete default that returns `0.0`. Nothing in the repo calls it, so the suite cannot notice, but any host that does now gets `0.0` with no warning, no deprecation and no release note. A spend report built on it would never trip a budget.

Suggest: keep the four implementations (each delegates to `compute_cost`), or make the base method raise / emit a `DeprecationWarning` naming `jazzx_sdk.llm.cost.compute_cost`, and list the removal in the release notes.

### docs/ARCHITECTURE.md:203 (AdityaPoddar2410)
**Medium: 83 modules moved without aliases, and the rule was edited to exempt this release.**

The repo's rule is a delegating alias for one minor version. I could verify the claim that other repositories' import paths stay put only for jazzx-assistant (118/118 modules import against this commit, 2,182 unit tests pass) and macer (nothing it imports moved). eval-service, kernel and anything else outside my workspace are unverified.

Suggest before merge: grep those consumers for the old paths (at least `jazzx_sdk.server.{governed_http,prefix,sse,gates,settings_api,eval_api,feedback_api}`, `jazzx_sdk.pack.{catalog*,lint*,rule_*,document_*,guidelines*,jtbd_*,correction*}`, `jazzx_sdk.evaluation.{experiments,experiments_db}`, `jazzx_sdk.agents.{anthropic_*,gemini_*,openai_provider}`, `jazzx_sdk.{backend_names,introspection,tenant_directory}`), or ship thin alias modules for one release as the rule says.

### jazzx_sdk/llm/__init__.py:56 (AdityaPoddar2410)
**Medium: `RetryConfig` / `RetryStrategy` dropped from the public export with no deprecation period.**

The previous `routing.py` docstring explicitly kept them as "exported public API a downstream consumer may already import even with zero in-repo callers". No consumer in my workspace imports them, but the same unverified-consumer caveat as the module moves applies.

Suggest: a release-note entry at minimum, or a one-release alias that raises `DeprecationWarning`.

### jazzx_sdk/llm/manager.py:336 (AdityaPoddar2410)
**Medium: a Fireworks id with no provider is now refused instead of routed to the default provider.**

This reverses the behaviour the replaced test in `tests/llm/test_fireworks_provider_inference.py` pinned (the same applies to `run_stream` and to the no-tool `AgentExecutionService.run` via `_routed_provider`). The new behaviour is the right one, but it is a hard break for a host that relied on the old routing, and the PR description does not mention it.

Suggest: release-note it under "Agent providers", and have the message point at `provider="openai"` for the agents path.

### jazzx_sdk/agents/service.py:63 (AdityaPoddar2410)
**Medium: the private provider slots are gone; test doubles that set them now inject nothing.**

`_openai_provider`, `_anthropic_provider`, `_gemini_provider` and `_make_anthropic_provider` no longer exist. A host test that assigned one of them to inject a fake now sets an unused attribute and the real provider is built on first use, with no error.

Suggest: note it in the release notes and point at the new injection seams (`openai_client=`, or `AGENT_PROVIDERS.register`), since hosts' tests will need the same change `tests/agents/test_service_openai_client.py` made.

### jazzx_sdk/llm/config.py:34 (AdityaPoddar2410)
**Medium: the Gemini default now points at a card nobody has reviewed.**

The `gemini-3.5-flash-lite` row in `model_data.json` has `reviewed_by: ""` and its note says "Not reviewed by a human yet" and that thinking "defaults to minimal, no off value". Every default-provider Gemini call changes model, price and latency characteristics on the strength of a script read. "No price changed" is true of existing rows, not of the default's effective rate.

Suggest: a human sign-off on the two new Gemini rows before merge, or keep the default on a reviewed card until then.

### jazzx_sdk/agents/interactive/memory.py:40 (AdityaPoddar2410)
**Medium: this `noqa` re-export is the only thing keeping the old import path alive.**

Moving `ConversationStore` and the two placements under `fabric.conversations` is the right tier, and the re-export keeps `from jazzx_sdk.agents.interactive.memory import ConversationStore` working. Nothing says this is a deliberate compatibility path, so a later lint cleanup could remove it.

Suggest: a one-line comment naming it as the kept path, and a test that the three names import from both locations (`tests/fabric/test_conversation_store_tier.py` covers the tier, not the old path).

### jazzx_sdk/agents/interactive/stream_hooks.py:150 (AdityaPoddar2410)
**Medium: `usage()` now prices only what `on_llm_end` saw; totals-based callers silently diverge.**

`usage()["cost_usd"]` comes from `_cost_by_model`, which only this hook fills. Code that seeded `_by_model` directly (as the old `test_fireworks_cost.py` did) now reports zero cost, and a host that prices the returned totals itself (jazzx-assistant does, with `compute_cost_from_metrics`) will now disagree with japes on tiered models for multi-request turns, since its figure is the summed-prompt upper bound.

Suggest: a release-note line that `cost_usd` is now per request and that pricing the totals is an upper bound, so hosts know which number they are looking at.

### jazzx_sdk/processes/temporal.py:294 (AdityaPoddar2410)
**Medium: every status poll of a running workflow now pays an extra query RPC, up to `query_timeout`.**

With the worker down, or a workflow type that never implemented `waiting_on`, each `status()` waits the full 2 s before answering `running`. `wait_for_process` polls every 2 s by default, so a wait on a workflow whose worker is restarting takes twice as long per poll, and `history()` calls `status()` first so it pays the same. `_last_run` has no overall deadline either (the TODO above acknowledges it).

Suggest: remember per workflow type that the query is unknown (the `WorkflowQueryFailedError` answer) and skip it from then on, or gate the query behind a launcher flag; and give `_last_run` the deadline the TODO asks for.

### jazzx_sdk/agents/adapters/anthropic_gateway.py:515 (AdityaPoddar2410)
**Medium: the per-request `input_tokens` can go negative and is priced as such.**

`prompt_tokens - read - written` assumes the gateway's `prompt_tokens` includes both cache buckets (true for LiteLLM's Anthropic translation). The same subtraction already fed the trace totals, but it now also feeds `price_buckets`, where a negative request bucket produces a negative cost; the `rest` clamp in `metering.py` only covers the remainder, not the requests.

Suggest: `max(..., 0)` on this bucket, as `run_kit._split` already does on the Agents SDK path.

