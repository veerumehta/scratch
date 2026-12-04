## Inline
### jazzx_sdk/tools/documents/locations.py:40 (AdityaPoddar2410, 2026-11-28T12:27:24Z)
**Medium: this schema cannot be sent in OpenAI strict mode, so on the agents-tier OpenAI route `locate_evidence` silently never works.**

`locations` is an open map (`additionalProperties`) and `lines` (line 34) is a tuple (`prefixItems`). The repo's own classifier (`jazzx_sdk/llm/structured.py:128-164`) records that strict mode rejects both and sends such a schema non-strict on the `LLMManager` path, so a locator run through a service with an `llm_manager` works. But `locate_evidence` (`agents/adjudication/locator.py:116`) calls `agents.run(..., output_schema=EvidenceMap)` with no tools, and on an `AgentExecutionService` without an `llm_manager` (the route the new Fireworks message recommends) that goes to `agents/adapters/openai_provider.py:206-215`, which sets `"strict": True` on the raw `model_json_schema()` with no classification. The API refuses the schema, the locator catches it by design and returns `LocatedEvidence(failed=...)` with one warning, and the reader searches as before. Opt-in and non-raising, but dead on that route; the four tests use a scripted `agents.run`, so none would notice.

Suggest: route the agents-tier adapter through `openai_structured()` (or drop `strict` when the classifier says so), or reshape this as a list of `{requirement, locations}` with `lines` as `list[int]`, and add a test that builds the adapter's `response_format` for `EvidenceMap`.

### docs/UPGRADING_2_7_8_AND_2_7_9.md:155 (AdityaPoddar2410, 2026-11-28T12:27:24Z)
**Medium: seven behaviour changes a host can observe in 2.7.9 are not listed here.**

1. `jazzx_sdk/llm/providers/anthropic.py:182-184`: native Anthropic `input_tokens` is now the API's uncached count (was uncached minus cache, an under-count) and `prompt_tokens` now includes cache reads and writes (was uncached only). `tests/test_cache_write_1h_pricing.py:56-58` moved from 300 to 1,000 input and 1,700 prompt tokens. Correct, but every token dashboard and spend report over `LLMManager` Anthropic calls shifts up on upgrade.
2. `jazzx_sdk/agents/interactive/memory.py:454`: `OutputMaskPolicy(keep_after_last_user=True)` by default, so the newest exchange's oversized tool outputs are no longer masked at `load()`.
3. `jazzx_sdk/clients/knowledge_hub_client.py:2599-2603`: `WorkspaceKnowledgeHubClient` raises `ValueError` at construction for a non-UUID workspace id.
4. `jazzx_sdk/client_layer.py:362-366`: `ClientLayer.kernel` is a `HostKernel` proxy; `isinstance(..., KernelClient)` is false and `close()` is a no-op.
5. `jazzx_sdk/fabric/graph/vocabulary.py:172-184, 403-408`: `Vocabulary.relationship()` folds rows sharing a predicate and the closure digest changes for such vocabularies (the PR body names cbd472da to 90092c44). Nothing in-repo compares a stored `vocabulary_version`, but a host that keys a cache or pin on it sees a new version with no content change.
6. `jazzx_sdk/fabric/graph/proposal_store.py:200`: the `ProposalStore.delete` protocol gains `only_status=` and returns `bool`; the discard route calls it with the keyword, so a host's own store raises `TypeError` there.
7. `jazzx_sdk/pipelines/document/prose_extractor.py`: `VOCABULARY_PROMPT_CHARS` is gone (now `DEFAULT_PROSE_VOCABULARY_CHARS`).

Suggest a bullet for each under "Notes for 2.7.9", and for (1) a line in the cost docs that cached Anthropic calls now cost what the agents tier already charged.

### jazzx_sdk/llm/providers/anthropic.py:184 (AdityaPoddar2410, 2026-11-28T12:27:24Z)
**Medium (see the upgrade-guide comment, item 1): this changes what hosts see, not only what they pay.**

`prompt_tokens` was the uncached count and `input_tokens` was uncached minus cache (an under-count); now `prompt_tokens` includes reads and writes and `input_tokens` is the API's uncached count. The fix is right, but it is not in the 2.7.9 notes, and `jazzx_sdk/llm/cost_tracker.py:301` still uses `prompt_tokens` as `input_tokens` whenever the latter is 0, so a call whose uncached count is exactly 0 records the whole cached prompt as fresh input (tokens only; `cost_usd` comes from `result.cost` and is right). Suggest noting the change, and falling back only when `input_tokens` is `None`.

## Reviews
### review (AdityaPoddar2410, APPROVED)
looks good, added some minor comments

## Conversation
