# Hold-out re-run on the 2.7.9 range (sonnet-docs, 2026-11-28)

Same range as `note_holdout_2_7_9.md` (`d330acc2..26227fb7`), after three closing changes: `jazzx_sdk/clients` and `jazzx_sdk/fabric/graph` added to the slice, a lens line comparing changed time, count and size defaults with the HOST CONTRACTS windows, and a lens line making a changed retry or backoff rule a behavior change. 4,214 diff lines in 2 slices; spend 2.52 USD of 25. Transcript: `holdout2_transcript_2_7_9.md`. 14 defects, 2 notes.

| # | Hand-found item | Run 1 | Run 2 |
|---|---|---|---|
| 1 | mask policy default | reported | reported `mask-newest-exchange-unguided` |
| 2 | InputFilter slack and remembered trims | reported | reported `input-filter-trim-target-unguided` |
| 3 | non-UUID workspace refusal | missed (out of slice) | reported `workspace-id-uuid-refusal-unguided` |
| 4 | `render_vocabulary` without a cap | reported | reported `unaccounted-signature-render_vocabulary` |
| 5 | MLflow transient-only retries | missed | reported `mlflow-retry-rule-unguided` |
| 6 | `Relationship` extra_domains and extra_targets | missed (out of slice) | not reported as a guide gap; two defects on the multi-row consequence (`predicate-rows-not-folded`) |
| 7 | unsigned provider defaults | reported | reported `unsigned-default-card` |
| 8 | settle default against the host window | missed | reported `run-settle-equals-host-grace` |

Run 2: 7 of 8 reported as defects (run 1: 4 of 8, 4 of the 6 in slice). Gate (at least 7 of 8): met.

## Noise accounting (14 defects)

- 7 match the hand list (items 1, 2, 3, 4, 5, 7, 8); the render_vocabulary item also raised the matching signature defect.
- NOISE (2): `unaccounted-removal-VOCABULARY_PROMPT_CHARS` (the upgrade guide names it), `unaccounted-removal-_analyze_once` (private, unreferenced). Same two as run 1.
- REAL, beyond the list (5): `anthropic-usage-numbers-unguided` (guide gap, found in run 1 as well), `predicate-rows-not-folded` in `fabric/graph/categorize.py` (medium: a predicate with several rows is matched against the first row only, so a two-row `hasParty` filed against the second target conflicts) and in `fabric/graph/accumulate.py` (medium: `_known_predicates` keeps the last row, same error), `copy-delete-drops-base-name` (low, mock knowledge hub; reached by local mode) and `unknown-id-copied-not-unchanged` (low, a mock docstring that is wrong). Classes are a subagent's. It reported reproducing the two `predicate-rows-not-folded` defects (a two-row `hasParty`, Loan to Borrower and Guarantee to Guarantor, with target Guarantor is filed conflicting against Borrower; `Vocabulary.relationship` folds the rows, the index and the accumulator do not) and that the two mock defects are reached by local mode (`plato/wiring/local.py`, `server/mock_knowledge_hub_app.py`) as well as test doubles. Its evidence file was not written, so these are its report, not checked by me.
- Noise rate: 2 of 14 defects (14 percent); gate (at most 25 percent): met.

## Variance between the two hold-out runs

Run 1 (narrow slice, earlier lenses): 12 defects, 3 noise (25 percent), 4 of 8 items. Run 2 (wider slice, two more lens lines): 14 defects, 2 noise (14 percent), 7 of 8. Both ran the same model at the same effort, so the gap mixes the lens and slice changes with run-to-run variation; with one run each it cannot be separated. The same two noise defects appeared in both, which suggests they are stable, not random. Items 1, 2, 4 and 7 were reported in both runs; 3, 5 and 8 are the ones the added slice and lens lines moved. Item 6 stays unreported as a guide gap in both.

## Still missed

Item 6: nothing in either run says that `Relationship.extra_domains` and `extra_targets` are new and need an upgrade-guide line; run 2 found a bug of the same feature instead. Not a defect class a changed-default lens reaches (a new optional field is additive). If wanted: a lens line "a new field on a persisted or wire type that changes what a single row can mean (several domains, several ranges) needs a guide line even when additive".
