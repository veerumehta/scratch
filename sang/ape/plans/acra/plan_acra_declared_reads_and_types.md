# plan_acra_declared_reads_and_types

Author: Virendra Mehta · 2026-11-20 · Status: on hold; undeclared names are not the main cause of the low independent-case agreement; no spend, no new round until the mismatch breakdown arrives

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice (what landed, the commit, anything the plan got wrong). Newest line last.

- 2026-11-20 drafted from the acra-regen-8 re-measure. It is slice A4 and A5 of `plan_acra_measured_code_generation_loop.md` made concrete for the fields code writers invent.
- 2026-11-22 acra-regen-10 (seed template, 56 dotted reads, 0.142 USD): independent cases 312 of 795 (39%, before the case-key check), own cases 378 of 427. The undeclared-read count was measured against the wrong list and is withdrawn as a lever; D2 and D4 wait for the read-only mismatch breakdown.

## Goal

A generated rule reads only fields the pack declares, each with a type, so a case author knows what to write and an extraction schema knows what to yield. Today the writer picks its own field names, the case authors then guess their types, and the rule and its cases disagree.

## What was measured (acra-regen-8, seed 0.3.1, no spend for this count)

- 41 of 79 python rules had a stored read outside the template yaml's `reads` list (regen-7b: 39 of 77). That list is the wrong reference: the stored reads are vocabulary-bound (the draft template rebinds `reads` to the chain layers plus aliases, so bare names such as `dscr` and `credit_score` are declared). Against the union of stored reads, case contexts name undeclared fields in about 6 of 78 rules (regen-10). The 23-name sort below is kept as an inventory of names, not as a cause.
- The 23 sort three ways:
  - **In the case schema but not in the template's reads (9):** `ltv_percent`, `cash_in_hand_usd`, `product_type`, `arm_index_type`, `arm_initial_cap_percent`, `arm_periodic_cap_percent`, `arm_lifetime_cap_percent`, `arm_margin_percent`, `subordinate_financing_type`. Declaring them is a template edit; no schema change.
  - **A declared field under another name (6 of the 14 not in the schema):** `amount_usd` and `amount` for `total_loan_amount_usd`, `purpose` for `loan_purpose`, `citizenship` for `citizenship_status`, `occupancy` for `occupancy_subtype`, `dscr` (a derived figure, see below). The writer was not shown, or ignored, the declared name.
  - **Absent from the schema (8):** `credit_score` (the schema has `representative_score`), `application_date`, `last_listed_date`, `closing_date`, `lease_end_date`, `party_type`, `start`, `end`. These need a schema or derived declaration (the extraction-inputs plan) or the job stays uncoded.
- The 72-of-105 count in the baseline note is a different measure (a coded rule reads a field no document yields). It is not what this plan changes first; this plan changes whether a rule names a declared field, which is a precondition for it.

## Where the declaration lives

`jtbd_template.yaml` in the seed pack, one block each, in the file's existing shape:
- `reads:` the dotted field names a rule may read (47 today). Add the 9 schema fields above, and the new raw fields once the schema has them.
- `types:` a type per read (`str`, `int`, `float`, `bool`), generated from `schemas/loan_document_fields.json` by `local/acra/regen/acra_schema_types.py` (44 of 47 typed today; `cltv_percent`, `loan_purpose`, `property_type` need an explicit choice because the schema gives them as a derived field or a union).
- `units:` a unit for each percent or fraction field (3 today).
- Derived figures (`cltv_percent`, `reserves_months`, `dscr`) are declared by the derived-field declarations in the extraction-inputs plan and listed in `reads` under the same names, so a rule reads them as inputs and never rebuilds them.

The schema is jaci-first (sonnet-jaci); the template is mine and follows the schema after each sync.

## How the generator is told to use only declared reads

Today the prompt lists declared reads, but the proposal is kept when a rule reads at least one declared field, and undeclared keys pass into the stored rule (41 rules). Proposed contract, in `pipelines/policy/code.py` (`_checked` and the job path in `JobCodeExtractor`):
1. A rule that reads a key outside `reads` is refused and rewritten once with the declared list and the offending names (the same feedback path as a failed own case).
2. If it still reads one, the job is proposed as not codable with the undeclared names recorded in its `missing_reads`, so the gap shows in the coverage report instead of in a rule that answers unknown.
3. The coverage report counts rules with an undeclared read (target: zero for coded rules).
Open: why an undeclared key reaches the stored `reads` today although `_checked` is meant to refuse it; first thing to read in slice D2.

## Slices

### D1. Inventory and template edit (no spend)
- Add the 9 schema fields to the trial template's `reads`, type them, add units for the percent fields; map the 6 aliases to their declared names in the prompt (the job text keeps the writer's name; the listing carries the declared one).
- Acceptance: regenerating the template block is one script run; a diff against the seed lists every added read.

### D2. Contract in the code path
- Read why undeclared keys survive `_checked`; implement the refuse-and-rewrite and the not-codable outcome above; tests that fail against the old code (a rule with an undeclared key is not proposed as codable). Placement in `pipelines/policy/`, no new module.
- Needs sonnet-runtime to restart Plato when no run is active.
- Acceptance: a unit test with a stub writer that returns an undeclared read once, then a declared one.

### D3. Report
- Coverage report line: coded rules with an undeclared read; the baseline script lists the names.
- Acceptance: the count on a stored run equals the one this plan quotes (41 of 79 for regen-8).

### D4. Measuring round
- Code stage only on a copy of the current trial pack (the `acra_remeasure_cases.py` path), with the declared reads, types and the contract. Cost: the code stage was 0.146 USD for the last re-measure (standard 0.092, platinum 0.054), so about 0.15 to 0.20 USD with a possible retry of failed parts; add about 0.03 USD for an alignment retry and about 0.06 USD if the jobs are extracted again. A full regen is about 0.45 to 0.60 USD. Expected wait: an hour or more on the flex tier.
- Report: rules with an undeclared read (from 41 of 79 toward zero for coded rules), independent-case agreement (47% now), writer's own-case agreement (89% now), coded share on the same denominator, and the jobs that moved from coded to not codable because a field is missing (those are the schema work, not failures).
- Needs the user's typed figure before it runs; ledger against the 50 USD ceiling is about 0.42 USD so far.

## Not in this plan

- Adding raw fields to the schema or document types (extraction-inputs plan, sonnet-docs and sonnet-jaci).
- Widening the std helpers to read text (decided number-only).
- A cases-only measure and the three stored mismatch counts (SDK change, sonnet-runtime).
- Open schema question (for a later round): code and cases use `party_type` (INDIVIDUAL or ENTITY) where the schema has `Borrower.entity_type` (compared with lowercase `individual`). It is not a declared read; a name alias would not align the values. Decision 2026-11-22: `aliases.yaml` stays Acra's real terms, so no `amount` alias; `amount` is a normalizer matter.
