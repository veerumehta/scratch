# note_temporal_waiting_query_proposal

Author: Virendra Mehta · 2026-11-25 · for the Temporal workflow authors (slice T3 of `plan_process_backend_parity_2_7_8.md`)

## Ask

Flowable reports a process waiting on a message as `suspended`. For a Temporal workflow the SDK cannot tell a signal wait from a running one, so the shared process contract skips that state (`reports_waiting=False`). To close it, a workflow that waits on a signal answers one query.

## Proposed convention

- Query name: `waiting_on`. No arguments.
- Answer: `None` (or an empty string) while the workflow is doing work; otherwise a short string naming what it waits for (the signal name, for example `approval`).
- The launcher's `status` calls the query on a running workflow only. If the query is unknown, fails, or times out, the process reads as `running`, as today. A workflow that does not adopt the convention loses nothing.
- Read only: the handler returns state the workflow already holds; it never changes it.

## Fit with jeio-poc's `platform_sdk`

The adapter already has `ctx.on_query(name, handler)` and `ctx.wait_until(condition, timeout)` (`src/platform_sdk/adapters/temporal.py`), and the hosting workflow routes every query to `TemporalContext._query`. So the convention needs no engine change there: a flow keeps a `waiting` field, sets it before `wait_until`, clears it after, and registers `ctx.on_query("waiting_on", lambda: waiting)`. Whether the framework should do that itself around `wait_until` (name the wait once, register the query for every flow) is the authors' call; I would suggest it, so a flow author cannot forget.

## Questions for the authors

1. Is `waiting_on` acceptable, or does the framework already expose a name for a flow's current wait?
2. Query or search attribute? A query needs a live worker and a workflow task; a search attribute is visible without a worker and lists on the server, but needs registering. The query is the smaller change; the attribute also helps the tenant-on-visibility gap (gap 4).
3. Should a wait with a timeout report the deadline too (a second field), or only the name?

## SDK side, after agreement

`TemporalLauncher.status` reads the query for a running workflow and maps a non-empty answer to the suspended state; `reports_waiting` becomes true for it in the shared contract; a live dev-server case covers a signal wait. No change until the authors reply.
