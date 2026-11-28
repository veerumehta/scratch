# 2.8.0: what must be true before the squash and the tag (sonnet-runtime, 2026-11-28)

Status when written: `v280` is 78 commits over `plato` (the SDK 2.8.0, Plato 0.4.0 and both clients 0.4.0 bump is its first commit). Nothing here is pushed, squashed or tagged by me; the coordinator squashes with the script, the owner pushes and tags. Each line says who does it and how it is known to be true.

## 1. Branches that must be merged into `v280` first

| Branch | What | Owner | Known state |
|---|---|---|---|
| `v280-ui` (sonnet-ui) | T9 client quality, T10 Plato page mirrors, the 2.8.0 upgrade note's client and page sections | sonnet-ui | merging v280 (3e26ba77) now; its `tests/test_plato_client_routes.py` dummy for `files` is also on v280 (my commit) |
| `v280-rules` (sonnet-packs) | T11 R1 to R3 (typed rules, links, `knowledge_set`, migration 0047) | sonnet-packs | R2a, R2b built on it; verified at e77ccd6e (below) |
| `v280-docs` (sonnet-docs) | picked: 4829be37, 480d7baa, b30524b4, a1704fea, 158ba6bc, 2231b22e, d8df5d33, 2f6a5a8d. Not yet picked: c754c489, 86131a4e (Concept, Relationship, TypeRef contract notes: pick when `v280-ui`'s contract code is in v280), 2ff5ce2c (mock hub), bb7d04c4, 98010f36 | sonnet-runtime picks | check each commit's text claims code that v280 has |
| `plato` | `git merge plato` again if the PR #135 record moved plato | sonnet-runtime | content-neutral expected; confirm an empty diff |

After the last merge: re-run section 3 on the final tip, not on an earlier one.

## 2. Things that need a machine or a person I do not have

1. **Postgres, :55432 (owner starts it).** Run on it: `tests/fabric/graph/test_proposal_store_concurrency.py` (the interleave tests are parametrized for Postgres and are named as skipped with their reason until `JAPES_TEST_POSTGRES_URL` is set; the migration test `test_the_revision_migration_applies_and_reverses_on_postgres` likewise), `tests/test_proposal_store.py`, and `knowledge_set` tests from `v280-rules`. Migrations **0045 (proposal_run_archive), 0046 (proposal_revision), 0047 (knowledge_set)** must apply up and down on Postgres, not only SQLite (alembic upgrade head on an empty database, downgrade to 0044 and up again, on a database that already holds proposal rows for 0046). This is where the proposal-store compare-and-swap is meant to be proven; the SQLite run proves the logic, not the concurrency of a real server.
2. **`rdflib` (the `ontology` extra).** The shared venv does not have it, so the ontology-file route tests, the read and export route tests and `tests/fabric/graph/ontology_io` skip there. Run them once in an environment with `pip install ".[ontology]"` (K9's venv has rdflib 7.6; a throwaway venv is enough) and report the counts.
3. **`npm install` in `js/plato-client`** in the tree that is squashed, so the four tests that skip without `node_modules` run (the committed-spec drift test and three contract tests); then `npm run gen`, `typecheck`, `test`, and a `git diff` showing the spec and types did not move.
4. **Spend and acceptance.** K9's live acceptance run needs the owner's typed spend figure (T7 gate); nothing in the release depends on running it, but the T7 claim does.
5. **Owner decisions still open:** (a) whether any deployed Plato holds rulings on proposals filed before 2.8.0 under a name with capitals or punctuation (their ids change once; a re-key migration is about 150 lines if yes: sonnet-runtime builds it only on a yes); (b) the upgrade path for hosts still on 2.5.7 to 2.7.7 (guide only, or alias modules); (c) the deployed Plato's `PLATO_AUTH_MODE=headers` and `PLATO_AUTH_SERVICE_TOKENS` values (tokens are a secret; the front end and Plato must agree) before k9-ui is repointed.

## 3. Checks on the final tip (one suite at a time, alone; private `--basetemp`; remove `/private/tmp/pytest-of-*` after)

1. Full 8 shards: `scripts/local/suite_shards.sh run 8` with every `*_API_KEY` stripped (`env -u ...`), from the `v280` worktree with the shared venv and `PYTHONPATH` set. Compare with the last full green (604fa75e: 14,909 passed); the count should be higher by about the new tests (about 300 from this window plus T9, T10, T11). Any failure is read, not rerun blind.
2. Targeted, because the privacy plugin refuses some runs over client and route test files in this environment and the shards may hide a skip: `tests/js` (needs node_modules), `tests/plato_client`, `tests/test_plato_client_routes.py` (the route-to-method test: a new public client method needs a dummy argument for each parameter name that is a list, in `DUMMY_BY_NAME`; this is where `files` failed), the drift and version tests, `-k test_plato_guide` (every doc in `docs/` must be named in the plato guide: `UPGRADING_2_8_0.md` is).
3. `ruff check`, `lint-imports` (6 contracts), `check_attribution.py` (every new code file's `Author:` line), `check_us_spelling.py`, and no em-dash (`dedash.py` with a hand mapping if one slipped in). The pre-push check is the coordinator's and the owner's to run, not mine.
4. Skips are read once: a skip that names a missing extra or service is accepted and listed in the release note; a skip that names nothing is a finding.

## 4. Review passes (T8 item 8 applied to ourselves)

1. A fresh full-range adversarial review from `/Users/sangit/src/japes-review` on the final tip (`git checkout --detach <tip>`, `REVIEW_UPSTREAM=refs/heads/plato`, `REVIEW_MAX_USD=25`): fix or close in `accepted.md` every finding; a `high` is fixed, never closed.
2. The other engine once (`REVIEW_ENGINE=codex`), same range.
3. The lenses (public surface, consumer imports, behavior-change inventory, rule widening, family enumeration) replayed over the 2.8.0 range, with the two habits added this window: every new multipart route gets an empty, a one-part and an unknown-name case; every behavior change a host can see has a line in `UPGRADING_2_8_0.md`.

## 5. Documents that must be true at the tag

- CHANGELOG `[2.8.0]` is complete (sonnet-runtime entries are written per ticket; sonnet-ui, sonnet-packs and sonnet-docs add their own), dated by the coordinator, with the line counts the habit asks for.
- `docs/UPGRADING_2_8_0.md` carries an entry for each breaking change and each behavior change a host can see; names are checked against code (done once for T1 to T5 on 2026-11-28; re-check after `v280-ui` and `v280-rules` land).
- README names the current version; the plato guide lists every doc (test above).
- Known gaps stated in the release note, not hidden: held release by the dependency owner in their own review (decision 4 route b, with the owner); K5 ontology model (multiple parents, `equivalentClass`, `inverseOf`; reported as loss on read); stored document ids as extraction input (uploads only); `flex_fallback_after` and `step_models` do not apply to a vocabulary run (refused with a 422); the Python `contracts.ExtractionRun` must name the new run fields (`layers`, `document_kinds`, `by_category`, `by_kind`, `vocabulary_report`): sonnet-ui; T6 phases 2 to 4 closed as the library path; the T11 review page section and R3 may move to 2.8.1.

## 6. Release flow (unchanged)

Coordinator squashes `v280` onto local `plato` with the script and the headline (`v2.8.0 (plato v0.4.0): ...`, topics short); the owner pushes; plato to dev PR; tree-preserving record merges on dev and plato; dev to main PR; the tag only after the owner's go. Before "ready to push": open Dependabot alerts on `main` (`gh api repos/JazzX-LLC/japes/dependabot/alerts -q '.[] | select(.state=="open")'`). After the PR merges, `git merge plato` into any branch still open (`v281` if cut).

## 7. What I will do on request

Build the id re-key migration if (a) is yes; run section 3 items 1 and 2 and the review of section 4 on the tip when told (alone, with cleanup); write the release-note section for the runtime items from my CHANGELOG entries; merge or pick the branches in section 1 as they arrive.
