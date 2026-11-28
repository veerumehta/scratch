# adversarial review -- wt279

- when: 2026-11-28T06:54:25Z
- range: d330acc2...HEAD (26227fb7)
- diff: 2410 lines


<<<REVIEW whole>>>

USAGE: session=f31a5825-b049-4755-8c57-3d5e646fbdee in=110 out=39259 cache_read=8622974 cache_create=182387 cost_usd=3.9693108000000006 (fresh)

[DEFECT] jazzx_sdk/pipelines/document/prose_extractor.py:51 :: unaccounted-removal-VOCABULARY_PROMPT_CHARS -- `VOCABULARY_PROMPT_CHARS` was renamed to `DEFAULT_PROSE_VOCABULARY_CHARS`. The old name has no alias, no entry in `accepted.md` and no guide line, and the guide claims the opposite (`docs/UPGRADING_2_7_8_AND_2_7_9.md:155`: "removes no public name").
Trigger: `from jazzx_sdk.pipelines.document.prose_extractor import VOCABULARY_PROMPT_CHARS` worked on 2.7.8 (d6227d5f) and raises ImportError on 2.7.9.
IMPORTANCE: low -- I grepped jaci, jazzx-assistant, juno, assistant, macer and jeio-poc: none imports it. jaci and assistant float on `plato` and would take the removal at their next lock.

[DEFECT] jazzx_sdk/pipelines/document/prose_extractor.py:122 :: unaccounted-removal-render_vocabulary -- the `render_vocabulary` default changed from `max_chars=VOCABULARY_PROMPT_CHARS` to `None`, which now reads `JAPES_PROSE_VOCABULARY_CHARS`. No guide line covers it.
Trigger: a process with `JAPES_PROSE_VOCABULARY_CHARS=200000` set calls `render_vocabulary(v)` and gets a 200,000-character listing where 2.7.8 cut it at 20,000.
IMPORTANCE: low -- no host calls it (same grep of six hosts). The SDK callers are `LLMConceptExtractor` and the prose pipeline, and the docs cover the env var there.

[DEFECT] jazzx_sdk/tools/documents/docintel_azure.py:351 :: unaccounted-removal-_analyze_once -- `AzureDocIntelligenceProvider._analyze_once(content)` became `_begin(content, continuation_token)`, which returns a poller instead of a result. There is no alias, no `accepted.md` entry and no guide line.
Trigger: a test or subclass that overrides or patches `_analyze_once` is silently bypassed. `analyze` no longer calls it.
IMPORTANCE: low -- no host or test in this repo references it (grep of the six hosts and `tests/`).

[DEFECT] jazzx_sdk/pack/ground_kinds.py:30 :: reexport-unguarded -- `PAGE_MARKER`, `PAGE_DIGITS` and `split_pages` stay importable from `pack.ground_kinds` only through a `noqa: F401` re-export. Its comment ("re-exported here") does not name it as a kept path, and no test imports the names from both modules. `tests/test_ground_kinds.py` reaches only `ground_kinds.split_pages`, and nothing in `tests/` imports `page_markers`.
Trigger: a lint cleanup drops the unused import and `from jazzx_sdk.pack.ground_kinds import PAGE_MARKER` breaks, with no test failing.
IMPORTANCE: low -- no host imports `ground_kinds` (grep of the six hosts).

[DEFECT] jazzx_sdk/llm/providers/anthropic.py:183 :: anthropic-usage-counts-unguided -- on the LLM-tier `AnthropicProvider`, `input_tokens` is now the raw Messages API count, and `prompt_tokens` and `total_tokens` now include cache reads and writes. Before, the cache counts were subtracted from an already-uncached figure. So `usage` and `ProviderResult.cost` grow for every cached call, and the upgrade guide has no line for it.
Trigger: a call with `cache_read_input_tokens=50000, input_tokens=2000`. 2.7.8 reported `prompt_tokens=2000` and priced `input_tokens=-48000`. 2.7.9 reports `prompt_tokens=52000`, `input_tokens=2000`, and a higher cost.
IMPORTANCE: medium -- the change corrects an undercount, but every `LLMManager` caller on Anthropic sees a different number. jazzx-assistant prices summed usage itself (`core/engine.py:618`), but on the agents tier, so it is not affected. jaci's use of the LLM tier was not established.

[DEFECT] jazzx_sdk/agents/interactive/memory.py:431 :: mask-newest-exchange-unguided -- `OutputMaskPolicy(keep_after_last_user=True)` is a new default. Oversized tool outputs from the last user message on are no longer masked, and the upgrade guide has no line for it.
Trigger: a `MaskingConversationStore` with the default policy, during a long agentic turn whose tool outputs are each 50 KB. 2.7.8 masked every output above 500 characters; 2.7.9 masks none of them, because they all follow the last user message, so the working view grows by the whole turn.
IMPORTANCE: low -- `MaskingConversationStore` and `OutputMaskPolicy` have no users in the six hosts (grep). It is reachable through any SDK caller of the public class.

[DEFECT] jazzx_sdk/agents/run_kit.py:497 :: input-trim-slack-unguided -- `InputFilter` now trims to 90% of `max_size_kb` (`DEFAULT_TRIM_SLACK_FRACTION`) and remembers each stub and drop for later calls. In 2.7.8 it trimmed to the limit and decided afresh on every call. The upgrade guide has no line for it.
Trigger: `run_agent(..., max_session_size_kb=100)` with a 101 KB input now elides outputs down to about 90 KB, more than 2.7.8 did.
IMPORTANCE: low -- macer has its own `input_filter.py`, and no host imports `InputFilter` or `run_agent` (grep). juno uses `run_with_recovery`, which is unaffected.

[DEFECT] jazzx_sdk/fabric/graph/proposal_store_db.py:77 :: decision-lost-concurrent-filing -- `put_set` reads the row, folds it with `_observed` and `merge`s it back with no row lock or retry. This is the same read-then-write shape that this diff serializes in `DbAgentDefinitionStore.put` (lock per name, `with_for_update`, retry on `IntegrityError`). So the guarantee `_observed` documents ("a decision already made survives the run that re-proposes it", `proposal_store.py:111-113`) is not enforced.
Trigger: a run files proposal P (`put_set` reads P as `proposed`). A reviewer's `record(P, accepted)` commits. `put_set` then merges its stale `proposed` row and the ruling is lost silently. Two first filings of one new id can also both read None and race to an `IntegrityError`.
IMPORTANCE: medium -- silent loss of a ruling, but the window is one database round trip. It is reachable from Plato's review routes running alongside a prose or corpus run on the DB store. No host imports this store.

[DEFECT] jazzx_sdk/fabric/graph/proposal_store_db.py:98 :: annotate-overwrites-ruling -- `annotate` has the same unlocked shape: it reads, applies `_annotated`, then `merge`s.
Trigger: a `record` that commits between `annotate`'s `get` and its `merge` is overwritten with the pre-ruling status.
IMPORTANCE: medium -- same window and the same reachers as above.

[DEFECT] jazzx_sdk/pipelines/chat/engine.py:667 :: ground-first-blocking-only -- `ground_first` reaches only `run_chat_turn` (through `pipeline=pipeline_for(..., ground_first=True)`). `stream_chat_turn` and `stream_chat_lifecycle` take no pipeline, and `_run_streaming` hardcodes `pipeline_for(components, turn)` at line 1093, so a streaming host cannot put `ground` before `gate`.
Trigger: a streaming host whose gate reads the grounded context has no way to request `ground_first`, and its gate always runs before grounding.
IMPORTANCE: medium -- the failure is visible (there is no kwarg to pass), but streaming hosts have no workaround. assistant imports `pipelines.chat.engine` (`run_chat_turn` only, per the contracts).

[DEFECT] jazzx_sdk/pipelines/document/prose_settings.py:70 :: tier-distinctness-weaker-than-match -- the validator checks tier names for distinctness with `casefold`, but `_in_declared_tier` matches with `normalize_name`, which also ignores punctuation. Two declared tiers that differ only in punctuation pass validation and then collapse into one.
Trigger: `tiers: [Real-Estate, real estate]` validates. A candidate with tier `Real-Estate` is silently filed as `real estate`, the last entry in the normalized map, and is not listed in `unknown_tiers`.
IMPORTANCE: low -- it needs a pack to author near-duplicate tier names in `extraction/prose.yaml`.

[DEFECT] jazzx_sdk/llm/config.py:32 :: unsigned-default-card -- two provider defaults have cards with empty `reviewed_by` and `reviewed_on`: openai `gpt-6-luna` (line 32, `flex_gpt-6-luna`) and anthropic `claude-sonnet-5.5` (line 33).
Trigger: any call that takes the provider default is priced from an unreviewed card.
IMPORTANCE: medium -- every caller that names no model gets these defaults. Signing the cards fixes it.

[NOTE] jazzx_sdk/client_layer.py:362 :: kernel-client-type-changed -- `ClientLayer.kernel_client` now returns a `HostKernel` view instead of a `KernelClient`. Attribute access forwards to the client, so assistant's `get_sdk_kernel_client()._raw_client` (`chat_handler.py:127`) still resolves. But `isinstance(layer.kernel_client, KernelClient)` and attribute assignment on it change, and the guide does not say so.
IMPORTANCE: low -- the host uses I checked (assistant `sdk_client.py:79`, `chat_handler.py:119-127`) go through attributes only.

[NOTE] jazzx_sdk/pipelines/chat/engine.py:880 :: stream-stop-wait-unbounded -- `_stop_engine` still waits with no bound (`asyncio.wait({task})`) when a chat stream stops, while `InteractiveAgent` now bounds its wait by `JAPES_RUN_SETTLE_SECONDS`. A non-agent stage that ignores cancellation holds the host's `finally` indefinitely. This predates the diff.
IMPORTANCE: low -- the interactive stage inside it is already bounded. Per HOST CONTRACTS (jazzx-assistant section 1), jazzx-assistant's turn uses `InteractiveAgent`, not the chat stream.

The diff changes no host poll path for the worse. Temporal `status()` now reads search attributes and skips the query for a workflow type remembered as having no handler, and the chain walk is bounded and surfaces as an error in the result (`_engine_errors` includes `asyncio.TimeoutError`). No host polls `status` (HOST CONTRACTS, "Unknowns": cadence UNKNOWN). `JAPES_RUN_SETTLE_SECONDS` keeps the 5 s default that sits inside jazzx-assistant's 5 s grace (`coordinator.py:87`), and the guide names it.

ACCEPTED: jazzx_sdk/processes/temporal.py :: handler-memory-per-type
ACCEPTED: jazzx_sdk/failures.py :: paging-exemption-text-hyphen
ACCEPTED: jazzx_sdk/fabric/graph/proposal_store_db.py :: concurrent-archive-integrity-error
ACCEPTED: jazzx_sdk/fabric/graph/proposal_store.py :: pending-row-becomes-matched

VERDICT: BLOCK