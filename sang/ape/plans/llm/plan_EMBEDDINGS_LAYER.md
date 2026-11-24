# Plan: a native embeddings layer in the SDK (target 2.7.8)

Status: plan only, approved to be written 2026-11-24 (via opus-xrepo). Nothing is built; nothing goes into 2.7.7. Evidence: japes `v277` at `14785958` (`jazzx_sdk/llm/`), eval-service at `/Users/sangit/src/eval-service` (read, not changed).

## Why

eval-service uses litellm for three things. Only the first has no home in japes:

1. **Embeddings**: `app/feedback/llm.py::embed` calls `litellm.aembedding` with a `"provider/model"` string (`FeedbackConfig.embedding_llm`, default `openai/text-embedding-ada-002`, `app/config.py:378`), `input=[text]`, reads `response.data[0]["embedding"]`, returns `(vector, model)`, and turns every error into `(None, "")`. Callers: `app/feedback/processor.py` (three typed embeddings per feedback row, via `_embed`), `app/feedback/api.py:1363` (similar-search), `app/feedback/label_crud.py:53`.
2. **Chat completions** (`acompletion`): feedback summary, moderation and actionable calls (`app/feedback/llm.py::chat`) and synthetic example generation (`app/evals/optimization/feedback.py:179`). `LLMManager` already covers these.
3. **Model listing** (`litellm.models_by_provider`, `app/evals/router.py:3404`). The model cards cover it (`model_cards.py`, `model_data.json`).

`app/ai_gateway.py` rewrites model, `api_base` and key so OpenAI and Claude calls go through the AI gateway's OpenAI-compatible endpoint (`/v1/chat/completions` and `/v1/embeddings`). japes has the matching route (`jazzx_sdk/llm/gateway/route.py`: `use_gateway`, `gateway_openai_client`, and `gateway_target()` returning `(base_url, api_key)`, added for exactly this embeddings case; its docstring still says "through LiteLLM").

Verified by grep: japes has **no** embeddings API, no embedding adapters, no embedding rows in `model_data.json`, and no embedding cost path. The only embedding-shaped code in `jazzx_sdk/` is in `fabric/guidance/store.py` and `fabric/guidance/eval_service_store.py` (a store that talks to eval-service over HTTP; it embeds nothing itself). Related notes already in the scratch repo: `status/note_gateway_settings_and_embeddings_scope.md` (the 2.7.5 scope note that produced `gateway_target`) and `plans/plan_feedback_service.md` decision F-b (semantic retrieval goes through `fabric.rag`, "not a new embedding layer"). This plan does not contradict F-b: it is a provider-level `embed` call, the thing a retrieval layer or a service would sit on, not a retrieval design.

## Interim recommendation (one line, do it now, independent of this plan)

Bump eval-service's litellm pin from `>=1.100.4,<1.101.0` to `>=1.108.0`: from 1.108 litellm allows `openai<4`, which lifts the cap that keeps eval-service on openai 2.54.0 (locked litellm 1.100.5). That removes the blocker for OpenAI without any SDK work; this plan is about removing the dependency itself.

## Scope

In: an `embed` call over OpenAI, OpenAI-compatible (including the gateway), Gemini and local (Ollama) backends; embedding price rows and model cards; cost tracking; a typed error contract; tests on production response shapes; the eval-service migration steps.

Out: retrieval, chunking, vector storage, re-ranking, similarity search (those stay in `fabric.rag` and in eval-service's pgvector tables); Voyage and Cohere (see "What eval-service configures"); Anthropic (it offers no embeddings API; an `anthropic/...` embedding model is a typed error naming that); async batch or flex embedding tiers.

## API shape

One entry point on the LLM tier, beside `LLMManager.run`:

```
await manager.embed(texts, model, *, dimensions=None, request_headers=None, ...) -> EmbeddingResult
```

- `texts: Sequence[str]` (a single string is refused, not wrapped: eval-service passes `[text]`; the batch is the primitive). Empty list returns an empty result without a call; an empty string raises `EmbeddingRejected` (providers refuse it, and a silent zero vector would be indexed).
- `model`: a bare id (`text-embedding-3-small`) or the `"provider/model"` string eval-service stores. A small `split_provider_model(spec)` in `model_identity.py` parses the litellm convention (`openai/`, `gemini/`, `ollama/`, and litellm's `vertex_ai/` as Gemini on Vertex); a provider it does not serve (`azure`, `bedrock`, `databricks`, `voyage`, `cohere`, `anthropic`) raises `EmbeddingNotSupported` naming the provider. A bare id infers its provider the way `normalize_model_name` and the chat tier already do (`text-embedding-*` is OpenAI).
- `dimensions: int | None`: sent as `dimensions` (OpenAI `text-embedding-3-*`) or `output_dimensionality` (Gemini); refused (typed) for a model whose card says it cannot shorten. eval-service's `feedback_embedding` table is a fixed `Vector(1536)` (`EMBEDDING_DIM`, `app/feedback/models.py:57`), so a 3-large or Gemini model is usable only through this option.
- `EmbeddingResult`: `vectors: list[list[float]]` in input order, `model: str` (the id as the caller named it, so eval-service's `(vector, model)` stays the same string it stores in `model_name`), `resolved_model: str` (what the provider answered), `usage: EmbeddingUsage(input_tokens, estimated: bool)`, `cost_usd: float`, `cost_is_upper_bound: bool` (the existing flag: no price row means `DEFAULT_PRICING`), `dimensions: int`.
- Ordering: vectors are re-sorted by the response's `index` and the count checked against the input; a mismatch is `EmbeddingMalformed`.
- Batching: inputs are split into provider-sized requests by a named constant per adapter (OpenAI maximum inputs and maximum tokens per request, Gemini batch limit; values read from the vendor pages when built, with provenance in the model card, not remembered here), sent with the existing bounded fan-out (`jazzx_sdk.concurrency`), and re-joined in order. A failure in one batch fails the call (no partial vectors).
- Sync users: none (every caller is async); no sync variant.

## Where it lives

`jazzx_sdk/llm/` already holds about 25 modules and a provider subpackage, so the layer is a subpackage: `jazzx_sdk/llm/embeddings/` with `types.py` (`EmbeddingResult`, `EmbeddingUsage`), `errors.py`, `service.py` (the dispatch: parse the spec, pick the adapter, batch, retry, cost), and `adapters/{openai.py, gemini.py, local.py}` behind a small `EmbeddingAdapter` protocol (`async embed_batch(inputs, model, dimensions, headers) -> RawEmbeddings`). `LLMManager.embed` is a thin method that delegates to the service so callers that already hold a manager (its provider config, its cost tracker, its gateway handling) use one object; the service is also constructible alone for a caller with no manager. `__init__` files import nothing.

## Adapters

- **OpenAI and OpenAI-compatible.** `AsyncOpenAI.embeddings.create(model=..., input=[...], dimensions=..., encoding_format="float", extra_headers=...)`. Response shape (the real SDK type, `CreateEmbeddingResponse`): `.data[i].embedding`, `.data[i].index`, `.model`, `.usage.prompt_tokens`, `.usage.total_tokens`. With the gateway route on (`use_gateway()` after `prepare_gateway_route()`), the client comes from `gateway_openai_client(...)` (same stale-provider rule as `LLMManager._provider`), the model is the bare name, and an `anthropic/` embedding model is refused rather than rewritten as eval-service's `app/ai_gateway.py` does for chat. A caller that cannot use the SDK client can ask `gateway_target()` for `(base_url, key)`; the adapter does not need it.
- **Gemini.** The `google-genai` client japes already builds in one place (`build_genai_client`, Developer API key or Vertex): `client.aio.models.embed_content(model=..., contents=[...], config=EmbedContentConfig(output_dimensionality=...))`, vectors at `.embeddings[i].values`. The Developer API does not report token usage on this call (to be confirmed against the SDK when building): usage is then an estimate from a tokenizer count call or a character heuristic, flagged `estimated=True` and priced as an upper bound, never presented as measured. Vertex reports billable characters; the adapter records what the response gives.
- **Local (Ollama).** `POST {base_url}/api/embed` through `httpx`, base URL from the existing `LocalProvider` configuration; usage from `prompt_eval_count`; cost 0 and not an upper bound (a local model costs nothing per token, as the chat tier already treats it).
- **Anthropic**: none exists; typed `EmbeddingNotSupported`.
- **Voyage and Cohere**: not built unless eval-service's stored configs use them (see below). The adapter protocol makes each about 80 lines when asked.

## What eval-service configures (checked)

Grep of `app/` finds exactly one embedding model setting: `feedback_embedding_llm` (default `openai/text-embedding-ada-002`), stored per tenant as `FeedbackConfig.embedding_llm` and seeded from `FEEDBACK_EMBEDDING_LLM`; no Voyage, Cohere or other embedding provider appears in code or config defaults. `app/feedback/models.py` says the production model is `text-embedding-3-small` at 1536 dimensions, while the code default is ada-002 (also 1536): the two disagree, and the stored `model_name` on each embedding row is what tells them apart. Because the field is free-form, a tenant could have set any litellm string. **Open question for the owner, answered before litellm is dropped:** the distinct `embedding_llm` values across the stored `__feedback_embedding` configs and the distinct `model_name` values in `feedback_embedding`. If any is not OpenAI (or the gateway), either the adapter is added or the config is migrated.

## Pricing, cost tracking and cards

- **Price rows** in `model_data.json`: embedding rows carry `input` only (USD per million input tokens) and `output: 0`; no cached or cache-creation rates. First rows: `text-embedding-3-small`, `text-embedding-3-large`, `text-embedding-ada-002` (OpenAI), `gemini-embedding-001` (Gemini). Rates, and each model's dimensions and maximum input, are read from the vendor pages at build time with the usual `provenance` block (source URL, retrieved date); none is stated from memory in this plan. Whether `pricing_from_mapping` accepts a row with no output rate is checked first; if it does not, `output: 0.0` is written explicitly.
- **Cost tracking.** `compute_cost` already prices input tokens; `embed` calls `CostTracker.record(provider, model, cost_usd, input_tokens=..., task_type="embedding")` (`task_type` exists on `CostRecord`; no new field), so `get_cost_by_model` and the budgets see embeddings. A `BudgetExceededError` is raised before the call as for chat. Overlay prices (`model_overlay_db.py`) apply unchanged because embeddings go through `get_model_pricing`.
- **Model cards.** `ModelCard` gains `kind` (`"chat"` default, `"embedding"`), `default_dimensions`, `supported_dimensions` (empty: cannot shorten) and `max_input_tokens` for an embedding row (`context_window` is reused for the input limit; `max_output_tokens` is 0). The chat paths ignore embedding cards (recommenders and selectors filter on `kind`), and an embedding id passed to `run` raises a clear error instead of a provider 400. This also lets eval-service's model listing (`models_by_provider`) read embedding models from the cards.

## Identity, headers, retries, timeouts, errors

- **Headers.** `request_headers` goes to the OpenAI-compatible adapter as per-request `extra_headers` (never on the shared client), so a gateway or proxy that attributes by caller sees them, as the Kernel client's per-request headers work. Gemini and local accept the argument and send none (their APIs have no such channel); the doc says so. A host-level headers provider that raises fails closed with the existing `RequestIdentityError`, as for the other clients.
- **Retries and timeouts.** Named constants, no literals: `EMBEDDING_ATTEMPTS`, backoff base and ceiling, and a request timeout; transient errors (`is_transient_error`: 429, 5xx, timeouts, connection resets) retry through the existing `retry_async`; a 4xx other than 429 does not. The timeout is the standard one (embeddings have no flex tier).
- **Error contract.** The call raises, never returns `None`. `EmbeddingError(RuntimeError)` with `EmbeddingNotConfigured` (no key or no route), `EmbeddingNotSupported` (provider or model has no embeddings), `EmbeddingRejected` (the provider refused the input: empty, too long, unknown model; carries the status), `EmbeddingUnavailable` (transient, after retries), `EmbeddingMalformed` (no vectors, wrong count, wrong dimensions). Messages are bounded and secret-redacted like the other tiers' served reasons. eval-service keeps its fail-silent contract by wrapping in one place: `except EmbeddingError: log; return None, ""`.

## Tests (production response shapes)

- OpenAI: build the response from the SDK's own `CreateEmbeddingResponse` JSON (`data[i].embedding`, `index`, `usage.prompt_tokens`) over `httpx.MockTransport` into a real `AsyncOpenAI`, not a stub that returns what the code expects; include out-of-order `index` values and a batch that must be split.
- Gemini: the real `EmbedContentResponse` type, with and without usage metadata (the estimated path).
- Local: the Ollama `/api/embed` JSON.
- Cost: input-only pricing, an unpriced model (upper bound), an overlay price, a budget refusal before the call.
- Errors: 429 then 200 (retried), 400 (not retried, `EmbeddingRejected`), a transport error (`EmbeddingUnavailable`), an empty `data` (`EmbeddingMalformed`), `anthropic/x` (`EmbeddingNotSupported`).
- The gateway path: route on with a fake route (the existing gateway tests' pattern), asserting the gateway client and bare model name.
- Each test must fail on a naive implementation (for instance, one that ignores `index`).
- One live smoke per provider run by hand with a typed spend figure (a few tokens); never in the suite.

## Size and ordering

About 700 lines of code (types and errors 120, service 160, OpenAI 140, Gemini 110, local 80, model-identity parsing 40, cards and cost wiring 60) and about 600 of tests, plus about 40 lines of `model_data.json` and a docs page. Three commits in one working session, in this order: (1) model cards, price rows and `split_provider_model`, with their tests; (2) types, errors, the service and the OpenAI adapter with the gateway path; (3) Gemini and local adapters, `LLMManager.embed`, docs and the CHANGELOG. Version: 2.7.8 (SDK); Plato and the clients do not change unless a Plato route is added, which this plan does not propose.

## Risks

- **Gemini usage.** No token usage on the Developer API means estimated cost; the flag and upper-bound pricing keep it honest but eval-service's reports will show estimates for that provider.
- **Vector comparability.** Vectors from different models (or dimension settings) are not comparable; eval-service's unique key includes `model_name`, but it must record `dimensions` too if it ever mixes. The SDK returns `dimensions` and does not hide a shortened vector under the base model's name.
- **ada-002 and deprecation.** The code default is the oldest model; whether the vendor retires it is checked against the vendor page when the price rows are written (the card's `deprecated` flag carries it).
- **Provider-string drift.** litellm accepts many prefixes; the SDK accepts the four it serves and fails loudly on the rest, so a tenant with an unusual stored string fails at the first call after migration. The open question above is the guard.
- **Behavior parity.** litellm reads provider keys from the environment and sends its own retries and timeouts; the SDK reads its own provider configuration. The migration checks keys and timeouts in the target environment, not only unit tests.
- **Batch limits drift.** The per-request limits are constants read from the vendor pages; a vendor change is a one-line edit plus the card provenance.

## What eval-service changes (the owner's list)

1. Now, independent: bump litellm to `>=1.108.0` (lifts the openai cap).
2. After 2.7.8 ships: `app/feedback/llm.py::embed` calls the SDK's `embed([text], model, dimensions=EMBEDDING_DIM)` and maps `EmbeddingError` to `(None, "")`, returning `(result.vectors[0], model)`; the three call sites do not change. `processor.py` can then embed its three typed texts as one batch (a saving, optional).
3. `chat` and the synthetic-example call move from `litellm.acompletion` to `LLMManager.run` (already supported, including the gateway route, so `app/ai_gateway.py`'s kwargs rewriting for chat is deleted).
4. `app/evals/router.py:3404` reads provider models from the SDK model cards instead of `litellm.models_by_provider`.
5. Remove `litellm` from `pyproject.toml`, the guarded imports, the log-level setup in `app/__init__.py`, and the model-string handling in `app/ai_gateway.py` that only existed for litellm; the openai pin then follows the SDK's.
6. Before step 2: answer the open question above (distinct stored `embedding_llm` and `model_name` values), and confirm `FEEDBACK_EMBEDDING_LLM` and the gateway variables in each environment.

## What to tell its owner

The SDK will own the embedding call, its cost and its errors from 2.7.8; until then, bumping litellm to 1.108 removes the openai cap. The migration is one wrapper function plus the three small substitutions above, and the fail-silent `(None, "")` contract stays in eval-service, in one place. Please send the list of embedding models stored in production configs and rows; anything other than OpenAI changes the adapter list. Do not change the embedding model or dimensions as part of the migration: vectors from different models are not comparable and the table is fixed at 1536.

## Decisions for the user (none blocks planning)

1. Whether Voyage or Cohere adapters are wanted before eval-service's stored configs are known (recommendation: no, wait for the list).
2. Whether `embed` also gets a Plato route (recommendation: no, the SDK call is enough for eval-service, a service the SDK already calls over HTTP elsewhere).
3. The default embedding model the SDK recommends in docs (recommendation: none named by default; callers pass one, and the cards say what is available).
