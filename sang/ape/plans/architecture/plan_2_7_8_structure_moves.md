# plan_2_7_8_structure_moves

Author: Virendra Mehta. Owner: sonnet-runtime, on `v278`, one owner so moves never collide. Source: the two notes in `status/architecture/` (`note_layer_symmetry_and_folders_2_7_8.md`, `note_plato_vs_sdk_2_7_8.md`). Starts only after the coordinator says phase 1 is clean. Local commits only; no push, no bump; headline-only messages; CHANGELOG `[2.7.8]` says what moved.

## Out of scope (decided)

The flat-tests move (waits on a stated need), `token` to `bearer_token`, entrypoint renames, splits of `llm`, `fabric.canonical` and `tools.documents`, the `pipelines <-> pack` cycle, moving `server` out of the SDK, the `PLATO_*` environment rename.

## One move, one commit

Every move is a script `scripts/local/move_<name>.py` (committed in the scratch repo beside the others), driven by a table `{old module: new module}`, and does four things in order:

1. **Consumers.** For each moved module, grep `juno macer k9 jaci assistant jazzx-assistant eval-service kernel` (and `jeio-poc`) for `jazzx_sdk.<old>` and record the hit count in the commit's CHANGELOG line. A module with an external consumer keeps an importable path: the old module stays as a one-line re-export (`from new import *` with the names listed) until that consumer bumps, and the CHANGELOG says so. A module with none moves outright.
2. **Rewrite.** `git mv` the file; rewrite `import` and `from` statements (AST-found, then textual), quoted dotted paths in `monkeypatch.setattr` and `patch(...)` strings, `PIPELINE_REGISTRY` module strings, lazy-export tables (`jazzx_sdk/__init__.py`, package `__init__` PEP 562 tables), docs and YAML comments that cite the dotted path, and `.importlinter` references.
3. **Verify.** The script fails the run unless: no file imports the old path (except a declared re-export), `ruff` is clean, `lint-imports` has 0 broken, and `python -c "import <new>"` works for every moved module.
4. **Gate.** The full isolated suite on the commit (`run_v278.sh`), and the CHANGELOG entry with the moved list and line counts.

**Rollback.** A move whose suite or contract fails is dropped (`git reset --hard` to the previous move's commit, never patched forward), the cause is recorded in the plan's status section, and the move is redone from the script after the script is fixed.

Between moves nothing else lands on `v278`; the other sessions' branches are cherry-picked before phase 2 starts, not during.

## Order (by value, cheapest and safest first)

| # | Move | Notes |
|---|---|---|
| 1 | `pack` into subpackages: `rules`, `documents`, `catalog` first | No external consumers expected (confirm by grep). Keep externally used modules at the pack root (`assessment`, `check`, `schemas`, `store`, `roots`, `ledger`, `blueprint*`). Hand edits: `pack/__init__.py` re-exports and the 7 `.importlinter` references. Then `jtbd`, `lint`, `corrections`, `guidance` only if the grep shows no external user; otherwise leave them. |
| 2 | The 17 modules in no layer placed into `.importlinter` tiers | `config` has 82 importers. One pass against the import graph; `processes` is mid-tier; `client_layer` goes to `runtime/` (top tier), never `clients/` (lowest). Contract edit only unless a module must move. Fix the ARCHITECTURE.md root-modules sentence. |
| 3 | The five root strays: `backend_names` and `introspection` to `config/`, `tenant_directory` to `authority/`, `platform_catalog` to `server/`, `events_domain` to a stated home | `jazzx_sdk/__init__.py:180` keeps the `introspection` re-export; the tenant-directory contract (L59-118) and the 5 `.importlinter` lines are edited by hand. About 50 importer rewrites. |
| 4 | `agents/providers/` (10 modules, 55 importers, 41 tests) | Name it so it is not confused with `llm/providers/` (a different role: the loop vs transport); decide the name when the move starts. |
| 5 | `server` split (42 flat): routers, authoring, http plumbing, and the tenancy group (`served_tenants`, `whoami`, the tenant gates; `TODO(server-dir-overcrowded)` in `served_tenants.py`) | `server/__init__` re-exports nothing; only direct importers move; Plato has 9 to 22 importers per cluster. |
| 6 | Fold the 7 experiment modules into `evaluation/experiment/` | Keep `evaluation.feedback` and `evaluation.scorers` paths (external users). |
| 7 | The three Plato-uses-SDK-privates fixes | `_manifest_of`, `_write_guard`, `_SECRET_MASK` made public; each its own XS commit. |

## Gates summary

Per move: script verify passes; full suite green; `lint-imports` 0 broken; docs and YAML citations updated; the CHANGELOG lists what moved, the consumer-grep result and any kept re-export; public paths re-exported only where an external consumer exists.

## Status

Not started. Phase 1 (own items) is done on `v278`; waiting for the coordinator's "phase 1 is clean".
