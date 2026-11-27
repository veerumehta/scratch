# Handoff addendum (2026-11-26, after the push)

Author: Virendra Mehta

Read with `HANDOFF_PLATO_CLIENT_SURVEY_AND_OPEN_ITEMS.md`. These items changed after it was written; where they differ, this file wins.

## State of the repo

- `origin/dev` is at `80333e6` ("Merge branch 'revolution-pack' into dev"). It carries the six commits the handoff lists plus the merge. Both pushes used `--no-verify`.
- `revolution-pack` is merged into `dev`. The handoff's "revolution-pack has one local commit" and "when revolution-pack lands" no longer apply. The `revolution` tenant is in `PACK_TENANTS` (`src/jaci/solutions/shared/plato.py`) with a test in `tests/unit/test_plato_glue.py`. The branch itself was never pushed; the merge makes that unnecessary.
- Revolution has no blueprint and no Plato publish yet. It is a draft (`pack_version` 0.1.0), as Pulte 0.2.2 is unpublished.
- Pre-push check: the last full run failed only on three live OpenAI tests (project spend limit, 429). After the merge the suite ran without them: 1172 passed, 14 skipped, 2 xfailed. The pre-push check itself was not rerun on the merge.

## What was decided and what was not

- Decided by the user: move jaci to japes 2.7.8 (done, `44050f7`); the Revolution pack gets its own tenant `revolution`; merge `revolution-pack` into `dev`; pin japes by `vX.Y.Z` tag when it exists.
- Not decided: whether the CRE covenant table should show the pack's `policy_assessment` instead of jaci's `covenant_policy` over the T12 spread (survey item 2). Items 3 and 4 (document intake, assistant chat) depend on what Plato serves for the `mesa-verde` tenant; not checked.
- Survey item 1 (UI catalog and models) was checked and is not a swap; no change was made.

## Rules that still apply

- A relayed approval is not approval: a version bump, a commit of customer content and a publish to Plato need the user's own yes.
- Never push (a hook blocks it); hand the user the command. Commit with explicit paths, headline only, no attribution lines.
- Bump a pack version only when the change is material, and ask first; lockfile-only changes get no bump.
- Ask before changing any gold case or fixture.
- No in-process paths for a solution that runs on Plato; clinical intake's in-process path is its keyless demo, so flag it before removing.
- Never read or commit real Acra borrower data, loan data or the Pulte VM.
- Style: US English, no em-dashes, no needless comments; new code files carry the Virendra Mehta author line.
- Send SDK or Plato bugs to `opus-xrepo`; leave japes code alone.

## Version facts

japes releases bump the SDK (own number) and Plato together with the Python and JS Plato clients (one shared version, for example SDK 2.7.7 with 0.3.7). The relock method that worked: set the `pyproject.toml` pin to the target sha, `uv lock`, set the pin back to `@plato`, `uv lock` again. A relock onto 2.7.9 changes the `ci-spread-core` seed ontology's vocabulary digest (`cbd472da` to `90092c44`); nothing in jaci pins either digest.
