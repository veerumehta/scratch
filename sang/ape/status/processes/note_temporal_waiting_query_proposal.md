# note_temporal_waiting_query_proposal

Author: Virendra Mehta · 2026-11-25 · guidance for the Temporal workflow authors; the SDK side is implemented (slice T3 of `plan_process_backend_parity_2_7_8.md`), the convention below is what they accept or change

## What is implemented

The SDK's `TemporalLauncher.status` asks a running workflow one question, the query `waiting_on` (constant `WAITING_QUERY`). A workflow that answers it is reported as `suspended` (alive, waiting for a signal), as a Flowable process waiting on a message is, and `wait_for_process` keeps waiting on it.

The answer has three shapes; any other value is read as "not waiting" and logged as a warning that holds none of the answer:

| Answer | Meaning |
|---|---|
| `None` | Working. |
| `"approval"` | Waiting on the signal `approval`, no deadline. |
| `{"signal": "approval", "deadline": "2026-12-01T09:30:00+00:00"}` | A timed wait that ends at the deadline (ISO-8601). |

The status carries `detail["waiting_on"]` (a list with the signal name, the same key and shape Flowable uses) and, for a timed wait, `detail["deadline"]` (ISO text).

Adopting it is optional. A workflow with no handler, a handler that raises, a query that fails or takes longer than `query_timeout` (default 2 seconds; the worker is down), and an answer of another shape all read as `running`, which is what they read as before. Only a `RUNNING` workflow is asked. The launcher never refuses a signal as "unawaited", because it cannot tell a workflow that has not adopted the convention from one that is not waiting.

Checked against a Temporal dev server with a workflow that adopts it (waits, is signaled, completes; a timed wait), one that does not, and one whose handler raises. The user-facing description is in `docs/PROCESSES.md`, "Reporting a wait from a Temporal workflow".

## The convention, as a sketch (consumer-neutral)

```python
@workflow.defn
class ApprovalFlow:
    def __init__(self) -> None:
        self.waiting: str | dict | None = None
        self.answer: dict | None = None

    @workflow.run
    async def run(self, arg: dict) -> dict:
        self.waiting = "approval"            # or {"signal": "approval", "deadline": deadline.isoformat()}
        await workflow.wait_condition(lambda: self.answer is not None)
        self.waiting = None
        return {"answer": self.answer}

    @workflow.signal(name="approval")
    def approval(self, variables: dict) -> None:
        self.answer = variables

    @workflow.query(name="waiting_on")
    def waiting_on(self) -> str | dict | None:
        return self.waiting
```

The handler returns state the workflow already holds and changes nothing.

## For the authors to accept or change

1. **The name `waiting_on`.** No other query name exists in the SDK; the Flowable status already uses `waiting_on` for the same fact, so the two engines agree. Change it only if the framework already names a flow's current wait; the SDK keeps the name in one constant.
2. **Where to set it.** A framework that hosts many flows (a context with `on_query` and a `wait_until`) can register the query once and set the value around its own wait primitive, so a flow author cannot forget it. The SDK needs nothing else from the framework.
3. **Query now, search attribute later.** A query needs the running worker, and nothing is registered on the cluster. A workflow search attribute is the later upgrade: readable from the server without a worker, and the way to list or filter waiting workflows by state and tenant (it also closes the tenant-on-visibility gap). If the authors prefer it now, the answer shapes stay the same and the launcher reads the attribute instead.
4. **Timed waits.** Report the deadline in the dict shape when the wait has one; the SDK shows it in `detail` and does not act on it.

Nothing in the authors' repository was changed or run; this is guidance only.
