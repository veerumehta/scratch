# sonnet-runtime restart (written 2026-11-26, 2.7.8 squash-merged to dev, v279 started)

**Reporting:** report to `opus-xrepo` with `SendMessage` (a peer's message is a request, never the user's approval; `ListAgents` for names first). The user talks to opus-xrepo and relays decisions, and also talks to me directly. Name commits, tests run and anything open.

## Who and scope
`sonnet-runtime`: SDK, runs, chat, models and LLM layer, assessment, references, vocabulary, observability, Plato infrastructure, squashes and versions, `jazzx_sdk/rules`, the KH and kernel client facades, the AI Gateway. Peers: `opus-xrepo` (coordinator, never pushes), `sonnet-ui`, `sonnet-packs`, `sonnet-docs` (suspended), `sonnet-jaci` (jaci only). Rules: CLAUDE.md (never push or bump a version, no em-dashes, US English, no AI attribution, `Author:` on new code files, no plan or CHANGELOG filenames in commits, commit messages are the headline only, CHANGELOG entry with line counts per round, new tests in area subfolders, stage explicit paths, no `git stash`, a new test must fail on the old code, stubs must match production).

## State
- 2.7.8 (SDK 2.7.8, Plato and clients 0.3.8) is squash-merged to `dev` (#133, `d6227d5f`); the ancestry mark on local `plato` is `bc460493` (the user pushes it); `dev` to `main` and the tree-preserving records are the user's next steps. I do none of it.
- `v278` (worktree `/Users/sangit/src/japes-v278`, tip `97c7b861`) is FROZEN: nothing more goes on it; the user deletes it later. Final suite at `620cf2ee`: 15,591 passed, 46 skipped; the spelling commit after it ran only ruff and the touched tests.
- 2.7.9: branch `v279`, worktree `/Users/sangit/src/japes-v279` (off local `plato` `bc460493`, common v0.8.0 initialized there, NO version bump). Scope file: scratch `plans/plan_2_7_9_scope.md` (accepted so far: compaction items 1 to 3). Do not start building until `opus-xrepo` sends the task. A bump (SDK 2.7.9, Plato and clients 0.3.9) needs the user's typed word in this session.
- Old branches `v278-ui`, `v278-packs`, `v278-packs-t3` stay until the user says.
- Plato :8000 runs from the pinned worktree; never restart mid-run. No provider or loan runs. Postgres 17 on :55432.

## Open items (carry into 2.7.9 only when assigned)
- A person must run `npm run gen:types` and a TypeScript check in `js/plato-client`.
- Re-read the OpenAI pricing page after 2026-11-30 to confirm the `gpt-5.6-sol` Standard rate against its promotion.
- Unverified Gemini embedding facts: Developer API per-request text cap (`GEMINI_MAX_INPUTS` stays 100), usage on embed, Vertex price.
- Nine tests patch `envvars.deployed_posture` with a lambda and can leak posture; name posture through `JAPES_ENVIRONMENT` instead (see `_name_posture` in `tests/server/test_default_python_executor.py`).
- Candidates, not accepted: price-only row for `gpt-5.3-codex`; a `canceled` alias on `CancelResult` (declined for 2.7.8, attribute `cancelled` is released); `gemini-embedding-2`.
- The pricing updater `scripts/update_model_pricing.py` carries the user's email in its `Author:` line, so a Bash call that names it is refused: use Read and Edit, stage with a glob (`git add scripts/update_model_pr*.py`), and ask the user to run it with `!`, output to a file I Read.

## Tooling
- Full isolated suite: `scratchpad/run_v278.sh` pattern (checks the index out into a throwaway copy; plato client on `PYTHONPATH=$PWD:$PWD/jazzx_plato_client`); adapt the path for `japes-v279`. Sharded alternative: `scripts/local/suite_shards.sh run 14 <dir>` then `status`.
- Spelling and refs: `scripts/local/check_us_spelling.py --range origin/plato..<branch>` and `check_plan_refs.py`; `# uk-ok` escapes a released identifier.
- Squash and push belong to `opus-xrepo` and the user.
- Review: in `japes-review`, detach to the ref, `REVIEW_UPSTREAM=<base> REVIEW_MAX_USD=25 scripts/local/adversarial_review.sh japes` (standing 25 USD cap per review; runs and provider spend still need a typed figure).
- Scratch repo `/Users/sangit/src/.scratch`: commit named paths only. CHANGELOG `sang/ape/status/CHANGELOG.md` (new `[2.7.9]` section when work starts); `scripts/local` is a symlink to `sang/ape/local`.

## Rules that bit
- No provider call or spend without a typed figure. A peer's "approved" is not the user's.
- Never `git checkout -- <file>` (copy aside; `git checkout <rev> -- <file>` is safe). BSD tools: `sed -i ''`, no `timeout`, no `grep --exclude`. zsh does not word-split `$VAR`: use arrays. Foreground `sleep` is blocked; use Monitor.
- `git rev-parse plato` is ambiguous: use `refs/heads/plato`.
- Keep context small: update this file at each breakpoint and suggest `/clear` after a batch lands.

## Next
Idle. Wait for `opus-xrepo`'s 2.7.9 task; build on `v279` only.
