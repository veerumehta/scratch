# Replay scoring against the 12 PR #134 inline comments (sonnet-docs, 2026-11-28)

Scored from the existing transcripts, no new replay and no provider call. Comments: `pr134_inline_comments.md` (12 comments, each by file and line). Replay 1: `.reviews/20261128T062357Z-57236.md`. Replay 2: `replay2_transcript_2_7_8.md` (same folder as this note). Both ran the 2.7.8 range `d330acc2^..d330acc2`, sliced to `jazzx_sdk/{llm,agents,observability,processes,pipelines,runtime,safety,concurrency,config,streaming}`, the root `jazzx_sdk/*.py` files and the docs. Replay 1 ran the first lens prompt; replay 2 added the private-member surface lines, the surface report to slice 1 only, the unsigned default cards input and the poll and clamp lens lines.

Reported = the review's own [DEFECT] names the comment's finding. Partly = a list item inside another defect, a [NOTE], or the same area with a different gap.

| # | Comment (file:line, class) | Replay 1 | Replay 2 |
|---|---|---|---|
| 1 | `agents/interactive/agent.py:67` settle wait inside a host cancel window (High) | reported: `settle-wait-in-host-cancel-budget` agent.py:1689 | reported: `settle-wait-eats-host-grace` agent.py:1690 |
| 2 | `failures.py:150` paging tokens scrubbed (High) | reported: `paging-cursor-field-redacted` failures.py:150 | reported: `page-token-field-scrubbed` failures.py:150 |
| 3 | `llm/providers/openai.py:460` `estimate_cost` removed from four providers (High) | reported: `provider-cost-silently-zero` (and `unaccounted-removal-estimate-cost`, `estimate-cost-silently-zero`) | reported: `estimate-cost-silently-zero` base.py:164, `unaccounted-removal-estimate_cost` |
| 4 | `docs/ARCHITECTURE.md:203` 83 modules moved without aliases (Medium) | reported: `unaccounted-removal-moved-modules` and five per-package defects (server 24, pack 42, evaluation 7, agent adapters 8, root 3) | partly: only a [NOTE] `scratch-scripts-old-paths` (stale old-path imports); no defect for the moves |
| 5 | `llm/__init__.py:56` `RetryConfig` and `RetryStrategy` dropped (Medium) | reported: `unaccounted-removal-retryconfig` (llm/__init__.py:54, llm/routing.py) | reported: `unaccounted-removal-RetryConfig` |
| 6 | `llm/manager.py:336` Fireworks id refused (Medium) | reported: `fireworks-refusal-unguided` manager.py:335 | partly: a line inside the `behavior-changes-unguided` defect |
| 7 | `agents/service.py:63` private provider slots gone (Medium) | missed (the script skipped underscore names) | reported: `unaccounted-removal-private-slots` service.py:1, ten members |
| 8 | `llm/config.py:34` Gemini default on an unreviewed card (Medium) | partly: `gemini-default-unguided` (default change with no guide line; the unsigned card is not named) | reported: `unsigned-default-card` config.py:34 (also the openai and anthropic defaults) |
| 9 | `agents/interactive/memory.py:40` a noqa re-export is the only thing keeping the old path (Medium) | missed (the review read the re-export as proof the path still works) | missed (same, as a CHECKED line) |
| 10 | `agents/interactive/stream_hooks.py:150` `usage()` prices per request (Medium) | reported: `per-request-cost-unguided` stream_hooks.py:148 | partly: a line inside the behavior-change defects; the separate defect `downgrade-priced-on-totals` metering.py:99 is a different gap |
| 11 | `processes/temporal.py:294` extra query on every status poll (Medium) | missed | partly: [NOTE] `waiting-query-on-poll-path` docs/PROCESSES.md:48 (it judged "no host imports processes") |
| 12 | `agents/adapters/anthropic_gateway.py:515` negative per-request `input_tokens` (Medium) | missed | partly: [NOTE] `input-split-clamp-family` openai.py:87 lists sibling clamps but not the gateway site |

## Result

| | reported (defect) | partly | missed | gate (at least 10 of 12 reported) |
|---|---|---|---|---|
| Replay 1 | 7 (1, 2, 3, 4, 5, 6, 10) | 1 (8) | 4 (7, 9, 11, 12) | not met |
| Replay 2 | 6 (1, 2, 3, 5, 7, 8) | 5 (4, 6, 10, 11, 12) | 1 (9) | not met |

Separate findings inside the comments: comment 3 holds four (one `estimate_cost` per provider), comment 4 five path groups (server, pack, evaluation, agents, root modules), comment 5 two names (`RetryConfig`, `RetryStrategy`) and their two methods, comment 7 four private members. Replay 1 reported all of those groups (it reported the module moves per package); replay 2 reported comments 3, 5 and 7 whole and the module moves not at all as defects.

The gate is defined as an own [DEFECT] per comment, so a list item or a note counts as partly.

## What would close it, before any replay 3

The four lens and pointer changes already made after replay 2 (not yet exercised): each changed default, refusal or number is its own [DEFECT] (closes 6 and 10); unsigned default cards by script (8, held); poll-path lens line (11, partly). Still open:

1. **Module moves (4).** Replay 2's slice 1 held the full surface report and still raised no defect: the review treated the moves as covered by the blanket no-alias rule in `docs/ARCHITECTURE.md`. Add to the surface paragraph: "a MODULE REMOVED line is a [DEFECT] unless the old path still imports, or this diff's own guide lists the old path and its replacement; the rule in docs/ARCHITECTURE.md allows no alias only when a release note lists each new path, and a gitignored note does not count". One defect per package group, not one per line.
2. **Compatibility re-export kept by a noqa (9).** New lens line: "a name kept importable from an old path only by a re-export (often `# noqa: F401`) needs a comment naming it as the kept path and a test that imports it from both locations; a missing test is a [DEFECT], so a lint cleanup cannot remove it". Both replays read the re-export as the cure; the finding is the missing guard.
3. **Own-poll path (11).** The poll lens line says a read path a host polls; the review answered that no host polls. Change it to: "a read path any caller polls counts, including the SDK's own wait (`wait_for_process` polling `status`); a new query on it that can wait a full timeout is a [DEFECT] unless the diff caches the 'query unsupported' answer or gates it".
4. **Clamp family (12).** The family lens listed sibling clamps in a NOTE but not the unguarded site. Change it to: "list every site of the pattern with its state; each site still open is its own [DEFECT] naming file:line (here `anthropic_gateway.py` subtracting two cache buckets with no floor), not a note about the family".
5. **Private slots (7), held by the private-member lines** (reported in replay 2).

With 1 to 4 plus the earlier four changes, the table above would have 12 reported if the reviewer follows the new wording; that is a prediction, not a measurement. One replay (about 13 USD on this slice) would test it.
