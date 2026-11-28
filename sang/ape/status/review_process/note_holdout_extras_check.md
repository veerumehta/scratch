# Holdout extras check (2.7.9 range)

Checked against `/Users/sangit/src/japes-v280` and `plato` (2.7.9 tip). The cited files are identical at both refs unless noted.

| Slug | Class |
|---|---|
| unaccounted-removal-VOCABULARY_PROMPT_CHARS | NOISE (with a wording nit) |
| unaccounted-removal-_analyze_once | NOISE |
| reexport-unguarded | NOISE |
| anthropic-usage-counts-unguided | REAL-OPEN (guide gap) |
| decision-lost-concurrent-filing | REAL-OPEN |
| annotate-overwrites-ruling | REAL-OPEN |
| ground-first-blocking-only | REAL-OPEN (feature gap) |

## unaccounted-removal-VOCABULARY_PROMPT_CHARS: NOISE
- The guide does name the removal: `docs/UPGRADING_2_7_8_AND_2_7_9.md:182` ("`prose_extractor.VOCABULARY_PROMPT_CHARS`, removed"), which is also in the plato copy.
- Nit: line 155 of the same guide says "removes no public name", which contradicts line 182. Fix the wording at line 155.
- No host imports the constant (reviewer's own grep).

## unaccounted-removal-_analyze_once: NOISE
- `_analyze_once` is a private method with no references in `jazzx_sdk/` or `tests/`.
- `_begin` is called at `docintel_azure.py:338` and defined at `:351`, on both refs.

## reexport-unguarded: NOISE
- `ground_kinds.py:30` is not only a re-export. `split_pages` (line 101) and `PAGE_DIGITS` (line 104) are used in the module.
- Only `PAGE_MARKER` is unused, and nothing in `jazzx_sdk/` or `tests/` imports it from `ground_kinds`.
- A lint cleanup that drops it breaks nothing.
- `tests/test_ground_kinds.py:268` already imports `split_pages` from `ground_kinds`.

## anthropic-usage-counts-unguided: REAL-OPEN (guide gap)
- Code: `jazzx_sdk/llm/providers/anthropic.py:183-205`.
- 2.7.8 (`d6227d5f`) reported `prompt_tokens=total_input` and `input_tokens=total_input-cached-written`, so it subtracted the cache counts from an already-uncached figure.
- 2.7.9 reports `input_tokens=total_input` and `prompt_tokens=total_input+cached+written`. `total_tokens` follows `prompt_tokens`.
- Trigger: any `LLMManager` call on Anthropic with `cache_read_input_tokens > 0` now shows a larger `prompt_tokens` and `total_tokens`, a non-negative `input_tokens`, and a higher `ProviderResult.cost`.
- The guide (`UPGRADING_2_7_8_AND_2_7_9.md`, and `UPGRADING_2_8_0.md` has no such lines either) does NOT name the change in `input_tokens`, `prompt_tokens` or `total_tokens`.
- Lines 47-58 cover only per-request cost and `estimate_cost`. Line 56 mentions `prompt_tokens`, but only as what `compute_cost` reads.
- The fix is a guide line. It is a bug correction, so the code stays.

## decision-lost-concurrent-filing: REAL-OPEN
- Code: `jazzx_sdk/fabric/graph/proposal_store_db.py:77-86` on plato, `:90-100` in v280 (the v280 file adds the run-archive code).
- `put_set` does `s.get`, then `_observed`, then `s.merge`, with no row lock, version check or retry.
- Trigger: Plato's review route calls `record(P, accepted)` between `put_set`'s `get` and its commit (READ COMMITTED). The `merge` then writes the stale `proposed` status over the ruling.
- A first filing of one new id from two writers, both reading None, ends in an `IntegrityError` that nothing catches.
- Nothing else in the file serializes writes, and the in-memory store has no lock either.
- The only serialized sibling is `agents/definition_store_db.py:88-107`. It uses a per-name `asyncio.Lock`, `with_for_update=True` on `s.get`, and an `IntegrityError` retry. That shape was added in 2.7.9.
- The same unlocked read-then-merge shape also exists in `DbProposalStore.record` (v280 `:102-108`, plato `:90-96`) and in `evaluation/experiment/experiments_db.py:180,200`. Those `merge` calls were not checked for a prior read.

## annotate-overwrites-ruling: REAL-OPEN
- Code: `proposal_store_db.py:98-107` on plato, `:111-120` in v280.
- Same shape: `s.get`, then `_annotated`, then `s.merge`, with no lock.
- Trigger: a `record(P, rejected)` that commits between `annotate`'s get and its commit is overwritten with the pre-ruling status.
- Fix both with `s.get(..., with_for_update=True)` in the same session. `record` should get it too, since the family is unlocked read-then-merge.
- `fabric/db/locking.py:55` already has a `with_for_update` helper to use.

## ground-first-blocking-only: REAL-OPEN (feature gap, not a regression)
- Code: `jazzx_sdk/pipelines/chat/engine.py:1093`, `pipeline = pipeline_for(components, turn)`, hardcoded in `_run_streaming` (defined at `:1056`).
- `stream_chat_turn` (`:985`) and `stream_chat_lifecycle` (`:1033`) take no `ground_first` or `pipeline` parameter.
- The blocking `run_chat_turn` (`:886`) takes `pipeline`, and the default at `:948` is `pipeline_for(components, turn)`. A blocking host passes `pipeline_for(components, turn, ground_first=True)`.
- Trigger: a streaming host whose gate reads the grounded context cannot run `ground` before `gate`.
- It is the same at plato and in v280. Neither guide mentions it.
