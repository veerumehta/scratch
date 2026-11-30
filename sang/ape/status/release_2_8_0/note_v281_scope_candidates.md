# 2.8.1 scope candidates (sonnet-runtime, 2026-11-29)

A note, not a plan: what 2.8.0 left open by choice, for the owner to pick from when 2.8.1 is scoped. Branch `v281` (worktree `/Users/sangit/src/japes-v281`), cut off plato `3cd82c42`; the bump is its first commit (`ec143c3f`: SDK 2.8.1, Plato and both clients 0.4.1).

## From the 2.8.0 reviews (open by choice)

- `empty-expected-passes-extras` (`evaluation/scorers/split.py`): an explicit `expected=[]` scores 1.0 even when the run split the document, so a gold file that says "this should not split" cannot fail.
- `count-refetches-per-keystroke` (`plato/static/vocabulary.html`): `rvCounts` calls `countWhere` twice and each call lists the whole queue, wired to the `input` event of the floor and ceiling fields.
- `retryable-statuses-dropped-from-client`: `RETRYABLE_STATUSES` is no longer importable from `jazzx_plato_client.client` (it moved to `errors.py`); the upgrade guide does not say so.
- Three test notes: `wall-clock-run-poll` (`tests/plato/api/test_vocabulary_end_to_end.py`) and `finish-poll-bare-numbers` (`tests/server/test_vocabulary_extraction.py`) wait with bare 100 x 0.05 s loops; `private-score-imported` (`tests/test_kg_agent.py`) imports the private `_Score`; and `foreign-id-only-by-shape` (`tests/fabric/graph/test_proposal_id_migration.py`) does not pin a non-prose writer's `prop_` plus 12 hex id being renamed.

## Deferred features

- An untyped answer from the document-kinds route.
- Redaction shapes beyond those 2.8.0 added (Slack tokens and other provider shapes).
- Dropping `reasoning_effort` and `verbosity` from a request only when those parameters appear (a model card or provider that refuses them).

## Not proven

- Migration 0045 on its own and the whole alembic chain (`upgrade head`, `downgrade 0044`, `upgrade head`) on Postgres: the test role cannot create a database or write to schema `public`. Needs a database URL with that right, or a created database.
