# plan_temporal_parity_2_7_8

Author: Virendra Mehta · 2026-11-24 · Status: queued for 2.7.8, not started; nothing here is in 2.7.7

## Status and modifications

The plan author may read and update this section; implementers append one dated line per slice. Newest line last.

- 2026-11-24 drafted when `ProcessReader` shipped for Flowable only (2.7.7, `16944763`) and the Temporal backend shipped tested against a stand-in client only.

## Goal

The Temporal backend does what the Flowable one does for process evals and for the wait step, and has been run against a real server at least once.

## Gaps against Flowable

1. **Reader (the ask that prompted this).** `ProcessReader` has no Temporal implementation.
   - `history(instance_id)`: `describe` gives the record (workflow type, task queue, start and close time, status, parent, memo); Temporal has no variables, so `variables` would carry the start input and, once completed, the result (a decision: one dict with both, or two fields).
   - `steps(instance_id)`: `handle.fetch_history()` returns protobuf `HistoryEvent`s; map activity scheduled/started/completed/failed, child workflow, timer, signal received and update events to `ProcessStep` (activity id, type, times, called instance for a child workflow). The mapping, the event-type set and paging of a long history are the work; this is why 2.7.7 left it out.
   - `definition(ref)`: Temporal has no definition registry (the workflow type is worker code). Options: report `found=True` with the type name only and no source, or list the type through a visibility query. Decision needed.
2. **Suspended state.** Flowable reports `suspended` for a process waiting on a message; Temporal cannot tell a signal wait from a running workflow, so the shared contract skips that state for it (`reports_waiting=False`). Closing it needs the host workflow to answer a query (a convention, for example a `waiting_on` query) or set a search attribute; the launcher would read it. Needs the workflow authors.
3. **Live verification.** Nothing has run against a Temporal server. A dev server (`temporal server start-dev`) test, marked so CI skips it, should confirm: `describe` reports `WorkflowExecutionInfo.first_run_id` and keeps it across continue-as-new; a restart under a released workflow id gets a new first run id; `first_execution_run_id` pins guard cancel; a keyed start that joins another replica's workflow reads back the other's memo token; the `WorkflowExecutionStatus` enum has no member the launcher does not handle (it now answers an error for an unknown one); `temporalio >= 1.36.1` holds.
4. **Tenant on visibility.** The tenant is in the workflow memo only; a listing or a reader that filters by tenant needs a search attribute. Isolation stays with the owner table until then.

## Not in this plan

- A conductor reader (its steps live in the case run output; not asked for). Decision for the user if wanted.
- Workers or a Temporal server in the SDK: the backend stays a client.

## Slices

- T1. Live check against a dev server (gap 3); fix what it finds. No spend.
- T2. `TemporalLauncher` reader: `history`, then `definition` (after the decision), then `steps`; tests on recorded event shapes from T1, contract for the reader if a shared one is added.
- T3. Waiting state through a query convention (gap 2), with the workflow authors.

Order: T1 first, because T2's event shapes and the run-chain claims both rest on it.
