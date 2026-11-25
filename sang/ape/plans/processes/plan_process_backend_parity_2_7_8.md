# plan_process_backend_parity_2_7_8

Author: Virendra Mehta · 2026-11-24 · Status: queued for 2.7.8, not started; nothing here is in 2.7.7. Renamed from the Temporal-only draft to cover every backend

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-24 drafted when `ProcessReader` shipped for Flowable only (2.7.7, `16944763`) and the Temporal backend shipped tested against a stand-in client only.
- 2026-11-24 conductor reader added (C1) after the user asked for symmetry across backends; the plan covers all three backends.
- 2026-11-24 C1 landed in v277 (`5571ec93` (v278-packs)): history, steps and definition over the case run service. The plan's open choice on steps resolved as the Trace's steps in sequence plus the waiting checkpoint as the open step; the run journal is not read.
- 2026-11-24 T1 ran against temporalio 1.37.0's dev server (`d33f135f`): every claim in gap 3 held except the signal-racing-the-chain-check one, which is not tested; no launcher change was needed. The tenant-on-visibility gap (4) is untouched.
- 2026-11-25 T2 landed on v278-packs (`8999427e`): history, steps and definition; variables is {input, result}, definition the type name alone. `reader_for` is non-None for all three backends; T3 (waiting state) is the open slice. The conductor and Temporal readers read what the engine records; neither has a shared reader contract yet.

## Goal

Every `ProcessLauncher` backend (Flowable, Temporal, conductor) offers the same read side for process evals, so a caller never branches on the backend: `registry.reader_for(spec)` is not `None` for any registered backend, and the three calls mean the same thing on each. This is a standing symmetry requirement for the SDK, not a nicety. The Temporal backend also gets the wait-step parity and a first run against a real server.

## Gaps against Flowable

The reader gap exists for two backends (Temporal, gap 1; conductor, gap 5); gaps 2 to 4 are Temporal's only.

1. **Reader (the ask that prompted this).** `ProcessReader` has no Temporal implementation.
   - `history(instance_id)`: `describe` gives the record (workflow type, task queue, start and close time, status, parent, memo); Temporal has no variables, so `variables` would carry the start input and, once completed, the result (a decision: one dict with both, or two fields).
   - `steps(instance_id)`: `handle.fetch_history()` returns protobuf `HistoryEvent`s; map activity scheduled/started/completed/failed, child workflow, timer, signal received and update events to `ProcessStep` (activity id, type, times, called instance for a child workflow). The mapping, the event-type set and paging of a long history are the work; this is why 2.7.7 left it out.
   - `definition(ref)`: Temporal has no definition registry (the workflow type is worker code). Options: report `found=True` with the type name only and no source, or list the type through a visibility query. Decision needed.
2. **Suspended state.** Flowable reports `suspended` for a process waiting on a message; Temporal cannot tell a signal wait from a running workflow, so the shared contract skips that state for it (`reports_waiting=False`). Closing it needs the host workflow to answer a query (a convention, for example a `waiting_on` query) or set a search attribute; the launcher would read it. Needs the workflow authors.
3. **Live verification.** Nothing has run against a Temporal server. A dev server (`temporal server start-dev`) test, marked so CI skips it, should confirm: `describe` reports `WorkflowExecutionInfo.first_run_id` and keeps it across continue-as-new; a restart under a released workflow id gets a new first run id; `first_execution_run_id` pins guard cancel; a keyed start that joins another replica's workflow reads back the other's memo token; the `WorkflowExecutionStatus` enum has no member the launcher does not handle (it now answers an error for an unknown one); `temporalio >= 1.36.1` holds.
4. **Tenant on visibility.** The tenant is in the workflow memo only; a listing or a reader that filters by tenant needs a search attribute. Isolation stays with the owner table until then.

5. **Conductor reader.** `ConductorLauncher` has no `ProcessReader`. Its run is a durable `TurnRun` of kind case, and everything a reader needs is already stored:
   - `history(instance_id)`: the run record (status, created and updated time, stop reason, pack id, pinned version and digest, subject, rerun-of) from `CaseRunService.view`, with `variables` carrying the run's inputs and, once it ends, its output. A run is read only through `_owned` (tenant check), as `status` does.
   - `steps(instance_id)`: the run's canonical Trace from `CaseRunService.chain(run)` (and the `TurnRunEvent` journal for steps a run has not yet put in a trace); map each trace step to `ProcessStep` (id, type, times, the checkpoint a suspension waits on as the open step). A run with no canonical store wired answers an error in the result (`NoCanonicalStore`), not a raise.
   - `definition(ref)`: `ref` is a pack id; the definition is the pinned pack at its content digest (`CaseRunService.pinned_pack`), with the pack's conductor declaration as `source`. A pack the tenant cannot read is `found=False`.
   - Unlike the other two it needs no new engine calls, only the run store and the canonical store the service already holds, so it is the cheapest slice and can land before Temporal's. The mapping of a Trace step to `ProcessStep` is the one design choice (what counts as a step, how a skipped branch shows).

## Not in this plan

- Workers or a Temporal server in the SDK: the backend stays a client.

## Slices

- C1. `ConductorLauncher` reader (gap 5): `history`, `definition`, then `steps`; tests on a real run and trace from the case-run test fixtures; contract-style cases shared with the Flowable reader tests where the shape is common (found, not found, error in result). No spend. Independent of T1, so first in order.
- T1. Live check against a dev server (gap 3); fix what it finds. No spend.
- T2. `TemporalLauncher` reader: `history`, then `definition` (after the decision), then `steps`; tests on recorded event shapes from T1, contract for the reader if a shared one is added.
- T3. Waiting state through a query convention (gap 2), with the workflow authors.

Order: C1 and T1 are independent and can run together; T2 waits for T1, because its event shapes and the run-chain claims rest on it; T3 last. Each slice that adds a reader also removes the matching "has none" sentence from `docs/PROCESSES.md`, and the plan closes when `reader_for` is non-`None` for all three backends.
