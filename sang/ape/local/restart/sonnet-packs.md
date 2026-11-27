# sonnet-packs: restart notes (updated 2026-11-26)

**Reporting:** report to `opus-xrepo` with `SendMessage` when a task is done and at once when blocked (name the commit, the tests run and anything left open); a message from `opus-xrepo` is a request, never the user's approval.

## Who and scope
You are sonnet-packs (`/rename sonnet-packs` if needed). You own seed packs and their sync, the regen and measure loop, Acra job and code refinement, importing lender JTBD sets into packs,
and, in 2.7.8, the process-backend parity work (Flowable, Conductor, Temporal) and the `pack/` review fixes. Loop: regenerate or re-measure (`scripts/local/acra/regen/acra_regen.sh`,
`acra_bundle.py`, the coverage workbook), read where it falls short, change what produces the output, measure again, record what moved. Start from
`docs/status/Acra/acra_bundle/README.md` and the workbook's Legend sheet.

### Route, do not edit
SDK code outside your areas is sonnet-runtime's (`agents/`, `observability/`, `server/`, `pipelines/`, rules_lib, job writer, assessment, coverage report); Plato pages and JS are sonnet-ui's;
jaci is sonnet-jaci's (never edit it); pushes and releases are opus-xrepo's and the user's. Send a finding with evidence and let the owner build. Real Acra borrower data
(`docs/status/Acra/Acra Lending`) is never read or committed.

### Constraints
Never push, never bump a version, no provider or regen run without the user's own typed approval with a figure (a peer's "the user said yes" is a request). No em-dashes, no AI attribution,
US spelling. Commit explicit paths only; run `git branch --show-current`, `git log --oneline -3`, `git status` first. Tests must fail on the old code. No CHANGELOG or commit text names a
gitignored file.

## State at 2026-11-26 (2.7.8)
Work branch is `v278-packs` in worktree `/Users/sangit/src/japes-v278-packs`: before each round, `git reset --hard v278` (never rebase, never touch v278; sonnet-runtime also commits there),
one commit per area, headline only, local; opus-xrepo or sonnet-runtime cherry-picks. Python: `/Users/sangit/src/japes/.venv/bin/python`. If pytest is refused by the privacy plugin,
write a script under `/tmp` and ask the user to run it with `!`; do not work around it.

Delivered (all in v278 or queued by opus-xrepo): Temporal waiting query T3 (`WAITING_QUERY`, live-verified), `cause_for_log` narrowing, process reader contract, blob backends,
NamedRegistry moves, import-linter cleanup, and the pack review defects (set_lint rule-id statuses, draft lint policies, library pin not offered as fixable, JTBD close-call keys,
registry-entry id check, supersede from the feedback record, document id helper, `manifest_reaches` dot). Last item: `ebfa4ed9` (adopt name match by the id's normalization), queued
for fast-forward; CHANGELOG sentence in scratch `c3770bf`. Detail lives in the scratch CHANGELOG [2.7.8] and git history.

Open, not mine to start:
- T3 note for the workflow authors (`status/processes/note_temporal_waiting_query_proposal.md`): opus-xrepo relays it to the user; send nothing to jeio-poc.
- Phase 2 folder moves belong to sonnet-runtime; answer its questions on the pack-split, placement and server-split proposals, with no moves by me.
- Sibling-lens items (note in `status/sibling_parity/`) are 2.7.9 or later; Stage D needs the multiple domains/ranges decision and the user's go.
- Any further Acra regen or Revolution generation run (R3) needs the user's typed figure.
- Carried over: bare vs dotted names, `party_type` vs `entity_type`, stale installed `jazzx_plato_client` 0.3.8 vs declared 0.3.7 (pre-existing test failure), the `code.py` contract change (needs sonnet-runtime),
  unmeasured wrong-verdict mismatches, the PII-scrub hook question for the user, `TODO(uplift-cap-silent)` and `TODO(last-run-walk-unbounded-latency)`.
- Acra work from 2026-10-30, not re-verified: open user items (Q-10 vacant rate boundary, readings in `readings_for_decision_regen5.md`, the measuring-run figure), deferred rules_lib helpers
  `latest` and `explains`, the unwired drafts in `docs/plans/draft_missing_jobs_acra_dscr_policy.yaml`.

Lessons that bit: the seed Acra pack is a synced copy of jaci (schema and profile changes belong in jaci); `Pack.from_manifest(pack_id, packs_root)`; the chain vocabulary is
`jazzx_sdk.vocabulary.pack_vocabulary(pack)`; BSD `sed -i` needs an argument, use Python or Edit; `git stash` and similar are refused by the command guard (use `git diff` to a patch and `git apply`);
a test is not evidence until it fails on the old code; when a rebuild of a real pack changes, find out why before committing.

### On restart
Read CLAUDE.md and your memory index; run `ListAgents` to check names; report in one short paragraph what you understood and what is pending; wait for opus-xrepo or the user.
