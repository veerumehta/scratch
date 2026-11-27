# acra-regen-12: independent-case agreement after the alias, incomplete and typed-prompt changes (2026-11-24)

Author: Virendra Mehta. Trial pack `acra-regen-12`: a copy of `acra-regen-7b`, seed template with 56 reads, types and units (jaci 09e7807), Plato e7861d79, `case_author_instructions` 1.2.0. Code stage only (python_jobs), no alignment: the aligner leaves job-written rules out, so coded share stays 0.412 on `acra-regen-7b`.

## Runs

| run | policy | parts | proposals | cost (USD) | started | finished |
|---|---|---|---|---|---|---|
| `ec1cd3442ad94726a74b206f830e33fe` | acra-standard | 54 | 49 | 0.0942 | 2026-11-23 09:34 | 2026-11-24 00:59 |
| `3e1b442907f546a3a0138e62e9a840e2` | acra-platinum | 38 | 29 | 0.0528 | 2026-11-23 09:34 | 2026-11-23 20:17 |

Total 0.147 USD, inside the user's 0.20 approval. The loop total is about 0.88 of 50 (including the two `acra-regen-11` runs a Plato restart killed, 0.0043 recorded). Wall clock 15 h 25 min and 10 h 43 min on the flex tier; the cause of the length is not checked.

## Independent cases (78 python rules)

Computed two ways, read-only through the service's API, no restart and no write: by hand from the ledger keys, and with `ledger.agreement()` per rule (`local/acra/regen/acra_agreement.py`), summed. They agree exactly.

| | cases | agreed | share | incomplete | dropped for undeclared |
|---|---|---|---|---|---|
| over all cases | 782 | 550 | 70.3% | 68 | not measured |
| over complete cases | 714 | 550 | 77.0% | 68 | not measured |

Dropped-for-undeclared is not measured: Plato ran e7861d79, whose `code.py` has no `independent_case_undeclared` key (it arrives in the 2.7.6 squash), so an absent key means not recorded, not zero. `agreement()` reports 0 for the same reason.

Mismatches 232: wrong verdict 112, unknown 49, incomplete 68, exception 3. Own cases: 62 mismatches (incomplete 29, unknown 29, exception 4); the case total was not summed.

## Comparison

| | agreed / cases | all | incomplete | complete |
|---|---|---|---|---|
| `acra-regen-10` as stored (old semantics) | 312 / 795 | 39% | not a kind then | n/a |
| `acra-regen-10` replayed under today's code (sonnet-runtime, offline) | 385 / 795 | 48% | 300 | 78% (385 / 495) |
| `acra-regen-12` | 550 / 782 | 70% | 68 | 77% (550 / 714) |

Compare by share: regen-12 wrote new cases. The all-cases rise is mostly fewer incomplete cases (300 of 795 down to 68 of 782), which is what 1.2.0 asked for; the complete-case share is level (78% to 77%). Wrong verdicts (112, 14% of cases) are now the largest mismatch kind.
