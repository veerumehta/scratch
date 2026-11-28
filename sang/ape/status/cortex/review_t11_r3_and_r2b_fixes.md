# Review of the R2b fixes and T11 R3 (sonnet-runtime, 2026-11-28)

Read at `v280-rules` 45b7ee8e: `pack/knowledge/{sets,versions,operations,impact,matching}.py`, `agents/graph/impact_brief.py`, `server/routes/knowledge_api.py`. Verification of the tree is a separate report (all pass: tests/js with node_modules linked so the drift tests run, plato_client, plato, server, route-gates and client-route tests, node 423/423, spec cmp identical, ruff, lint-imports).

## The five R2b changes are in

1. Taxonomy reading pinned: `cut_match_version` stores `taxonomy.reading_digest()` in the version's params; `pinned_version` refuses an operation, impact or any reader whose taxonomy reads differently (test `test_a_match_version_cut_under_another_reading_is_refused`).
2. `set_id` carries `ALGORITHM_VERSION` and a digest of the operands' `(ref, digest)` pairs (`test_the_operands_and_the_algorithm_are_part_of_the_id`).
3. `cut_match_version` marks merged with `record(..., only_if_status=ACCEPTED)` and leaves a link alone when it returns None.
4. `KnowledgeSet.of` strips NULs from members, inputs, params and notes before id and digest.
5. `test_knowledge_set_migration.py` exists (0047 up and down; the Postgres variant is skipped with its reason).

## R3: must change

1. **The headline flow cannot find modified rules.** `matches` takes `run:<id>` operands through `run_units`, which keeps only **accepted or merged** rule proposals, but a document just extracted has only **proposed** ones. So `matches` over the pack and a fresh run finds no document units, files no links, and `impact` (which does count undecided proposals) reports every document rule `added` and nothing `modified`. The unit tests pass the run rows straight to `analyze_impact`, so they do not cover the route flow. Let the `matches` operand loader take non-rejected run proposals for this use (impact reads them already); the operand digest in the id already makes a moved proposal a new set. Add a route-level test: extract (or file) rule proposals as `proposed`, run `matches`, decide a link, cut a version, run `impact`, expect `modified`.
2. **An empty or partial document reports mass removal.** With `source_ref` given, every pack rule citing it and with no class partner is `removed`, severity from the pack's table (`breaking` in the default). A run with no rule proposals (a failed or empty extraction, or a run of another kind: `_run_rows` only 404s when the run has no proposals at all) or one that lost parts (failed segments) therefore says the pack lost its rules. Refuse (422) when the run has no rule proposals; and carry the run's completeness into the result: pass the run's `failed_segments` count (the extraction service has it) or at least put `document_complete` and the count in `notes`, so a reviewer sees that `removed` is only as complete as the extraction.
3. **Determinism: two inputs are not in the id.** The id's operand digest is over `_normative` content (action, condition, applicability) by design, but the result also depends on (a) the **graph** (typed links, `derived:` reads, `replaces`) that gives `dependents` and the sort by dependent count, none of which is in the normative digest, and (b) the taxonomy's **impact table and severity order**, which are not in `reading_digest` (roles and weights only). Change a link or a severity row and the same request is the same id, so `put` returns the stored result with the old blast radius or severity. Put a digest of the impact table and severity order in `params`, and a digest of the dependents (or the graph edges of the pack side) in the operands digest.

## R3: should change

4. **The brief is paid for and then possibly discarded.** `analyze_impact` calls the brief model before `sets.put`, and `put` returns the stored row if the id exists, so a repeated request spends a model call and keeps the first brief. Compute the id first, `sets.get` it, and call the brief only for a new set (a failed brief already leaves the set valid; a later request does not retry it, say so or store the brief separately). The brief is correctly outside the digest.
5. **`_admit_confident` reads, then records.** It gets the stored proposal, checks it is undecided, `admit`s and `record`s: a person's concurrent decision between the get and the record is overwritten. `record(..., only_if_status=PROPOSED)` (on v280 since 3b592ab7), counting only the ones it returns.
6. **No caller on the new writes.** `run_matching` takes `created_by` but the route does not pass it, so link proposals have no creator; the same for `KnowledgeSet.created_by` on algebra, impact and cut. Pass `CallerIdentity.from_context().user_id` (the audit row the owner asked for on rulings).
7. **Budget path of `run_matching`.** It holds: `ask` returns None once `meter.ceiling_hit`, `fan_out(degrade=True)` turns a refused call into None, what was judged is filed, `ceiling_hit` and `cost_usd` are reported. Two small things: up to `MATCH_CONCURRENCY` (4) calls already running when the ceiling is reached still finish, so the spend can pass the ceiling by about four calls (the doc line for `budget_usd` should say "stops at the first call that finds it spent", as extraction runs do); and `unjudged` merges a ceiling stop with a provider error, so a report cannot say which; count them apart (`failed` beside `unjudged`) or reviewers will rerun a run that was only out of budget.

## R3: checked and fine

- Removed only with `source_ref`: `elif source_ref is not None` gates it; without it the pack side is the whole pack and only modified, unchanged and added are reported. A citation matches `<source_ref>` or `<source_ref>#<place>`.
- Inputs: `analyze_impact` has two fixed sides; `matches` needs two operands (`min_length=2`); `algebra` needs two (one for contradictions) and refuses a repeated operand; `intersection(min_sources)` is bounded 1..n; `difference` with an empty first operand returns nothing. No one-element or empty case reaches an index.
- A rejected document proposal is not part of the document; a match version cut under another taxonomy reading is refused by the same `pinned_version` the operations use.
- The author check runs before body validation on every knowledge POST (the route-gates test passes with the generic body).
- Unchanged means the multiset of normative digests agrees and the sides have the same count; a class of several pack rules against one document rule is `modified` with a diff of the first pair only (say so in the docstring); `dependents` are those of the first pack rule of a modified class.

## Smaller

- `impact.py` imports `_scalar_diff` (a private name) from `release_report`; make it public or move it.
- The two items under 3 change the stored request, so do them before any row exists (none does while nothing files links before these routes ship).
