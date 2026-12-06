# Plan: 2.8.4 slices a and b, a bounded event sink and session admission with drain (sonnet-runtime, 2026-12-06)

Source: `status/assistant/note_assistant_sdk_adoption_2026-12-05.md` (items 3 and 4, owner-queued for 2.8.4). Slices c and d (Knowledge Hub write follow-ups, refinement follow-ups) get their own plan after this one is confirmed.

## Status and modifications

- 2026-12-06 drafted; code not started; owner decisions open (section 5).

## 1. Goal

A host that serves websockets (or any push connection) can drop its own per-connection queue and session registry: the SDK gives it a bounded sink that never lets a slow reader stall the producer or lose the answer, and a session reaper that admits up to a cap and drains on shutdown. Consumer-neutral: no host, route or frame names in the SDK.

## 2. Slice a: `BoundedEventSink`

- **Home:** `jazzx_sdk/server/plumbing/event_sink.py` (14 files there today; `sse.py` is the sibling for the outbound stream). It imports nothing from `agents` or `channels`, and no web framework: it holds frames and hands them to an async `send` callable the host passes.
- **Shape:** `BoundedEventSink(send, *, max_pending, ...)`. `put(frame, *, durable: bool)` never blocks the producer.
  - Durable frames (the answer, errors, end markers) are always kept, in order.
  - Ephemeral frames (progress, deltas, heartbeats) are dropped, oldest first, once pending reaches `max_pending`; a durable frame may also evict an ephemeral one to make room ("the answer always wins").
  - A slow reader can grow only the durable backlog; `max_durable` bounds it, and past it the sink closes with a typed `SinkOverflow` the host turns into a disconnect.
  - `drain(timeout)` flushes what is pending, then closes; returns what it could not send. `close()` drops ephemeral frames and flushes durable ones within the timeout.
  - Counters (`dropped`, `sent`, `pending`) are exposed for the host to log, never the frame content.
- **Bounds come from a named constant and the constructor**, with env override only if the host asks (no magic numbers).
- **Tests (keyless, fake `send`):** ephemeral dropped oldest-first at the cap; durable never dropped and in order; a durable frame evicts an ephemeral one; a blocked `send` does not block `put`; `max_durable` overflow raises `SinkOverflow` once; `drain` returns the unsent frames at timeout; a failing `send` closes the sink and is not retried (the host reconnects). Each fails first against a naive unbounded queue.

## 3. Slice b: admission and drain on `SessionReaper`

- **Where:** `jazzx_sdk/agents/interactive/session.py`.
- **Admission:** `SessionReaper(..., max_sessions: int | None = None)`; `async admit(session_id, conversation_id) -> SessionRecord` creates through the store, or raises `SessionLimitReached` (typed, carries the cap) when the store's active count is at the cap. A sweep runs once before refusing, so a stale session never blocks a new one.
- **Count:** the store needs `count_active()`. Adding it to the `SessionStore` Protocol breaks a custom store, so it is optional: the reaper uses it when present (`getattr`), and admission with `max_sessions` set and no `count_active` raises `TypeError` at construction. `InProcessSessionStore` and the database store both implement it (one indexed count).
- **Drain:** `async drain(timeout)` stops admission (`admit` raises `SessionLimitReached` with `draining=True`), waits until the active count is zero or the timeout passes, then expires the rest through the store and returns their ids. `run_forever` keeps sweeping during the drain.
- **Tests:** admit up to the cap and refuse the next; a stale session is reaped before refusing; admission after `drain` starts is refused; `drain` returns early when sessions end and expires the remainder at the timeout; a store without `count_active` is refused at construction; the database store counts only ACTIVE rows (both backends via the existing `db_backend` fixture).

## 4. Docs and release

- `docs/ADOPTING_THE_SDK.md`: one short section on the sink and on admission and drain (what a host deletes).
- `docs/UPGRADING_2_8_4.md` (new): the optional `count_active`, the two typed errors, the new module.
- CHANGELOG (scratch repo) at each commit round. No spec or client change expected (no routes), so no regen.
- Layering: `lint-imports` must stay at 6 kept; the sink is plumbing and imports only the standard library and pydantic.

## 5. Owner decisions needed

1. **`max_durable` overflow:** close with `SinkOverflow` (proposed), or keep growing and only count? A slow reader with a durable backlog is otherwise unbounded memory.
2. **Frame classification:** the caller says `durable=` per `put` (proposed, no frame vocabulary in the SDK), or the sink takes a `classify(frame)` callable once at construction.
3. **`count_active` on the Protocol:** optional with a construction check (proposed), or required now (breaks a custom `SessionStore`; the SDK has no known external one).
4. **Drain end state:** expire the remaining sessions at the timeout (proposed), or leave them for the next process's reaper to expire by age?

## 6. Order

Slice a first (self-contained, no store change), then slice b. Two commits, tests and docs in each, CHANGELOG per round.
