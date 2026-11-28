# Merge plan into `v280` (sonnet-runtime, 2026-11-28). Nothing is merged until opus-xrepo confirms.

## What each branch is (checked with `git rev-list`, `git merge-tree`, nothing written)

| Branch (worktree) | Relative to `v280` | Notes |
|---|---|---|
| `v280-rules` (`japes-v280-rules`) | 24 ahead, **0 behind**: a straight fast-forward of `v280` | T11 R1 to R3 (typed rules, links, migration 0047, match/algebra/impact routes, clients); it already contains `v280`'s `only_if_status`, route-gate fixes, parity contracts; verified at 45b7ee8e and re-verified at bca61d26 (all suites pass, spec identical) |
| `v280-ui` (`japes-v280-ui`) | 24 ahead, 5 behind | T9 client quality (sync facade, error classes, typed contracts incl. `Concept`/`Relationship`/`TypeRef`, `ExtractionRun` fields), T10 Vocabulary page, upgrade-note sections |
| `v280-ui2` (`japes-v280-ui2`) | 33 ahead of `v280-ui`, 24 behind it; it merged `v280-rules` but **not** `v280-ui` | the Knowledge page plus `184ae5ce` (client contracts for the knowledge views) and one warning commit; branch it off `v280-ui` order below |
| `v280-docs` (`japes-v280-docs`) | 1 commit not yet in `v280`: `c754c489` (the `Concept`, `Relationship`, `TypeRef` contract note); the other five were already picked under other hashes | `c754c489` conflicts in `docs/UPGRADING_2_8_0.md` with what `v280-ui` wrote |
| `v280-review` | 1 commit, `4209e1b4`: a test that each provider's default model card is signed, with **two named defaults allowed until the owner signs** | owner item: sign those two cards, then the allowance goes |

`git merge-tree` of the whole sequence below: no text conflicts, except `c754c489` against `docs/UPGRADING_2_8_0.md`. **Text-clean is not enough here**: each of `v280-rules`, `v280-ui` and `v280-ui2` regenerated `js/plato-client/openapi/plato.openapi.json` and `src/generated/plato.ts` against its own tree, so the merged files can be textually clean and still stale. The regenerate step is therefore part of the plan, not an afterthought.

## Order

1. **`v280-rules` into `v280`** (fast-forward; no merge commit, the history is a straight line of sonnet-packs' commits on top of `v280`'s). Then, on `v280`: `npm run gen` in `js/plato-client`; the spec and types must not move (`git diff --stat` empty). Run section "After each step".
2. **`v280-ui` into `v280`** (a merge commit `Merge v280-ui into v280`). Overlap with step 1: `jazzx_plato_client/_authoring.py` and `contracts.py` only, merged clean. After the merge: the union of the `DUMMY_BY_NAME` entries in `tests/test_plato_client_routes.py` must cover every list-valued parameter name of the knowledge client methods (`operands`, `inputs`, `types`, plus `files` and `documents`); regenerate the spec and types; `tests/plato_client/test_canonical_contract_parity.py` and the typed-contract tests of `v280-ui` must both pass.
3. **`v280-ui2` into `v280`**: it carries `v280-rules` already, so after steps 1 and 2 its new work is the Knowledge page, `184ae5ce` and the warning commit. Overlap with step 2: none by file. Regenerate; the page's static files are listed by the plato guide test (`-k test_plato_guide`: every page and doc must be named).
4. **`v280-docs` `c754c489`**: cherry-pick last, after `v280-ui` (the contracts it describes exist then). On the `UPGRADING_2_8_0.md` conflict keep `v280-ui`'s text where it already says the same, and add only what is missing; do not duplicate the paragraph.
5. **`v280-review` `4209e1b4`**: pick last. It adds a test that fails until the two named defaults are signed or listed: it is green as committed (allowance), so it does not block; keep the allowance in the release note as an owner item.
6. `git merge plato` if `plato` has moved (the PR #135 record); expect an empty diff. Then the full run (below).

## After each step (one suite at a time, private `--basetemp`, remove `/private/tmp/pytest-of-*`)

- `cd js/plato-client && npm run gen && git diff --stat` (empty), `npm run typecheck`, `npm test` (423 at v280-rules; the count only grows).
- `scripts/export_plato_openapi.py <tmp>` then `cmp` against `js/plato-client/openapi/plato.openapi.json` (identical).
- `tests/js` (needs `node_modules`; link or install it, or the four drift and contract tests skip), `tests/plato_client`, `-k "every_client_call or every_caller_facing or every_write_is_refused or migration"`, `tests/plato`, `tests/server`, `-k test_plato_guide`.
- `alembic heads` shows one head, `0047_knowledge_set`; `ruff check`; `lint-imports` (6 contracts).

## Things that must be written before the squash (none of the branches has them)

- **`docs/UPGRADING_2_8_0.md` has no T11 entries** (`v280-rules` and `v280-ui2` carry none): typed rules and rule links (`domain_extensions["knowledge"]`), the taxonomy manifest key `knowledge` and its fragment kind, the `link` proposal kind and its rolling-deploy note (an older replica cannot read a `link` row, so links are filed only by the new routes), the knowledge routes (taxonomy, graph, lint, matches, versions, algebra, sets, impact), migration 0047, and the client methods. Owner: sonnet-packs (content) with sonnet-ui (page and client lines).
- CHANGELOG `[2.8.0]`: sonnet-packs' T11 entries and sonnet-ui's T9 and T10 entries, each with line counts.
- The plato guide lists any new doc or page file (the guide test names them).
- The release note's known-gaps list from `note_tag_preparation.md` section 5, plus: matches over `run:` operands read proposed rules (decided only for algebra), impact refuses a run with no rule proposals and records run completeness, and the two unsigned default model cards.

## Stop conditions

Stop and tell opus-xrepo if: a regenerated spec or types differ after a merge (someone changed a route without regenerating), a migration head forks (`alembic heads` shows two), `tests/test_plato_client_routes.py` fails with an index or key error on a dummy argument, or any step's suite is not green. Do not resolve a failing test by editing it without telling the branch's owner.

## Not part of this plan

The Postgres run, the `rdflib` run, the full 8 shards, the review passes and the owner decisions are in `note_tag_preparation.md`; they run on the final tip, after step 6.
