# adversarial review -- wt278

- when: 2026-11-28T06:46:56Z
- range: d330acc2^...HEAD (d330acc2)
- diff: 18766 lines


<<<REVIEW slice1>>>

USAGE: session=b0b173e5-6a7e-4468-b578-164d809fa7fe in=12 out=12770 cache_read=726279 cache_create=134163 cost_usd=1.4740077999999999 (fresh)

Review done. I could check only part of the diff: Bash was denied, and the CHANGELOG isn't in this worktree, so the removal findings come from searching only the files that are present.

[DEFECT] jazzx_sdk/agents/interactive/agent.py:1688 :: settle-wait-in-cancel-path -- `_settle_run` now waits up to `RUN_SETTLE_SECONDS` (5 s) in the `finally` of `_run_streamed_once`, which sits on the non-streaming agentic `respond` path, not only in `respond_stream`.
Trigger: jazzx-assistant builds an `InteractiveAgent` (`core/agent/builder.py:25`). When it cancels a turn whose tool ignores cancellation, the SDK spends the whole 5 s grace before the host's own store write can run. The host contract allows 5 s for that write and its retry (HOST CONTRACTS, jazzx-assistant §1: `coordinator.py:87`, `registry.py:326`, `writer.py:27-28`; "Changes that would break a host", first bullet). `AGENT_TURNS.md` documents the wait only for streaming, and no guide line covers `respond`.
IMPORTANCE: medium -- jazzx-assistant (pinned 2.5.7) gets `persistence_failed` (`coordinator.py:426-432`) once it bumps. juno's stop gathers with no timeout, so it is unaffected. For assistant the cancellation path is UNKNOWN.

[DEFECT] jazzx_sdk/agents/adapters/anthropic_gateway.py:512 :: gateway-input-no-floor -- `AnthropicGatewayAgentProvider.run` computes `prompt_tokens - read - written` for both `trace.tokens_input` and `record_request` with no floor. The Gemini provider in the same family clamps with `max(..., 0)`, and the gateway path does not.
Trigger: a LiteLLM usage whose `prompt_tokens` leaves out cache writes produces negative input tokens. That negative count goes into `price_buckets`, and a negative per-request cost comes out of `compute_cost`.
IMPORTANCE: medium -- this is every Claude agent run on the gateway route. The cost comes out lower than actual and nothing flags it.

[DEFECT] jazzx_sdk/agents/base.py:232 :: per-request-cost-unguided -- `record_cost` now prices each noted request separately (`price_buckets`) instead of pricing the totals once. That changes `trace.cost_usd` for any tiered model on a turn with several requests, and no CHANGELOG or upgrade-guide line names the change.
Trigger: a multi-request tool loop on a long-context-tiered model now returns a lower `AgentResult.trace.cost_usd`.
IMPORTANCE: medium -- callers of `AgentExecutionService` see the new number (jaci imports `agents.service` 13 times). jazzx-assistant prices summed usage itself (`core/engine.py:618`), so it is unaffected.

[DEFECT] jazzx_sdk/pack/ :: unaccounted-module-moves-pack -- 41 `pack/*` modules (catalog, corrections, documents, guidance, jtbd, lint, rules) moved with no alias at the old path. `ARCHITECTURE.md` says "each move's release note lists the new path", but no such note is in the diff.
Trigger: `from jazzx_sdk.pack.lint import lint_pack` raises `ImportError`.
IMPORTANCE: medium -- the failure is a loud `ImportError`. jaci (20 `pack` imports) is already locked at 2.7.8, and the other hosts don't import these paths.

[DEFECT] jazzx_sdk/server/ :: unaccounted-module-moves-server -- 24 `server/*` modules moved to `plumbing/`, `routes/`, `authoring/` and `tenancy/` with no alias and no release note listing them.
Trigger: `import jazzx_sdk.server.prefix` fails.
IMPORTANCE: medium -- loud. No host in the contracts imports these.

[DEFECT] jazzx_sdk/agents/ :: unaccounted-module-moves-agents -- the 8 provider and model modules moved to `agents/adapters/` with no alias and no release note listing them.
Trigger: `from jazzx_sdk.agents.anthropic_provider import AnthropicProvider` fails.
IMPORTANCE: medium -- the deep imports of jeio-poc and macer (`definition_store`, `service`, `fireworks`, `models`) did not move.

[DEFECT] jazzx_sdk/evaluation/ :: unaccounted-module-moves-evaluation -- 7 modules moved to `evaluation/experiment/` with no alias and no release note.
IMPORTANCE: medium -- jaci has about 14 `evaluation*` imports and is locked at 2.7.8.

[DEFECT] jazzx_sdk/ :: unaccounted-module-moves-root -- `backend_names`, `introspection` and `tenant_directory` left the package root with no alias and no release note.
IMPORTANCE: medium -- loud. None of the contracted hosts import these.

[DEFECT] jazzx_sdk/llm/routing.py :: unaccounted-removal-RetryConfig -- `RetryConfig` was removed with no alias, guide line or `accepted.md` entry.
IMPORTANCE: medium -- loud. No host passes it (HOST CONTRACTS §4: jazzx-assistant, macer).

[DEFECT] jazzx_sdk/llm/routing.py :: unaccounted-removal-RetryStrategy -- `RetryStrategy`, including `get_delay` and `should_retry`, was removed with nothing to account for it.
IMPORTANCE: medium -- same as `RetryConfig`.

[DEFECT] jazzx_sdk/llm/providers/ :: unaccounted-removal-estimate_cost -- `estimate_cost` was removed from the `AnthropicProvider`, `AnthropicGatewayProvider`, `GeminiProvider` and `OpenAIProvider` LLM providers with nothing to account for it.
IMPORTANCE: medium -- loud `AttributeError`. No host in the contracts calls it.

[DEFECT] jazzx_sdk/agents/service.py :: unaccounted-removal-service-provider-attrs -- `AgentExecutionService._anthropic_provider`, `_openai_provider`, `_gemini_provider`, `_default_anthropic_provider` and `_make_anthropic_provider` were replaced by the registry with nothing to account for them.
IMPORTANCE: low -- these are private members, and no contracted host reaches them.

[DEFECT] jazzx_sdk/fabric/blob/store.py :: unaccounted-removal-blobstore-private -- `BlobStore._azure`, `_container`, `_local_dir`, `_local_path` and `_provider` were removed with nothing to account for them.
IMPORTANCE: low -- private. Only test code could reach them.

[DEFECT] jazzx_sdk/llm/config.py :: unsigned-default-card -- the openai default `gpt-6-luna` has an unsigned card (empty `reviewed_by` and `reviewed_on`).
IMPORTANCE: low -- the default itself works. The card's review fields are empty.

[DEFECT] jazzx_sdk/llm/config.py :: unsigned-default-card-anthropic -- the anthropic default `claude-sonnet-5.5` has an unsigned card.
IMPORTANCE: low -- the default itself works. The card's review fields are empty.

[DEFECT] jazzx_sdk/llm/config.py :: unsigned-default-card-gemini -- the gemini default `gemini-3.5-flash-lite` has an unsigned card.
IMPORTANCE: low -- the default itself works. The card's review fields are empty.

[NOTE] jazzx_sdk/agents/adapters/anthropic_common.py:52 :: negative-retries-returns-none -- `retry_server_errors(max_retries=-1)` never enters the loop and returns `None` instead of calling once.
IMPORTANCE: low -- every caller uses the default of 3.

[NOTE] jazzx_sdk/agents/interactive/memory.py :: reexport-test-unverified -- the MOVED report keeps the 18 names importable from the old path. I could not confirm that a test imports them from both locations.
IMPORTANCE: low -- this one depends on that test existing, which I couldn't check.

VERDICT: BLOCK
<<<REVIEW slice2>>>

USAGE: session=6b8c9f42-363b-4779-b761-32979b7f6e3b in=54 out=30391 cache_read=4286682 cache_create=167376 cost_usd=2.8043804000000003 (fresh)

Eight blocking findings in this slice, plus three notes.

[DEFECT] jazzx_sdk/agents/metering.py:99 :: downgrade-credit-priced-whole-run -- `add_downgrade` still prices each attempt's totals as one request, at both the standard and the flex rate. It is the last open site of the per-request pricing fix that `add_call` and `ModelCallLedger` got.
Trigger: a `flex_` model with a `long_context` row (18 such rows in `jazzx_sdk/llm/model_data.json`) falls back to standard during a run of several requests. The requests add up past the tier threshold, so the downgrade credit added to `held.cost_usd` is figured at long-context rates although no single request reached them. The inputs are whole-run usages: `token_usage(...)` at `jazzx_sdk/agents/adapters/openai_provider.py:297` and `:377`, and at `jazzx_sdk/agents/reasoning/agent.py:176`. `price_usage(usage, standard) - price_usage(usage, model)` is the matching fix.
IMPORTANCE: medium -- silent wrong `cost_usd`. It reaches `agents/base.py:240`, `metering.py:233` and `pipelines/steps.py:488`, but only when a downgraded attempt on a tiered flex model ran long.

[DEFECT] jazzx_sdk/agents/interactive/memory.py:40 :: reexport-unguarded -- `ConversationStore`, `InProcessConversationStore` and `LocalFileConversationStore` stay importable from `agents.interactive.memory` only through a `# noqa: F401` re-export. No test imports them from both paths.
Trigger: a lint cleanup drops the re-export. Only `tests/test_session_seam.py:11` imports `InProcessConversationStore` from the old path. No test imports `jazzx_sdk.fabric.conversations` at all, and nothing covers `ConversationStore` or `LocalFileConversationStore` at the old path.
IMPORTANCE: medium -- jaci (10 imports) and juno (2) use `agents.interactive` per HOST CONTRACTS §jaci 6 and §juno 6. Whether they import these three names is UNKNOWN.

[DEFECT] jazzx_sdk/llm/config.py:34 :: gemini-default-unguided -- the Gemini default model changes from `gemini-2.5-flash` to `gemini-3.5-flash-lite` with no CHANGELOG or upgrade-guide line. Neither the diff nor any `.md` in the tree mentions it.
Trigger: `AgentExecutionService.run(provider="gemini")` with no model takes the new default through `jazzx_sdk/agents/adapters/registry.py:101`. So does any `PROVIDER_DEFAULT_MODEL["gemini"]` reader. The model and the per-token price change silently.
IMPORTANCE: medium -- every caller that names provider `gemini` without a model. A caller can pin the model.

[DEFECT] jazzx_sdk/llm/manager.py:335 :: fireworks-refusal-unguided -- this is a new `AuthoredValueError` for a Fireworks id with no explicit provider, and no guide line names it. It fires in `LLMManager._select_provider` and in `AgentExecutionService.run` / `run_stream` when an `llm_manager` is wired and there are no tools (`service.py:190`, `:289`). That combination used to go to the default provider.
Trigger: `AgentExecutionService(llm_manager=m).run(model="fireworks/accounts/x/models/y", messages=...)` with no tools now raises. The same call without an `llm_manager` routes to the OpenAI agent provider and succeeds.
IMPORTANCE: medium -- fails loudly. jaci imports `agents.service` 13 times (HOST CONTRACTS §jaci 6). Whether it passes Fireworks ids on no-tool calls is UNKNOWN.

[DEFECT] jazzx_sdk/agents/interactive/stream_hooks.py:150 :: ledger-per-call-cost-unguided -- `ModelCallLedger.usage()["cost_usd"]` now sums prices of each call instead of pricing the totals. That changes the returned number for long-context-tiered models, and no guide line names it.
Trigger: a turn of several calls on a tiered model whose summed prompt passes the threshold now reports a lower `cost_usd`. jazzx-assistant still prices the summed usage itself (`core/engine.py:610-619`, HOST CONTRACTS §jazzx-assistant 3), so its figure and the SDK's now differ for the same turn.
IMPORTANCE: medium -- cost reporting for every interactive turn on a tiered model. No host reads this total, per the contracts.

[DEFECT] jazzx_sdk/agents/metering.py:155 :: mode-usage-per-request-cost-unguided -- `add_call` now prices `ModeUsage.cost_usd` request by request through `price_usage`. That is a second changed number, and no guide line names it.
Trigger: any `token_usage(...)` run with more than one `request_usage_entries` entry on a tiered model reports a lower step or mode `cost_usd` than before.
IMPORTANCE: medium -- step, mode and pipeline cost totals. jaci reads stored `cost_usd` in UI and scripts (HOST CONTRACTS §jaci 1-5).

[DEFECT] jazzx_sdk/llm/__init__.py:56 :: retry-config-removed-unguided -- `RetryConfig` and `RetryStrategy` are removed from `jazzx_sdk.llm` and no longer defined anywhere in `jazzx_sdk`, `plato` or `tests`. There is no alias, deprecation or guide line, and this is a name removed outright, not one of the moves on slice 1's list.
Trigger: `from jazzx_sdk.llm import RetryConfig` now raises `ImportError`.
IMPORTANCE: low -- HOST CONTRACTS show no `RetryConfig` import in jazzx-assistant (§4), macer (§4) or juno (§4), and jaci's grep found none. A host on the floating `plato` branch would still break at its next lock if it used them.

[DEFECT] jazzx_sdk/failures.py:150 :: paging-cursor-scrubbed -- `is_secret_field` has no paging exemption. `"token"` is in `SENSITIVE_KEY_NAMES`, so `next_page_token` and `page_token` read as credentials.
Trigger: `redact_structure({"next_page_token": "abc"})` returns `[redacted]`. So do trace span attributes (`observability/agent_hooks.py:33-45`) and MLflow dict logs (`observability/backends/mlflow/tracer.py:66`). `redact_secrets('{"page_token": "abc"}')` scrubs the same value through `_QUOTED_PAIR_RE`. The accepted `paging-exemption-text-hyphen` assumed an exemption in `is_secret_field` that this code does not have. `tests/observability/test_span_redaction.py:67-69` has no paging case for either direction.
IMPORTANCE: low -- trace and log content only. No caller's return value changes.

ACCEPTED: jazzx_sdk/failures.py :: paging-exemption-text-hyphen

CHECKED: `jazzx_sdk/agents/turn.py` TODO(turn-placement) holds. `agents/interactive` has 32 modules, not the 35 the TODO says, but that is still past the guideline.

CHECKED: `jazzx_sdk/config/backend_names.py` TODO(posture-refusal-implied-for-backends) holds. `check_backend` is wired at every dispatch (blob, db, guidance, conversation, both tracer sites) and only warns, as the TODO says.

[NOTE] jazzx_sdk/agents/turn.py:81 :: messages-string-split -- `turn_messages({"messages": "hi"})` returns `['h', 'i']`. A non-list `messages` is not refused with `AuthoredValueError`; it fails later, inside `respond`.

[NOTE] jazzx_sdk/llm/manager.py:332 :: explicit-provider-skips-fireworks-guard -- with an explicit provider, `_select_provider` returns before the Fireworks check. `LLMManager.run(provider="openai", model="fireworks/...")` still sends the Fireworks id to OpenAI, which `FIREWORKS_NOT_ROUTED` says this tier will not do.

[NOTE] jazzx_sdk/llm/manager.py:715 :: embed-post-call-result-shape -- `post_call` hooks get an `EmbeddingResult` (`cost_usd`) from `embed` but a `ProviderResult` (`cost`) from `run` (`:488`). A hook written for chat calls fails after the embedding cost is recorded, and the vectors are discarded.

VERDICT: BLOCK
<<<REVIEW slice3>>>

USAGE: session=ac594e8f-4d7a-4f73-acf3-b80b0c05194d in=52 out=22567 cache_read=3715567 cache_create=150621 cost_usd=2.3996293999999994 (fresh)

VERDICT is BLOCK: I found 5 defects, plus 3 notes. I could not read the CHANGELOG (it lives outside this worktree and that read was refused), and the diff has no CHANGELOG or upgrade-guide hunk. So every "no guide line" below means "not in this diff".

[DEFECT] jazzx_sdk/llm/providers/gemini.py:225 :: gemini-thoughts-not-billed -- the reworked usage block still ignores `thoughts_token_count`, so thinking tokens (billed at the output rate) are missing from `output_tokens`, `total_tokens` and `cost`. The sibling adapter counts them (`jazzx_sdk/agents/adapters/gemini_provider.py:147`).
Trigger: any `LLMManager` call through `GeminiProvider` on a Gemini 3.x model. That includes the default `gemini-3.5-flash-lite` (`llm/config.py:34`), whose card says thinking defaults to `minimal` and has "no off value". `ProviderResult.cost` comes in under the real bill and nothing flags it (`cost_is_upper_bound` is only set for unpriced models).
IMPORTANCE: high -- the cost is wrong and nothing tells the caller. This predates the diff, but the diff rewrites this exact block for cost accuracy. Callers: every `LLMManager` Gemini call. No host in HOST CONTRACTS calls this provider (jazzx-assistant §3 prices agents-tier usage), so the effect stays inside the SDK.

[DEFECT] jazzx_sdk/llm/providers/anthropic.py:265 :: estimate-cost-silently-zero -- removing the `estimate_cost` overrides from `AnthropicProvider`, `AnthropicGatewayProvider`, `OpenAIProvider` and `GeminiProvider` leaves the public method in place, now inherited from `BaseProvider.estimate_cost` (`providers/base.py:164`), which returns `0.0`. There is no deprecation and no guide line.
Trigger: `AnthropicProvider(...).estimate_cost({"prompt_tokens": 10_000, "completion_tokens": 500}, "claude-sonnet-5.5")` used to return a price and now returns `0.0`, with no error.
IMPORTANCE: medium -- a silent wrong number by kind. I found no caller: the only reference in `jazzx_sdk/`, `plato/` and `tests/` is `tests/llm/providers/test_provider_cost_surface.py`, which asserts the method is absent. No host in HOST CONTRACTS lists it. Removing the method, or raising from the base, would make the change loud.

[DEFECT] jazzx_sdk/llm/routing.py:197 :: retry-config-removed-unguided -- `RetryConfig` and `RetryStrategy` are deleted from a module that survives. The old docstring kept them on purpose as "exported public API a downstream consumer may already import". They have no alias and no upgrade-guide line, and slice 1's removal list (modules removed, names moved) does not cover a name deleted outright.
Trigger: `from jazzx_sdk.llm.routing import RetryConfig` now raises `ImportError`.
IMPORTANCE: medium -- it fails loudly. HOST CONTRACTS shows none of these hosts importing it: jazzx-assistant §4, macer §4, and a grep of jaci's non-test source. Hosts pinned to older versions (2.5.7, 2.6.4, 2.7.4) get the break at their next lock.

[DEFECT] jazzx_sdk/llm/providers/gemini.py:229 :: gemini-cached-input-unguided -- `usage["input_tokens"]` and `ProviderResult.cost` for Gemini now leave out the cached tokens. The fix is correct and matches `compute_cost`'s contract (`llm/cost.py:440`), but the change to the returned number has no guide line.
Trigger: a Gemini call with implicit caching (`cached_content_token_count > 0`). Both `usage["input_tokens"]` and `cost` come back lower than before for the same response.
IMPORTANCE: medium -- any `LLMManager` Gemini caller that reads `usage` or `cost` sees a different number. No host in HOST CONTRACTS reads this path; jazzx-assistant prices agents-tier usage (§3).

[DEFECT] jazzx_sdk/observability/agent_hooks.py:242 :: trace-cost-per-call-unguided -- `AgentTraceHooks` now prices each LLM call on its own (root `cost_usd` is the sum of per-call costs instead of one `cost_by_model` price over the summed counts), and every LLM span gets a new `cost_usd` attribute. Neither change has a guide line.
Trigger: a run whose calls together pass a long-context threshold (for example 272k prompt tokens on gpt-5.6) but no single call does. The root `cost_usd` drops from the long-context rate to the standard rate, and MLflow traces gain a per-span `cost_usd`.
IMPORTANCE: medium -- this changes trace data for every `MlflowTraceHooks` user. Inside the repo, the sibling `agents/interactive/stream_hooks.py:150` already prices per call, so the two now agree. Hosts that price traces themselves (juno §3, macer §3) are unaffected.

[NOTE] jazzx_sdk/llm/model_data.json:787 :: deprecated-models-drop-from-lists -- the diff newly marks `gpt-4.1-nano`, `gemini-3-pro-preview`, `gemini-2.5-pro` and `gemini-2.5-flash` deprecated. They therefore drop out of `list_model_cards()` and `selectable_models()` by default, and `check_selectable` still accepts them. `gemini-2.5-flash`, `gemini-2.5-flash-lite` and `gemini-2.0-flash-lite` get a `replaced_by` with no recorded source, unlike the three entries that cite the deprecations page.
IMPORTANCE: low -- this only changes the model pickers' lists. Tests pin the intent (`tests/llm/test_gemini_lifecycle.py`).

[NOTE] jazzx_sdk/observability/introspection.py:46 :: credential-list-misses-fireworks -- `CREDENTIAL_ENV_VARS` leaves out `FIREWORKS_API_KEY` (`agents/fireworks.py:51`) and `KNOWLEDGE_HUB_TOKEN` (`config/envvars.py:458`). It also reports `bool(os.getenv(...))`, while `resolve_key` falls back to the nearest `.env` file (`llm/config.py:51-54`), so in a development checkout a key set only in `.env` reads as not configured.
IMPORTANCE: low -- the details page is read-only, and in a deployed image keys come from the environment.

[NOTE] jazzx_sdk/llm/model_identity.py:7 :: provider-constants-not-used -- the comment says the `PROVIDER_*` constants make chat and embedding calls name a provider "the same way by construction". But `SERVED_EMBEDDING_PREFIXES` (`:257`), `provider_for_model` (`:134`) and `embeddings/service.py:45` still spell `"openai"` and `"gemini"` as literals. They agree today only because the strings happen to match.
IMPORTANCE: low -- nothing can trigger a mismatch while the strings are identical.

VERDICT: BLOCK
<<<REVIEW slice4>>>

USAGE: session=79a7c8d1-260e-4460-8f52-a018bec16f93 in=22 out=8011 cache_read=1278632 cache_create=119464 cost_usd=1.3717464000000001 (fresh)

Two defects, both in `guideline_changes`. The three added files are pure renames: git shows `document_reference.py`, `guidelines.py` and `job_references.py` moving with 0 lines changed. So both defects existed before this diff and the move carries them unchanged. The removed modules are covered by slice 1's removals list.

[DEFECT] jazzx_sdk/pack/guidance/guidelines.py:312 :: guideline-diff-valueerror-uncaught -- `guideline_changes` catches only `LookupError`, but the store's `diff` can also raise `ValueError`, so the whole release report fails instead of getting the existing "not kept here" note.
Trigger: the old or new pinned guideline version has a text blob that is missing or altered. `DbGuidelineStore.diff` calls `texts`, which calls `read_text`, which raises `ValueError` ("is not in the blob store as it was published"). `release_report_between` (`jazzx_sdk/pack/release_report.py:328`) does not catch it, so Plato's route turns it into an error response (`plato/api/packs.py:1831`) instead of a report. The same code already has the right handler: `mark_stale_since` in `pack/guidance/extract.py` catches `(LookupError, ValueError)` around the same `diff`.
IMPORTANCE: medium -- one caller: `release_report_between`, called only from the Plato release-report route (`plato/api/packs.py:1825`). It fails loudly, and leaving out `guidelines` avoids it. No host in HOST CONTRACTS imports it.

[DEFECT] jazzx_sdk/pack/guidance/guidelines.py:308 :: set-switch-reads-unchanged -- when the two pack versions pin different guideline sets, `guideline_changes` returns `changed_sections: {}`, which reads as "no guideline section changed".
Trigger: the old pack version pins `acra@G3` and the new one pins `other@G1`. The result is `{"set": "other", "from": 3, "to": 1, "changed_sections": {}}`. It names only the new set, so nothing shows the pin moved to a different set. The equal-version case (`before.version == after.version`) shares this branch, so a switch to another set at the same number also reads as unchanged. The test at `tests/test_pack_helpers_moved_to_sdk.py:117` only covers the same record on both sides.
IMPORTANCE: medium -- wrong data in a report a person reads: the guideline block of the release report, JSON and xlsx, from the Plato route above. It is reachable whenever a pack is re-certified against another set. No outside host imports it.

[NOTE] jazzx_sdk/pack/documents/reference.py:100 :: empty-sheets-reads-nothing -- `sheets: []` reads no sheet and returns `([], [])` with no problem named. The docstring only says `None` reads every sheet. The only caller, Plato's upload route, ends in `put`, which refuses an empty list, so the user gets "lists at least one document" instead of being told the mapping chose no sheet.
IMPORTANCE: low -- one caller (`plato/api/document_references.py:129`). It fails loudly downstream with a misleading reason.

[NOTE] jazzx_sdk/pack/documents/reference.py:136 :: later-sheet-attributes-dropped -- when one entry appears on several sheets, the later sheets add their scopes, aliases, single-instance flag and cues, but their `attributes` are dropped without a note. One `notes` line is written only when the name differs.
IMPORTANCE: low -- this only matters when the same code carries different attribute cells on different sheets, and only for document-reference uploads.

VERDICT: BLOCK
<<<REVIEW slice5>>>

USAGE: session=2df63aa9-0ce1-4c87-bee2-ea13290a61e4 in=40 out=12782 cache_read=2779016 cache_create=140727 cost_usd=1.9374192000000003 (fresh)

[DEFECT] jazzx_sdk/pack/lint/__init__.py:1 :: module-path-now-empty-package -- `jazzx_sdk.pack.lint` was a module (`lint_pack`, `PackLintFinding`, `PackLintReport`, `DRAFT_UNLOADABLE`, `previous_pack`, `tidy_text`, ...) and is now a package whose `__init__` exports none of those names; `jazzx_sdk.pack.catalog` (old `catalog.py`, with `catalog_to_ontology`, `catalog_entities`, `catalog_reads`) has the same problem.
Trigger: `from jazzx_sdk.pack.lint import lint_pack` or `from jazzx_sdk.pack.catalog import catalog_to_ontology` worked at 2.7.7 (`git ls-tree 3c46da1c` shows both as `.py` files) and now raises ImportError. I ran it: `jazzx_sdk.pack.lint` has no attribute `lint_pack`. The bare module path still imports, so a removals list that skips "old path still imports" will not list these names. I found no alias in either `__init__` and no upgrade-guide line; the only doc that mentions them, `docs/DOMAIN_PACK_QUICKSTART.md:349`, was quietly switched to `pack.lint.core`.
IMPORTANCE: medium -- it fails loudly with ImportError. I grepped jaci, juno, assistant, macer, jazzx-assistant and jeio-poc for `jazzx_sdk.pack.(lint|catalog|rules|guidance|documents)` and found no importer. In-repo callers already use the new paths (`tests/test_lint_fix.py`, `tests/test_pack_lint_runs.py`). An external caller that followed the old quickstart would break.

[DEFECT] jazzx_sdk/pipelines/document/prose_vocabulary.py:330 :: relationship-target-compared-raw -- `categorize_step` normalizes case and punctuation for the predicate and source, but checks the target with `satisfies(candidate.target, known_rel.target)`, which compares `kind` and `name` exactly. A relationship the vocabulary already has can therefore be categorized `conflicting`.
Trigger 1: the vocabulary declares `has_borrower(Loan -> Borrower)` and the LLM returns `target: "borrower"`. The predicate and source match after `_norm`, `satisfies` gets `"borrower"` against `"Borrower"` and returns False, so the candidate is filed as a conflict.
Trigger 2: the LLM leaves `target` empty (`_Draft.target` defaults to `""`, and `_target("")` gives an untyped `TypeRef()`). The kind is `untyped` and the declared kind is `concept`, so it is a conflict again. That contradicts the docstring's rule that "an empty claim is no claim", which the parent check follows.
Either way the reviewer queue gets a spurious `conflicting` proposal for something already in the vocabulary, and `report.matched` never lists it.
IMPORTANCE: medium -- every relationship `LLMConceptExtractor` produces goes through this path. The wrong category reaches the review queue and the merge without any error. The only callers are `build_prose_vocabulary_components` and `ProseSettings.components`; no host imports `pipelines.document.prose_*`.

[NOTE] jazzx_sdk/pipelines/document/prose_vocabulary.py:540 :: no-text-not-in-metrics -- `_log_metrics` records matched, below_floor, ungrounded and dropped, but not `report.no_text` or `extraction.recovered`. A run that skipped some of its documents because they had no text looks the same in the metrics as one that read them all.
IMPORTANCE: low -- the run's metrics only; `ProseReport.no_text` still holds the list.

[NOTE] jazzx_sdk/pipelines/document/prose_vocabulary.py:395 :: group-id-varies-by-spelling -- `propose_step` groups candidates by normalized shape but takes the id as the lowest of the raw-spelling `proposal_id_for` ids. A later run that sees only a different spelling (`Accrued expenses` against `accrued_expenses`) gets a different id, so the store does not recognize a candidate someone already ruled on. The docstring says such a candidate "does not come back".
IMPORTANCE: low -- the result is a duplicate pending proposal for the reviewer, not lost data; it needs a store passed to the pipeline.

VERDICT: BLOCK
<<<REVIEW slice6>>>

USAGE: session=84d3dbad-1da9-4cd7-a51a-150ee0cfc550 in=20 out=10869 cache_read=1275248 cache_create=131317 cost_usd=1.5230455999999997 (fresh)

Verdict: BLOCK, on two defects: a Temporal status check that can stall every poll, and a cost change with no upgrade-guide line. No CHANGELOG exists in this worktree (`docs/status/` is absent), so I could not confirm that the per-request pricing change is written up anywhere outside this diff.

[DEFECT] jazzx_sdk/processes/temporal.py:262 :: waiting-query-every-poll -- every `status` on a `RUNNING` workflow now sends the `waiting_on` query and can wait the full `QUERY_TIMEOUT_SECONDS` (2 s). Nothing remembers that a workflow lacks the handler or that the worker is down, and nothing lets a caller switch the query off.
Trigger: `wait_for_process(temporal_launcher, id)` at the default `DEFAULT_WAIT_POLL_SECONDS` = 2 while the worker for the task queue is down. Each poll sends `describe` plus a query that times out at 2 s, so each poll costs about 4 s instead of one RPC, and the query is never skipped. The same happens on Plato's `wait_process` / `waitProcess`, which poll the status route (docs/PROCESSES.md:110). `ACCEPTED: jazzx_sdk/processes/temporal.py :: handler-memory-per-type` assumes a missing-handler memory keyed by workflow type (`NO_HANDLER_MEMORY_SECONDS`). That memory is not in this code (grep of temporal.py finds no `NO_HANDLER`), so the acceptance does not cover what ships here. Host cadence: UNKNOWN. HOST CONTRACTS "Unknowns to confirm" says no known host imports `jazzx_sdk.processes`. The SDK's own wait polls every 2 s.
IMPORTANCE: medium -- I enumerated the paths: `TemporalLauncher.status`, the SDK's `wait_for_process`, and Plato's status, `wait_process` and `history` routes (`history` calls `status`). Only Temporal-backend deployments reach it, and the delay is visible as latency, not as wrong data.

[DEFECT] jazzx_sdk/pipelines/steps.py:435 :: per-request-cost-unguided -- `_reasoned_assessment`'s `record["cost_usd"]` changes from `compute_cost_from_metrics(summed usage, model)` to `price_usage` per call and per request. On a model with a long-context tier the number now drops when the requests together pass the threshold but no single request does. No guide line in this diff names the change.
Trigger: a pack assessment that reasons on a model with a long-context tier, over several calls whose prompts together pass the tier's `threshold_prompt_tokens`. The old record priced every token at the long-context rate; the new one prices each request at its own tier.
IMPORTANCE: medium -- the change is correct but unguided. The only reader I found is the assessment record (`cost_usd`, `cost_is_upper_bound`) produced in `steps.py` and served with the case run. No host in HOST CONTRACTS reads this record; jazzx-assistant prices its own usage through `compute_cost_from_metrics`, which this diff does not change.

[NOTE] jazzx_sdk/server/authoring/assistant.py:36 :: tools-count-docstring-wrong -- the docstring says `tools_for(tenant_id)` returns "the five `authoring_tools`", but `TOOL_NAMES` (pipelines/policy/authoring_chat.py:43) has nine names, and `_SKILL_DESCRIPTIONS` expects all nine.
IMPORTANCE: low -- docstring only. A missing name raises `KeyError` when the assistant is built, which is loud.

[NOTE] jazzx_sdk/processes/temporal.py:372 :: history-pays-status-query -- `history()` calls `self.status()` only to learn the state and the end time. Each history read therefore also pays the `waiting_on` query (up to 2 s) and, for a superseded chain, the walk to the chain's last run.
IMPORTANCE: low -- history is read once per request, not polled, and the cost shows only as latency.

[NOTE] jazzx_sdk/processes/conductor.py:102 :: conductor-status-swallows-store-errors -- `status` and `cancel` now turn any exception, such as a run-store outage or a `_STATE` lookup miss, into `error=REQUEST_REFUSED_DETAIL`. Before, only `PermissionError` came back as a result; anything else raised. A caller of the status route used to get a 500 and now gets an error result, and `wait_for_process` gives up after 3 such polls.
IMPORTANCE: low -- the failure stays visible: the cause is logged through `cause_for_log`, and the wait.py docstring describes the new shape.

CHECKED: jazzx_sdk/processes/temporal.py TODO(last-run-walk-unbounded-latency): the claim holds. Each step reads only close events, and the walk runs only for a superseded continue-as-new chain (`chain_ended`).

ACCEPTED: jazzx_sdk/processes/temporal.py :: handler-memory-per-type

VERDICT: BLOCK
<<<REVIEW slice7>>>

USAGE: session=a6e8b64a-9718-4e93-89b6-0443f501e3ad in=12 out=5715 cache_read=420496 cache_create=71282 cost_usd=0.7687032000000001 (fresh)

I checked the moved modules against every remaining import, found one reachable defect in the SSE framing helper, and the verdict is BLOCK.

No file in the repo still imports from the old `jazzx_sdk.server.<module>` paths. `whoami` now lives in `jazzx_sdk/server/tenancy/whoami.py`, and `plato/app.py:219` imports it from there. Per the instructions, the old-path removals were handled in slice 1. I couldn't compare the moved files line by line against their old versions because Bash was denied. So the findings below come from reading the diff plus Grep and Read.

[DEFECT] jazzx_sdk/server/plumbing/sse.py:21 :: sse-frame-splitlines-overbroad -- `frame` splits `data` with `str.splitlines()`, which also breaks on U+2028, U+2029, U+0085, `\x0b`, `\x0c` and `\x1c`-`\x1e`, but SSE only ends a line on `\r\n`, `\r` or `\n`. The client joins the split parts with `\n`, so it receives different text from what was sent.
Trigger: `policy_extract_api.py:852-853` sends `frame(current.model_dump_json(), event="run")`. Pydantic v2 writes non-ASCII characters raw, so a run field holding U+2028 or NEL (both common in text extracted from PDFs or Windows-1252 documents) becomes two `data:` lines. The browser then gets a raw newline inside a JSON string, and `JSON.parse` fails on that event. `frame(json.dumps(...))` at `:856`/`:860` is safe because `ensure_ascii` escapes those characters. Fix: split with `re.split(r"\r\n|\r|\n", data)`.
IMPORTANCE: medium -- callers of `frame`: `policy_extract_api.py:853`, `:856` and `:860`; only `:853` can hit it. `run_routes.py` and `plato/api/assistants.py` import only the headers and media type, not `frame`. No host in HOST CONTRACTS imports `server.plumbing.sse`. It fails loudly on the client, which stops reading run progress.

[NOTE] jazzx_sdk/server/plumbing/web.py:5 :: consumer-name-in-docstring -- the module docstring names a consumer repo ("the k9 / k9-ui pattern") in shipped SDK code. It changes no behavior, but it breaks the rule against naming clients in shipped code.
IMPORTANCE: low -- docstring only; no code reads it.

[NOTE] jazzx_sdk/server/plumbing/governed_http.py:118 :: idempotency-key-not-stripped -- `X-Trace-Id` is stripped through `header_text`, but `Idempotency-Key` is checked with a plain `if not key`. A key of only spaces gets past the 400, and `"k"` and `"k "` are stored as two different keys.
IMPORTANCE: low -- a caller can only reach it by sending a padded or blank key; nothing is silently merged.

[NOTE] jazzx_sdk/server/plumbing/governed_http.py:195 :: replay-drops-response-headers -- a replay rebuilds a `JSONResponse` from the stored body and status only. A first answer that set headers (for example `Location` on a 201) comes back without them on the repeat.
IMPORTANCE: low -- this repo has one governed mutating route, `run_routes.start`, and it sets no extra headers.

VERDICT: BLOCK