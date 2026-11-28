# adversarial review -- wt278

- when: 2026-11-28T06:32:11Z
- range: d330acc2^...HEAD (d330acc2)
- diff: 18766 lines


<<<REVIEW slice1>>>

USAGE: session=5687ab67-4849-4335-96f9-ec7368a8920e in=40 out=17033 cache_read=3031904 cache_create=160683 cost_usd=2.2326648 (fresh)

[DEFECT] jazzx_sdk/agents/interactive/agent.py:1690 :: settle-wait-eats-host-grace -- `_settle_run` adds a wait of up to `RUN_SETTLE_SECONDS` (5 s) inside a cancelled turn. It applies to `respond()` whenever `spec.stream_reasoning` is set, not only to `respond_stream`, yet neither the docstring nor `docs/AGENT_TURNS.md` says so, and no upgrade-guide line covers the new timing.
Trigger: jazzx-assistant's main profile sets `stream_reasoning: true` (`core/agent/profile/profile.yaml:9`, `builder.py:145`) and calls `agent.respond(...)` (`core/engine.py:607`). Cancel a turn while a tool ignores cancellation, for example a sync tool blocked in a worker thread. The SDK then spends the full 5 s before the host's own `finally` runs. That is the whole of the host's budget: HOST CONTRACTS, jazzx-assistant item 1 (`coordinator.py:87` `_TERMINAL_GRACE_SECONDS = 5.0`, `registry.py:326` `_CANCEL_GRACE_SECONDS = 5.0`, writer sized at 4.25 s). The client gets `persistence_failed` (`coordinator.py:426-432`), and drain's 5 s for `finally` blocks expires.
IMPORTANCE: medium -- reached by jazzx-assistant at its next bump (pinned 2.5.7) through `respond()` with `stream_reasoning`. juno's own cancel wrapper waits unbounded anyway, so it is unaffected. Both `run_streamed` sites (`agent.py:1684`, `:1774`) carry the wait, and there are no others in `jazzx_sdk`. The failure is loud on the host (`persistence_failed`), but the host cannot shorten the wait in this diff.

[DEFECT] jazzx_sdk/agents/turn.py:82 :: messages-not-validated -- `turn_messages` passes `messages` to `list()` without checking it is a list of role and content dicts. A malformed JSON input therefore fails later as an `AttributeError` or `TypeError`, not the `AuthoredValueError` that the doc says a host maps to a non-retryable failure.
Trigger: `run_turn(spec, {"messages": "hello"})` gives `['h','e','l','l','o']` to `respond`. `{"messages": {"role": "user"}}` gives `['role']`. Both fail inside the agent as a retryable-looking error, and the host retries a caller's mistake.
IMPORTANCE: medium -- `run_turn` is new public surface (`jazzx_sdk.agents.run_turn`) for hosts that run stored agents on JSON input. No host in HOST CONTRACTS calls it yet. The failure is loud, but it is classified wrong.

[DEFECT] jazzx_sdk/llm/routing.py:1 :: unaccounted-removal-RetryConfig -- `RetryConfig`, `RetryStrategy`, `RetryStrategy.get_delay` and `RetryStrategy.should_retry` are removed. Nothing in this diff or in `scripts/local/.reviews/accepted.md` accounts for them (no alias, deprecation or upgrade-guide line). The upgrade guide the CHANGELOG mentions is on `v279-fixes`, not in this tree.
Trigger: `from jazzx_sdk.llm import RetryConfig` raises `ImportError` after a bump.
IMPORTANCE: medium -- HOST CONTRACTS say no host imports them (jazzx-assistant item 4, macer item 4: "No `RetryConfig` import"). Only an unlisted importer breaks, and it breaks loudly.

[DEFECT] jazzx_sdk/llm/providers/gemini.py:1 :: unaccounted-removal-estimate_cost -- The `estimate_cost` overrides on `AnthropicProvider`, `AnthropicGatewayProvider`, `GeminiProvider` and `OpenAIProvider` are removed with no upgrade-guide line or accepted entry. The name still resolves to `BaseProvider.estimate_cost` (`llm/providers/base.py:164`), which returns `0.0`.
Trigger: `GeminiProvider().estimate_cost(usage, "gemini-2.5-pro")` returned a non-zero figure at 2.7.7 and now returns `0.0`. No exception is raised.
IMPORTANCE: medium -- no host in HOST CONTRACTS calls it (macer prices with `is_priced` and `get_model_pricing`; jazzx-assistant uses `compute_cost_from_metrics`). Any other caller gets a silent zero.

[DEFECT] jazzx_sdk/agents/service.py:1 :: unaccounted-removal-private-slots -- Ten private members are removed with no accepted entry or guide line: `AgentExecutionService._openai_provider`, `_anthropic_provider`, `_gemini_provider`, `_default_anthropic_provider`, `_make_anthropic_provider`, and `BlobStore._azure`, `_container`, `_local_dir`, `_local_path`, `_provider`.
Trigger: a test or host that sets `service._openai_provider = fake` to inject a stub now sets an attribute the service never reads, and the real provider runs.
IMPORTANCE: low -- I grepped all six host checkouts. Every `._container` / `._azure` hit is on the host's own class (jeio-poc storage, juno tests), and none reaches these members.

[DEFECT] jazzx_sdk/llm/config.py:1 :: unsigned-default-card -- Three provider default models have cards with empty `reviewed_by` and `reviewed_on`: openai `gpt-6-luna`, anthropic `claude-sonnet-5.5`, gemini `gemini-3.5-flash-lite`.
Trigger: any call that names no model runs on an unsigned card. `AGENT_PROVIDERS` in `agents/adapters/registry.py` now reads `PROVIDER_DEFAULT_MODEL` for the anthropic and gemini entries.
IMPORTANCE: medium -- every caller that relies on the provider defaults: agent runs with no model, and `run_turn` with no `default_model`.

[NOTE] docs/PROCESSES.md:48 :: waiting-query-on-poll-path -- Temporal `status` now sends a `waiting_on` query to every RUNNING workflow, up to `query_timeout` (2 s). `wait_for_process` polls `status` every 2 s by default, so with the worker down each poll costs up to about 4 s. HOST CONTRACTS ("Unknowns to confirm", polling of SDK read paths) find no host that imports `jazzx_sdk.processes`, so the host cadence is UNKNOWN.
IMPORTANCE: low -- no known host polls this path.

[NOTE] jazzx_sdk/agents/adapters/anthropic_common.py:52 :: negative-retries-returns-none -- `retry_server_errors(..., max_retries=-1)` runs `range(0)`, never calls `call()`, and returns `None`. The caller then fails on `response.usage`.
IMPORTANCE: low -- both callers (`_call_with_retry` in the native and gateway providers) use `DEFAULT_MAX_RETRIES`, and no caller passes a negative value.

CHECKED: `jazzx_sdk/agents/turn.py` `TODO(turn-placement)`: `agents/interactive` holds 31 modules plus `__init__` (the TODO says 35). It is past the 25-module guideline either way, so the deferral holds.
CHECKED: `jazzx_sdk/agents/adapters/gemini_native.py` `TODO(reasoning-delta-item-id)`: the file is a pure move with no edit, and the mismatch is visible only to a raw-event consumer that matches deltas by item id.

Checked with no finding:
- The `agents/interactive/memory.py` move: the three moved classes are re-exported from the old path.
- `plato/wiring/served_tenants.py` re-exports the SDK names.
- No host checkout imports any of the 83 old module paths. I grepped both the dotted and the `from … import` forms.

VERDICT: BLOCK
<<<REVIEW slice2>>>

USAGE: session=e4025558-34cf-4036-af45-ef7cf98d99cc in=32 out=23851 cache_read=2281658 cache_create=152060 cost_usd=2.1499596000000007 (fresh)

The review found 8 defects, so the verdict is BLOCK. Three are the unsigned default model cards, and one is the missing guide lines for caller-visible changes.

[DEFECT] jazzx_sdk/llm/config.py:34 :: unsigned-default-card -- The diff moves the gemini default to `gemini-3.5-flash-lite`, and that card has `reviewed_by=''` and `reviewed_on=''`.
Trigger: `AgentExecutionService.run(provider="gemini")` with no model, or any `LLMManager` call routed to gemini with no model. Both now run on an unreviewed card.
IMPORTANCE: medium -- reached from the `AGENT_PROVIDERS` gemini entry (`agents/adapters/registry.py:101`) and from `PROVIDER_DEFAULT_MODEL`. jaci and assistant track `plato`, so they pick it up at their next lock.

[DEFECT] jazzx_sdk/llm/config.py:33 :: unsigned-default-card -- The anthropic default `claude-sonnet-5.5` has an unsigned card (`reviewed_by=''`, `reviewed_on=''`).
Trigger: any Anthropic call that names no model, including through the registry entry at `agents/adapters/registry.py:98`.
IMPORTANCE: medium -- every host that lets the SDK pick a Claude model.

[DEFECT] jazzx_sdk/llm/config.py:32 :: unsigned-default-card -- The openai default `flex_gpt-6-luna` (card `gpt-6-luna`) has an unsigned card.
Trigger: any OpenAI or agent run that names no model, through `DEFAULT_AGENT_MODEL`.
IMPORTANCE: medium -- this is the SDK-wide default model.

[DEFECT] jazzx_sdk/llm/config.py:34 :: behavior-changes-unguided -- The diff changes things callers can see, but it carries no CHANGELOG entry or upgrade-guide line, and no such file is tracked in the tree:
- the gemini default model changes from `gemini-2.5-flash` to `gemini-3.5-flash-lite`;
- agent-run `cost_usd` is now priced per request (`metering.price_usage`, `ModelCallLedger`), so totals drop on long-context-tiered models;
- a Fireworks id with no provider is now an `AuthoredValueError` in `LLMManager._select_provider` and in the service's no-tool `run`/`run_stream`; before, it fell through to the default provider;
- `_status_code` now reads aiohttp `.status` and `google.genai` `.code`, so those errors are now retried by `is_transient_error` and classified by `classify_failure`;
- the `_UNSUPPORTED_PROVIDER` message text changed.

Trigger: any of the inputs above.
IMPORTANCE: medium -- per HOST CONTRACTS, jazzx-assistant prices summed usage itself (`core/engine.py:610-619`) and macer prices with its own table, so neither host's number moves. jaci and assistant float on `plato` and take the gemini default and the Fireworks refusal without a code change.

[DEFECT] jazzx_sdk/failures.py:150 :: page-token-field-scrubbed -- `is_secret_field` matches any trailing word in `SENSITIVE_KEY_NAMES`, and that list includes the bare `token` (`failures.py:77`). So `page_token`, `next_page_token` and `continuation_token` are treated as credentials.
Trigger: `redact_structure({"next_page_token": "abc"})` returns `[redacted]`, and `redact_secrets('{"page_token": "abc"}')` scrubs it through `_QUOTED_PAIR_RE`. Paging cursors therefore vanish from MLflow `log_dict` (`observability/backends/mlflow/tracer.py:66`) and from span inputs and outputs (`agent_hooks.py:33-45`). The ACCEPTED finding `paging-exemption-text-hyphen` says `is_secret_field` carries a paging exemption. No such exemption exists anywhere in `failures.py`, so that part of the acceptance does not hold. No test covers the allow direction: grep finds no `page_token` anywhere under `tests/`.
IMPORTANCE: medium -- the error goes the safe way (no credential leak). Cursor fields in every traced tool payload are lost silently.

[DEFECT] jazzx_sdk/evaluation/experiment/path_comparison.py:198 :: empty-path-read-unreadable -- `if not base or not cand` cannot tell steps that are missing (`None`) from a run that executed no step (every step skipped, so the path is `[]`). The docstring says only *missing* steps make a case `unreadable`.
Trigger: a baseline that ran `[a, b, c]` and a candidate whose conductor skipped every step. This is a real routing change, but it counts as `unreadable` rather than `different`, and it is left out of `shares` and `divergences`.
IMPORTANCE: medium -- reached from the experiment runner's `compare_paths` over any pipeline with conditional steps. The report is wrong but visible as an unreadable count.

[DEFECT] jazzx_sdk/agents/metering.py:99 :: downgrade-priced-on-totals -- The per-request tier fix covers `add_call` (`price_usage`) and `ModelCallLedger.on_llm_end`. `add_downgrade` still prices each attempt's cumulative `usage.model_dump()` as one request. On a flex model with a long-context tier, the standard-minus-flex surcharge is priced at the long tier while the base cost is not.
Trigger: a flex attempt served at the standard tier whose run of several requests adds up to more than the tier threshold. Family state:
- `metering.add_call`: fixed here;
- `stream_hooks.ModelCallLedger`: fixed here;
- `agent_hooks.py:242`: already per call;
- `metering.add_downgrade:99`: still open;
- `agent_hooks.py:151` (totals fallback when no per-call cost exists): open, low.
IMPORTANCE: medium -- callers are `metering.py:202`/`240` and `pipelines/steps.py:499`/`789`. It only bites if a flex-capable card has a long-context tier, which I did not confirm.

[DEFECT] jazzx_sdk/llm/embeddings/adapters/openai.py:61 :: host-client-replaced-by-gateway -- A client passed to `OpenAIEmbeddingAdapter(client=...)` has `via_gateway=False`. With the route on, `gateway_routing_stale(self)` is True, so the first `_current()` throws away the host's client and builds the SDK's own gateway client. That breaks the docstring's claim that "a client the host passes keeps the host's setting". `AgentExecutionService` guards the same case with `pinned` (`agents/adapters/registry.py:96`); this adapter has no equivalent guard.
Trigger: a host builds `EmbeddingService({"openai": OpenAIEmbeddingAdapter(client=its_gateway_client)})` with the AI Gateway route enabled. Its requests then go out on the SDK-configured virtual key.
IMPORTANCE: medium -- `LLMManager._embedding_service` never passes a client, so only a host that builds the adapter through the deep import can hit this. No host uses embeddings today per HOST CONTRACTS.

CHECKED: `jazzx_sdk/agents/turn.py` TODO(turn-placement): `agents/interactive` holds 32 modules, past the guideline of about 25. The module-count figure in the TODO (35) is slightly high, but the deferral holds.

CHECKED: `jazzx_sdk/config/backend_names.py` TODO(posture-refusal-implied-for-backends): `check_backend` is wired at every dispatch it names: blob `store.py:30`, db `store.py:177`, conversation `fabric.py:221`, guidance `fabric.py:173`, and tracer `run_tracer.py:197` and `agent_hooks.py:297`. Posture does no backend refusal, as the TODO states.

[NOTE] jazzx_sdk/config/envvars.py:119 :: inf-passes-nan-guard -- The guard rejects `nan`, but `inf` also parses as a float and passes. With a floor, the answer stays `inf`, so a value like `JAPES_..._TIMEOUT=inf` becomes an unbounded wait.
IMPORTANCE: low -- only an operator typing `inf` reaches it.

[NOTE] jazzx_sdk/agents/turn.py:84 :: messages-shape-not-checked -- `turn_messages` returns `list(turn_input["messages"])` without checking the shape. A string becomes a list of characters and a dict becomes a list of its keys; both are handed to the agent rather than refused with `AuthoredValueError` the way a missing key is.
IMPORTANCE: low -- the run then fails on its own, with a less precise error.

[NOTE] jazzx_sdk/authority/tenant_directory.py:89 :: missing-file-not-valueerror -- `directory_from_env` says a malformed directory is a `ValueError`. A `JAPES_TENANT_DIRECTORY_FILE` that points at a missing path raises `FileNotFoundError` instead, which a caller catching `ValueError` does not catch.
IMPORTANCE: low -- loud at first use.

VERDICT: BLOCK
<<<REVIEW slice3>>>

USAGE: session=b56e8e7e-0648-4cf7-924e-76abc7f564ab in=60 out=20767 cache_read=4195415 cache_create=146865 cost_usd=2.429583 (fresh)

[DEFECT] jazzx_sdk/llm/config.py:1 :: unsigned-default-card -- three provider default models have cards with empty `reviewed_by` and `reviewed_on`: openai `gpt-6-luna`, anthropic `claude-sonnet-5.5` and gemini `gemini-3.5-flash-lite`. This diff adds the `gemini-3.5-flash-lite` card itself, unsigned (model_data.json, `"reviewed_by": ""`).
Trigger: any call that names no model on the gemini provider resolves to `gemini-3.5-flash-lite` and is priced and limited by a card no person has signed. The other two defaults are in the same state.
IMPORTANCE: medium -- every default-model call on the three providers reads these cards. Host pricing (jazzx-assistant `core/engine.py:618`) uses whatever rates the card holds.

[DEFECT] jazzx_sdk/llm/providers/base.py:164 :: estimate-cost-silently-zero -- the diff deletes the `estimate_cost` overrides on `OpenAIProvider`, `AnthropicProvider`, `AnthropicGatewayProvider` and `GeminiProvider`. The public method is still there and now falls through to `BaseProvider.estimate_cost`, which returns `0.0`. There is no deprecation, no raise and no upgrade line.
Trigger: `OpenAIProvider(...).estimate_cost({"prompt_tokens": 1000, "completion_tokens": 500}, "gpt-6-luna")` returned a price before and returns `0.0` now. Removing the base method too, or making it raise, would turn that silent zero into a loud failure.
IMPORTANCE: medium -- silent wrong number. I grepped this repo and all six host checkouts: no caller. Only an external caller that has not been checked would be hit.

[DEFECT] jazzx_sdk/observability/agents_tracing.py:110 :: cache-write-input-overlap -- `extract_token_usage` subtracts only cached reads from `input_tokens`. It also reports cache writes as `cache_creation_tokens` (lines 91-101). Two siblings say writes are already inside `input_tokens`: `run_kit._split` (`run_kit.py:87-91`, "Cache writes are included in input_tokens", subtracts `written`) and the native Anthropic adapter (`anthropic_native.py:614`, input = input + read + written). This diff fixes the same overlap for Gemini reads (`gemini.py` `fresh_input`) and now prices every call from this extractor (`agent_hooks.py` `on_llm_end` `call_cost`).
Trigger: an InteractiveAgent on a Claude model through the native adapter, with a prompt-cache write and trace hooks on. The LLM span and root `cost_usd` bill the written tokens at the input rate. When `raw_usage` carries `cache_creation_input_tokens`, those tokens are billed at the cache-write rate as well.
IMPORTANCE: medium -- wrong trace `cost_usd` on every cached Anthropic agent call under `MlflowTraceHooks`. Hosts price themselves (juno `cost_hooks.py`, jazzx-assistant `engine.py:618`, macer `utils/cost.py`), so no host bill reads this number.

[DEFECT] jazzx_sdk/observability/introspection.py:244 :: kh-url-userinfo-published -- `_fabric_summary` copies `knowledge_hub_url` verbatim, yet `config_info` claims "Contains no secret values". The module's own reason for not reporting `DATABASE_URL` is that a URL can embed a password.
Trigger: a deployment sets `knowledge_hub_url="https://svc:secret@kh.internal"`. Plato's `GET /info` (`plato/api/info.py:865`, `fabric_config=fabric_config`) returns the password. Running the value through `redact_secrets`, which already scrubs URL userinfo, closes it.
IMPORTANCE: medium -- credential leak, but only when a KH URL carries userinfo. One caller (`plato/api/info.py`); whether `/info` requires authentication is UNKNOWN.

[NOTE] jazzx_sdk/llm/model_cards.py:143 :: caller-behavior-unlisted -- the diff changes these behaviors and numbers, and it contains no CHANGELOG or upgrade-guide hunk (I found no CHANGELOG in the worktree):
- Gemini `usage["input_tokens"]` now excludes cached tokens. jazzx-assistant sums `reply.usage` into `compute_cost_from_metrics` (`core/engine.py:610-619`), so its Gemini cost drops.
- Trace root `cost_usd` is now summed from per-call prices, so long-context-tier runs report less.
- `list_model_cards` now defaults to `kind="chat"`.
- Seven models newly marked deprecated drop out of `selectable_models`.
- `check_selectable` now refuses embedding models.
- `estimate_cost` now returns 0.
IMPORTANCE: medium -- jazzx-assistant's Gemini cost number changes at its next lock (pinned 2.5.7). The other hosts price themselves.

[NOTE] jazzx_sdk/llm/providers/openai.py:87 :: input-split-clamp-family -- the diff clamps Gemini's uncached input with `max(..., 0)`, as `run_kit.py:91` already does. `openai.py:87` (`prompt_tokens - cached_tokens - cache_creation_tokens`) and `agents_tracing.py:110` (`input_tokens - cached_tokens`) are still unclamped.
Trigger: a provider reporting more cached tokens than prompt tokens. No real vendor shape doing that was found.
IMPORTANCE: low -- no reachable trigger with current vendors.

[NOTE] jazzx_sdk/llm/model_data.json:789 :: nano-deprecated-unsourced -- `gpt-4.1-nano` is marked `deprecated` with no `replaced_by` and no dated lifecycle note. Every other model this diff deprecates carries both.
IMPORTANCE: low -- no code in `jazzx_sdk` or `plato` names the model. It only drops out of the picker.

VERDICT: BLOCK
<<<REVIEW slice4>>>

USAGE: session=96365ba1-14c1-4d55-995a-4a0a63d71b77 in=20 out=5994 cache_read=1137604 cache_create=125592 cost_usd=1.3522168 (fresh)

No defects found. The new files in this slice are pure renames with nothing else changed. Git shows 0 lines changed for `document_reference.py` → `documents/reference.py`, `guidelines.py` → `guidance/guidelines.py` and `job_references.py` → `jtbd/job_references.py`. The deleted modules are all present under `pack/documents/`, `pack/guidance/` and `pack/jtbd/`.

Checks behind that:
- **Old import paths in this repo:** nothing in `jazzx_sdk`, `plato/`, `tests/` or the TOML, cfg and YAML config still imports any of the 15 old `jazzx_sdk.pack.*` paths. The only matches are `pack.document_registry` attribute reads, which are unaffected.
- **Hosts:** jaci (the only plato-tracking host with `pack` imports) imports none of the old paths.
- **Public surface:** these removals belong to slice 1's list, and this slice shows no removal outside it.
- **Placement:** each moved file now sits in the subpackage that owns its subject.

[NOTE] jazzx_sdk/pack/jtbd/importer.py:1 :: scratch-scripts-old-paths -- local scripts outside the repo still import the removed paths, so they fail with `ModuleNotFoundError` the next time they run against this head.
Trigger: running `/Users/sangit/src/.scratch/sang/ape/local/acra/e2e/acra_e2e_packs.py:24` (`jazzx_sdk.pack.jtbd_import`), `local/acra/regen/acra_bundle.py:255` (`jazzx_sdk.pack.jtbdset_export`), `local/build_document_registry.py:28` and `local/acra/documents/acra_full_package_split.py:40` (`jazzx_sdk.pack.document_registry`), or `local/acra/documents/acra_taxonomy_report.py:25` (`jazzx_sdk.pack.document_reference`).
IMPORTANCE: low -- only the user's local scratch tooling (5 files) is affected. No host and nothing shipped is: jaci, the other hosts and this repo's code have no imports of these paths.

VERDICT: PASS
<<<REVIEW slice5>>>

USAGE: session=7b2f39a9-c585-436e-a7fc-c8a8a4e05625 in=38 out=13003 cache_read=2657873 cache_create=146187 cost_usd=1.9612826000000003 (fresh)

Moved modules are pure renames and nothing imports the old paths, so the review centers on the three new prose files. Two defects there, plus the three unsigned default model cards that must be reported.

[DEFECT] jazzx_sdk/pipelines/document/prose_vocabulary.py:430 :: proposal-id-spelling-dependent -- the proposal id is the lowest id among the spellings seen in this run, so the same candidate can get a different id in another run, and a store will not recognize a ruling already made on it.
Trigger: run 1 reads only `Accrued expenses` and files `prop_A`; a reviewer rejects it. Run 2 reads `Accrued expenses` and `accrued_expenses`; if `proposal_id_for("concept", "accrued_expenses", ...)` sorts below `prop_A`, the group is filed under that new id and the rejected candidate comes back as pending. The docstring of `propose_step` says this cannot happen ("a candidate somebody already ruled on does not come back"), and nothing enforces it. The same happens when the model fills `source` on a concept on one run and leaves it empty on another, because `source` is part of both the shape and the id.
IMPORTANCE: medium -- reached on every `propose_step` run with a `ProposalStore`. The run is wired through `build_prose_vocabulary_components`, the `PIPELINE_REGISTRY["prose_to_vocabulary"]` entry and `docs/PROSE_TO_VOCABULARY.md`. Grep finds no other in-repo caller of `run_prose_vocabulary`, and no host in HOST CONTRACTS imports the prose modules. The duplicate shows up in the review queue rather than failing silently.

[DEFECT] jazzx_sdk/pipelines/document/prose_vocabulary.py:358 :: omitted-kind-reads-conflicting -- `concept_kind` is always compared, but a model that leaves out `is_property` produces `"class"` (`_Draft.is_property` defaults to False). A known property concept then comes out `conflicting`, even though the docstring says "an empty claim is no claim".
Trigger: the vocabulary has `Concept(name="interest_rate", kind="property")`. The model returns `{"kind": "concept", "name": "interest_rate"}` with no `is_property`. Categorize marks it CONFLICTING, so it is filed and not reported as matched, and the guard skips it even when `file_matched=False`.
IMPORTANCE: medium -- reached on every LLM-extracted concept that names a known property without restating the flag. Only `LLMConceptExtractor` (`prose_extractor.py`) produces these candidates. The spurious conflict goes into the review queue, so it is visible.

[DEFECT] jazzx_sdk/llm/config.py:32 :: unsigned-default-card -- three provider default models have empty `reviewed_by` and `reviewed_on`: openai `gpt-6-luna` (line 32), anthropic `claude-sonnet-5.5` (line 33) and gemini `gemini-3.5-flash-lite` (line 34).
Trigger: `LLMConceptExtractor` calls `llm.run(model=None, task_type="extraction")`, which resolves to these provider defaults unless the caller or the task routing names a model.
IMPORTANCE: medium -- every SDK LLM call that leaves the model unset goes through these cards, including the new prose extraction. jazzx-assistant prices through `compute_cost_from_metrics` against these cards (HOST CONTRACTS, jazzx-assistant item 3).

[NOTE] jazzx_sdk/pipelines/document/prose_vocabulary.py:223 :: report-docstring-overclaims -- `ProseReport` says it lists "what a run read but did not file as a proposal", but some entries are filed. A `matched` entry is filed when `file_matched=True`, and an `ungrounded` entry is filed with a capped confidence (its own field comment says so). An ungrounded candidate that later falls below the floor is listed under both `ungrounded` and `below_floor`.
IMPORTANCE: low -- this is wording on the report. The counts in `_log_metrics` read these same lists, so the metrics are not wrong.

[NOTE] jazzx_sdk/pipelines/document/prose_vocabulary.py:443 :: label-match-files-under-label -- when a concept matches a known concept by label and conflicts with it, the proposal is built from `best.name` (the label as spelled), not from `matched_to`. With decide and merge turned on, merging it would add a second concept rather than revise the known one.
IMPORTANCE: low -- this needs both `with_decide` and `with_merge`, which are off by default, plus an accepted ruling.

VERDICT: BLOCK
<<<REVIEW slice6>>>

USAGE: session=df018caa-b869-4a87-94c1-3c77d4002c8e in=26 out=14187 cache_read=1722443 cache_create=139483 cost_usd=1.7441966 (fresh)

[DEFECT] jazzx_sdk/llm/config.py:32 :: unsigned-default-card -- the provider default models `gpt-6-luna` (openai, line 32), `claude-sonnet-5.5` (anthropic, line 33) and `gemini-3.5-flash-lite` (gemini, line 34) have cards with empty `reviewed_by` and `reviewed_on`.
Trigger: any caller that resolves a provider default without naming a model gets prices and limits that nobody has signed off.
IMPORTANCE: medium -- the defaults apply wherever `resolve_model()` runs with no model, including `reasoning_agent` in the authoring service. jazzx-assistant prices summed usage through `compute_cost_from_metrics` (HOST CONTRACTS, jazzx-assistant item 3, `core/engine.py:610-619`), so a wrong rate gives it a wrong `cost_usd` without any error. This was reported from the UNSIGNED DEFAULT CARDS list; this diff does not change the defaults.

[DEFECT] jazzx_sdk/pipelines/steps.py:532 :: caller-behavior-changes-unlisted -- this diff changes several things callers see, and it carries no CHANGELOG or upgrade-guide line for any of them (no tracked upgrade guide exists under `docs/`).
Trigger, one per change:
- `record["cost_usd"]` of a reasoned assessment is now priced request by request (`price_usage`) instead of once on summed usage. On a long-context-tiered model with several requests, the number goes down.
- Temporal `status` used to say `RUNNING` and can now say `SUSPENDED`, with `waiting_on` and `deadline` in `detail`. It also adds a waiting query of up to 2 s (`QUERY_TIMEOUT_SECONDS`) to every status call on a running workflow.
- Conductor `status` and `cancel` used to let any exception other than `PermissionError` out. They now return `error=REQUEST_REFUSED_DETAIL`.
- Conductor `signal` on an unknown run used to answer `no process X` and now answers `no running process X`.
- Flowable `signal` on an ended instance now answers `no running process X` instead of `nothing ... is waiting`.
IMPORTANCE: medium -- I checked the HOST CONTRACTS: no host imports `jazzx_sdk.processes` ("Unknowns", polling bullet), and none reads the reasoned-assessment record. Inside this repo, `plato/jobs.py:124` (`resume_finished_processes`) calls Temporal `status` once per suspended run, one run after another. Every waiting run now pays the query, up to 2 s each when the worker is down. The job's schedule, and so the poll cadence, is UNKNOWN. `wait_for_process` polls every 2 s by default (`DEFAULT_WAIT_POLL_SECONDS`).

[NOTE] jazzx_sdk/processes/temporal.py:456 :: parent-unreadable-fails-history -- `_parent_instance` says it answers `None` when the parent cannot be read, but it only catches `RPCError`.
Trigger: a `ConnectionError` or `asyncio.TimeoutError` while describing the parent goes to the outer handler in `history`, so the whole history comes back as an error instead of with `parent_instance_id=None`.
IMPORTANCE: low -- this needs a child workflow plus a connection or timeout failure on the second describe call. The caller sees an error result, not wrong data. The reach is `plato/api/processes.py:152` (the history route) only.

[NOTE] jazzx_sdk/processes/wait.py:17 :: flowable-catch-overstated -- the module docstring says the conductor and Flowable launchers "catch broadly so a call never raises", but Flowable catches only `_ENGINE_ERRORS` (`httpx.HTTPError`, `ValueError`, `LookupError`).
Trigger: a `TypeError` from an engine row of an unexpected type escapes Flowable `status` and is raised out of `wait_for_process`; it does not count as a failed poll.
IMPORTANCE: low -- the claim holds for conductor (`except Exception`). For Flowable the failure is loud, and the reach is one caller of `wait_for_process`.

[NOTE] jazzx_sdk/server/authoring/assistant.py:36 :: tool-count-docstring-stale -- the docstring calls `tools_for(tenant_id)` "the five `authoring_tools`", but `TOOL_NAMES` and `_SKILL_DESCRIPTIONS` hold nine.
Trigger: a host that writes `tools_for` from this docstring supplies five tools, and four skills in the manifest have no tool behind them.
IMPORTANCE: low -- the shipped caller passes `authoring_tools(...)`, which builds them all. Only a host's own `tools_for` is affected.

CHECKED: jazzx_sdk/processes/temporal.py `TODO(last-run-walk-unbounded-latency)` holds. Run ids in a chain are unique, so the walk cannot loop. A last run that is still running has no close event, so the walk ends there. The cost is exactly what the TODO says: one close-event read per run, with no overall deadline.

ACCEPTED: jazzx_sdk/processes/temporal.py :: handler-memory-per-type

VERDICT: BLOCK
<<<REVIEW slice7>>>

USAGE: session=b16c0178-c414-49e9-b6f9-aab031c2db56 in=24 out=10341 cache_read=981270 cache_create=83844 cost_usd=1.073922 (fresh)

Done: one defect, three notes. Bash diffing against `HEAD^` was denied, so I reviewed the new files as written rather than diffing them against the paths they replace.

[DEFECT] jazzx_sdk/server/plumbing/web.py:43 :: api-404-only-for-get -- the docstring says an unmatched `{api_prefix}/*` request gets a JSON 404, but only GET and HEAD do; any other method gets a 405.
Trigger: `create_app` with `static_dir` set (`app.py:458` passes `api_prefix=prefix`), then `POST /api/v1/typo`. The `/` mount catches it, and Starlette's `StaticFiles.get_response` raises a 405 for anything other than GET or HEAD. `_SpaStaticFiles` re-raises every status that is not 404, so the caller gets "Method Not Allowed" for a path that does not exist, not the JSON 404 the guard promises.
IMPORTANCE: low -- it fails loudly, and the 405 at least is not the SPA shell. Reached only by deployments that set `ServerSettings.static_dir`. No host in HOST CONTRACTS imports `server.web` or `server.plumbing.web`.

PUBLIC SURFACE: the module moves (`server.governed_http`, `settings_api`, `security_headers`, `prefix`, `sse`, `web`, `uploads`, `whoami`, `trace_routes`, `run_routes`, `rule_fix_api`, `expert_api` to `server/plumbing/`, `server/routes/`, `server/tenancy/`) belong to slice 1's removals list. This slice shows no removal beyond those, and nothing in the worktree still imports the old paths (checked with grep).

[NOTE] jazzx_sdk/server/plumbing/prefix.py:36 :: root-prefix-reads-as-default -- setting `API_V1_PREFIX="/"` (meaning: mount at root) strips to `""`, which falls back to `/api/v1`, so a root mount can't be configured and nothing says so. The docstring says "the configured prefix".
IMPORTANCE: low -- the only caller is a deployment that sets `API_V1_PREFIX=/` (Plato `__main__` and the routers read `api_prefix()`); the routes still come up, just at `/api/v1`.

[NOTE] jazzx_sdk/server/plumbing/sse.py:21 :: splitlines-wider-than-sse -- `str.splitlines()` also splits on `\x0b`, `\x0c`, `\x1c`-`\x1e`, `\x85`, `\u2028` and `\u2029`, and drops a trailing `\n`. SSE terminators are only CR, LF and CRLF, so a client rebuilds such data with `\n` in their place.
Today's callers (`policy_extract_api.py:853-860`) frame ASCII-escaped `json.dumps` output, so this is unreachable until someone frames raw text.
IMPORTANCE: low -- no shipped caller passes non-ASCII or raw text to `frame`.

[NOTE] jazzx_sdk/server/plumbing/gates.py:29 :: read-gate-posture-frozen -- `read_gate` computes `withholding(...)` once, when the router is built, while `write_gate` evaluates it on every call. A posture change at runtime (`EnvFileSettingsStore.write` mutates `os.environ`) moves the write gate but not the read gate. `expert_api.py:93` (`enforcing`) freezes it the same way, so this may be intended, but neither docstring says the read posture is fixed at mount.
IMPORTANCE: low -- reached only when a PATCH to the settings route changes the strict posture without a restart.

VERDICT: BLOCK