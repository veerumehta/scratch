# adversarial review -- wt279

- when: 2026-11-28T07:07:38Z
- range: d330acc2...HEAD (26227fb7)
- diff: 4214 lines


<<<REVIEW slice1>>>

USAGE: session=bccb7121-fab4-4cfa-bc73-aa4508b4e575 in=24 out=22287 cache_read=1809873 cache_create=159687 cost_usd=2.0853066000000005 (fresh)

[DEFECT] jazzx_sdk/agents/interactive/agent.py:69 :: run-settle-equals-host-grace -- `JAPES_RUN_SETTLE_SECONDS` still defaults to 5 s, the same length as jazzx-assistant's own cancel grace. The SDK's wait runs inside the host's window and can use all of it.
Trigger: jazzx-assistant cancels a turn while it is recording or finishing (HOST CONTRACTS, jazzx-assistant item 1: `coordinator.py:87` `_TERMINAL_GRACE_SECONDS = 5.0`, `:513` `asyncio.wait({task}, timeout=5)`, `registry.py:326`). `respond_stream`'s `finally` calls `_settle_run`, which waits up to 5 s for a tool that is slow to cancel. That leaves no time for the host's store write (`writer.py:27-28` needs 4.25 s), so the client gets `persistence_failed`. The setting makes this tunable, but the default still lands on the host's window.
IMPORTANCE: high -- the host's store write is lost, and the end user only sees a generic `persistence_failed`. Reached through `InteractiveAgent.respond_stream`, and `respond()` on the agentic path (`agent.py:1735`, `:1836`). jazzx-assistant imports `agents.interactive` and gets this at its next lock (it is on 2.5.7).

[DEFECT] docs/UPGRADING_2_7_8_AND_2_7_9.md:150 :: unaccounted-removal-VOCABULARY_PROMPT_CHARS -- `jazzx_sdk.pipelines.document.prose_extractor.VOCABULARY_PROMPT_CHARS` is removed with no alias. Nothing in the repo references it any more, yet the guide says "2.7.9 adds no module move and removes no public name".
Trigger: `from jazzx_sdk.pipelines.document.prose_extractor import VOCABULARY_PROMPT_CHARS` now raises ImportError. The replacement, `DEFAULT_PROSE_VOCABULARY_CHARS` / `prose_vocabulary_chars()`, is not named in the guide.
IMPORTANCE: medium -- the failure is a loud ImportError. jaci imports about 25 names across `pipelines.*`; I could not establish whether this name is one of them.

[DEFECT] jazzx_sdk/pipelines/document/prose_extractor.py:122 :: unaccounted-signature-render_vocabulary -- the `render_vocabulary` default `max_chars` changed from `VOCABULARY_PROMPT_CHARS` to `None`, and `None` now reads `JAPES_PROSE_VOCABULARY_CHARS`. Neither the guide nor an alias accounts for it.
Trigger: a host with `JAPES_PROSE_VOCABULARY_CHARS` set calls `render_vocabulary(v)` and gets a listing of a different length than 2.7.8 gave.
IMPORTANCE: low -- with the variable unset the effective default is still 20000. The only call sites in the repo are the extractor's own.

[DEFECT] jazzx_sdk/tools/documents/docintel_azure.py :: unaccounted-removal-_analyze_once -- the public-surface script reports `AzureDocIntelligenceProvider._analyze_once` as removed. No alias, guide line or `accepted.md` entry covers it.
Trigger: a host or test that patches `provider._analyze_once`.
IMPORTANCE: low -- grep finds no reference in `jazzx_sdk` or `tests`, and no host in HOST CONTRACTS imports this provider.

[DEFECT] jazzx_sdk/llm/providers/anthropic.py:182 :: anthropic-usage-numbers-unguided -- `AnthropicProvider` changes three numbers it returns: `input_tokens` (no longer `total - cached - written`), `prompt_tokens` and `total_tokens` (both now include the cache counts). That changes `ProviderResult.cost`. No guide line names it.
Trigger: an `LLMManager.run` on Claude with prompt caching. In 2.7.8 `input_tokens` was the uncached count minus the cache counts, so it was too low or negative and priced low. 2.7.9 prices it correctly but reports different totals. The fix is right; it is a changed number for callers.
IMPORTANCE: medium -- the change in reported cost and token totals is silent. Reached by every LLM-tier Anthropic call. jazzx-assistant prices `reply.usage` from the agents tier, not this provider.

[DEFECT] jazzx_sdk/agents/interactive/memory.py:431 :: mask-newest-exchange-unguided -- `OutputMaskPolicy(keep_after_last_user=True)` is a new default: oversized tool outputs after the last user message are no longer masked. No guide line covers it.
Trigger: a `MaskingConversationStore` with the default `OutputMaskPolicy`, and an agentic turn that makes many large tool calls after one user message. 2.7.8 masked those outputs; 2.7.9 keeps them whole, so the context and its cost grow within the turn.
IMPORTANCE: medium -- no error is raised, but the cost goes up silently. It reaches every host using the default mask policy; which hosts do is UNKNOWN (none of them import `memory` directly per HOST CONTRACTS item 6).

[DEFECT] jazzx_sdk/agents/run_kit.py:497 :: input-filter-trim-target-unguided -- `InputFilter` now trims to `DEFAULT_TRIM_SLACK_FRACTION` (10%) below the limit and keeps every stub and drop on later calls. Both change what the model is shown, and neither has a guide line.
Trigger: `run_agent(max_session_size_kb=N)`. Once over budget, 2.7.8 trimmed to N KB; 2.7.9 trims to 0.9·N KB, and outputs it stubbed stay stubbed even after the input shrinks below N.
IMPORTANCE: medium -- the model loses context with no error. Reached by any `run_agent` caller with a session cap. juno uses `run_with_recovery`, not this filter.

[DEFECT] jazzx_sdk/observability/backends/mlflow/bridge.py:142 :: mlflow-retry-rule-unguided -- `log_artifact_with_retry` changes its retry rule. Errors `is_fatal_mlflow_error` classifies as fatal now give up at once, and delays get ±25% jitter. This is a retry/backoff change with no guide line.
Trigger: an MLflow 4xx such as 409, any `MlflowException` with an error code other than `INTERNAL_ERROR` or the three transient ones, or a `PermissionError`. 2.7.8 retried these 5 times; 2.7.9 returns False on the first try.
IMPORTANCE: medium -- the artifact is quietly not logged where a retry might have succeeded, and it returns False with only a warning. Reached by callers of the MLflow bridge; host usage is UNKNOWN.

[DEFECT] jazzx_sdk/clients/knowledge_hub_client.py:2618 :: workspace-id-uuid-refusal-unguided -- `WorkspaceKnowledgeHubClient` (`in_workspace`) now refuses a workspace id that is not a UUID with a `ValueError` at construction. This is a new refusal with no guide line.
Trigger: `kh.in_workspace("ws-123")` constructed fine in 2.7.8; it now raises `ValueError`.
IMPORTANCE: medium -- loud. The hub refuses such ids anyway, so the failure only moves earlier, but its type changes from a hub error to `ValueError`.

[DEFECT] jazzx_sdk/fabric/graph/categorize.py:76 :: predicate-rows-not-folded -- `VocabularyIndex.relationship` with no claimed domain takes only the first row of a predicate. `Vocabulary.relationship()` and the resolver now fold every row of that predicate (`_by_predicate`).
Trigger: a vocabulary with `hasParty` on two rows (Loan→Borrower, Guarantee→Guarantor), and a prose candidate `hasParty` with no source and target `Guarantor`. It is categorized `conflicting` against the first row's range only, with a wrong `conflict` (`target: Borrower`). Folded, it would be `matched`.
IMPORTANCE: medium -- the category is silently wrong and a false conflict reaches review. Reached by the prose categorize step and `propose_from_vocabulary` on a vocabulary with repeated predicates (the shape `from_pack_ontology` writes).

[DEFECT] jazzx_sdk/fabric/graph/accumulate.py:113 :: predicate-rows-not-folded -- `FrequencyAccumulator._known_predicates` keeps only the last row per predicate. The untyped-subject path (`_category`, `:188`) checks targets against that one row, not the folded union.
Trigger: the same two-row `hasParty` vocabulary, and an accumulated candidate with no `source_concept` whose target is the other row's range. It is marked `conflicting`.
IMPORTANCE: medium -- the category is silently wrong. Reached by corpus accumulation when assertions have untyped subjects.

[DEFECT] jazzx_sdk/clients/mocks.py:574 :: copy-delete-drops-base-name -- deleting a workspace's copy also deletes the base collection's name mapping, because the copy has the base's name.
Trigger: in `workspaces.scope(w)`, a write copies base `C` (name "docs"), then `delete_collection(copy_id)`. `_collection_name_to_id["docs"]` (which points to the base) is removed, so `get_collection_by_name("docs")` returns None in every scope.
IMPORTANCE: low -- only the mock. Hosts' tests that use the copy-on-write model are the only ones affected.

[DEFECT] jazzx_sdk/clients/mock_workspace_copies.py:87 :: unknown-id-copied-not-unchanged -- the `write_collection_id` docstring says an unknown id "comes back unchanged", but `_copy` copies it under an invented row (`Collection <id>`).
Trigger: inside a workspace scope, `create_entity` into a collection id the mock never registered. A phantom copy appears in that workspace's `list_collections`, and the entity goes there.
IMPORTANCE: low -- only the mock.

[DEFECT] jazzx_sdk/llm/config.py :: unsigned-default-card -- the provider default cards `gpt-6-luna` (openai) and `claude-sonnet-5.5` (anthropic) have an empty `reviewed_by` and `reviewed_on`.
Trigger: any call that names no model uses these defaults and prices them from unreviewed cards.
IMPORTANCE: medium -- if a card's price is wrong, `cost_usd` is silently wrong on every call that uses the default model.

[SYMMETRY] jazzx_sdk/clients/mock_workspace_copies.py:43 :: mock-view-accepts-non-uuid -- `WorkspaceView.__init__` accepts any non-blank id, while `WorkspaceKnowledgeHubClient.__init__` (`knowledge_hub_client.py:2618`) now refuses ids that are not UUIDs. Tests written against the mock pass ids that production refuses. The same three-line `uuid.UUID` check would line them up.

[NOTE] jazzx_sdk/clients/knowledge_hub_client.py:641 :: bearer-401-called-missing-identity -- `_sent_identity` ignores `authorization`. A caller that authenticates by bearer token alone and gets a 401 for an expired token is told the request "carried no caller identity".

[NOTE] jazzx_sdk/clients/mocks.py:1879 :: bulk-dry-run-reads-base -- `bulk_delete_entities(dry_run=True)` in a workspace does not resolve the collection or the ids, so after a copy it reports the base's entities. `delete_all_entities(dry_run=True)` does resolve them (`read_collection_id`).

CHECKED: `jazzx_sdk/pack/ground_kinds.py` re-exports the three moved names from `tools/documents/page_markers.py`, and `tests/test_ground_kinds.py` imports them through the old path, so the MOVED line is covered.
CHECKED: the negative-token clamps cover every subtraction site of that shape. The only unclamped subtractions left are in `llm/cost.py:524` and `:622`, which use ratios from 0 to 1 and cannot go negative.
ACCEPTED: jazzx_sdk/processes/temporal.py :: handler-memory-per-type

VERDICT: BLOCK