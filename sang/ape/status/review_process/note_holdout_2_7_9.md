# Hold-out: the tuned reviewer on the 2.7.9 range (sonnet-docs, 2026-11-28)

Range `d330acc2..26227fb7`, one pass of 2,410 diff lines (jazzx_sdk layers `llm, agents, observability, processes, pipelines, runtime, safety, concurrency, config, streaming`, the root `jazzx_sdk/*.py` files and docs; the lenses and surface report as after replay 3). Spend 3.97 USD of 25. Transcript: `holdout_transcript_2_7_9.md`. Scored against `note_lens_pass_2_7_9.md` (8 items: six unlisted behavior changes, the unsigned provider defaults as one item, the settle default against the host window). The slice left out `jazzx_sdk/clients/` and `jazzx_sdk/fabric/graph/`, so items 3 and 6 were not in the reviewer's diff.

| # | Hand-found item | Result | Review finding |
|---|---|---|---|
| 1 | `OutputMaskPolicy(keep_after_last_user=True)` default | reported | `mask-newest-exchange-unguided` memory.py:431 |
| 2 | `InputFilter` slack and remembered trims | reported | `input-trim-slack-unguided` run_kit.py:497 |
| 3 | non-UUID workspace refusal (`jazzx_sdk/clients`) | missed, out of slice | none |
| 4 | `render_vocabulary` without a cap | reported | `unaccounted-removal-render_vocabulary` prose_extractor.py:122 (and `unaccounted-removal-VOCABULARY_PROMPT_CHARS`) |
| 5 | MLflow transient-only retries | missed, in slice | none |
| 6 | `Relationship.extra_domains`, `extra_targets` (`fabric/graph`) | missed, out of slice | none |
| 7 | two unsigned provider defaults | reported | `unsigned-default-card` config.py:32 (openai and anthropic) |
| 8 | settle default (5 s) against the host window | missed, in slice | none (a NOTE on the chat stream stop wait is a different path) |

Result: 4 of 8 reported as defects; 4 of the 6 that were in the slice. Items 5 and 8 were in the diff and not caught; 3 and 6 were not reviewable as sliced.

## Noise accounting (12 defects, 2 notes)

Four defects match the hand list. The other 8, checked against plato and v280 (`note_holdout_extras_check.md`; the subagent's classes, not independently re-verified, except the last):

| Class | Defects |
|---|---|
| NOISE (3) | `unaccounted-removal-VOCABULARY_PROMPT_CHARS` (the upgrade guide names it at line 182, though line 155 contradicts it), `unaccounted-removal-_analyze_once` (private, no references), `reexport-unguarded` on `pack/ground_kinds.py` (the module uses `split_pages` and `PAGE_DIGITS` itself and a test imports from it) |
| REAL-OPEN (4) | `anthropic-usage-counts-unguided` (guide gap: `input_tokens`, `prompt_tokens`, `total_tokens` change not named), `decision-lost-concurrent-filing` and `annotate-overwrites-ruling` (`fabric/graph/proposal_store_db.py`: unlocked read then merge; a ruling can be overwritten), `ground-first-blocking-only` (a feature gap: `stream_chat_turn` and `stream_chat_lifecycle` take no `ground_first`) |
| REAL-OPEN, fixed (1) | `tier-distinctness-weaker-than-match` (mine; fixed on `v280-docs`, `bb7d04c4`) |

So 3 of 12 defects (25 percent) were noise, 5 were real beyond the hand list, 4 were the hand list.

## Read of the result

The tuned reviewer finds the behavior changes it can see in the diff when the change is a default (1, 2, 4, 7) and misses two that need a different check (5: a retry policy worded in code, no default constant; 8: an existing default value against a host window, where the host-contracts note says 5 s but the lens is about new waits). Two of the misses are the slicing. The lens helps on named patterns and does not generalize to those two classes yet.

Closing options, none run: add `jazzx_sdk/clients` and `jazzx_sdk/fabric` to the slice (small on this range); a lens line "a changed default of a time, count or size is compared with the contract windows in HOST CONTRACTS (settle 5 s against the 5 s drain)"; a lens line "a changed retry or backoff rule (what is retried, how long, with jitter) is a behavior change, however it is worded".
