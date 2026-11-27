# jazzx-assistant PR #45: adopt japes 2.7.0 and the chat lifecycle (read-only analysis)

Method: PR metadata and diff read with `gh pr view` / `gh pr diff` (44 files, +1879 / -658, base `main`, head `JAPES-V2-12112026`, author adityapoddar-jazzx, open); the japes side read on local `plato` (2.7.8, bc460493) in `jazzx_sdk/pipelines/chat/engine.py`, `jazzx_sdk/concurrency/__init__.py` and `jazzx_sdk/clients/knowledge_hub_client.py`. The PR's tests were not run; its "2051 unit tests" is the author's claim. Nothing was run against a provider.

## Verdict

Sound and worth merging. It replaces assistant-owned copies with japes pieces (history trim, retry loop, OTEL sanitizer, grounding progress, `generated_client`) and moves the turn onto `run_chat_lifecycle` while keeping the wire, error codes and delivery order, and it pins the behavior it must keep before swapping. Three things in it are workarounds for gaps japes can close; fixing them in japes removes host code. Two points are for the author.

## What the PR does, checked against japes

| Change | Check |
|---|---|
| `run_chat_lifecycle(turn, components=, pipeline=, on_step_error=, tracer=None)` | Signature matches (`engine.py:907`). `persistence="external"` is a valid `PersistencePolicy` (`engine.py:139`); the ingresses persist, japes writes nothing. |
| `history_budget_bytes=max_kb * 1024` with `prepare_step()` | Matches `ChatTurn.history_budget_bytes` and `turn_messages`; `PreparedTurn` always ends with the user message, so `messages[:-1]` as history is right. `core/history.py` and its test are deleted: one bound. |
| `generated_client` instead of `_raw_client` | A public property today (`knowledge_hub_client.py:568`). |
| `retry_async` with `delay_for` | `delay_for(exc, attempt)` is the failed-attempt count, so `delay_before(failed + 1)` reproduces the old schedule; `backoff_delay(..., max_delay=inf)` keeps the old uncapped waits. Same attempts and final `PersistenceFailed`. |
| Fast answer through `on_skill_result` | The parameter exists on the interactive agent's `respond` path (`agents/interactive/agent.py:412`, `skill_invoke.py:160`); the PR claims the breadcrumb still precedes the chunk because the hook runs after the tool-stream hooks: check the order in its pinned tests (SSE order test) rather than from the diff. |
| Error codes | Stages raise `ChatStageError(ChatError(code=...))`; `_answer_result` accepts only `ENGINE_ERROR_CODES` and raises on anything else, so a wiring defect is loud. Cancel propagates as a task cancel, not through the lifecycle's `cancel` event (`turn.cancel` is unset). |

## Workarounds and helper needs that japes should absorb (2.7.9)

1. **`_ground_before_gate`** rebuilds the pipeline by `model_copy` of the step list because japes' chat pipeline puts `ground` after `gate`. A host that needs the gate to see grounded identity must reorder steps by hand and rely on the guard `ground: route != refuse` reading "direct" before the gate has run (`engine.py:644-663`). Shape: a `ground_first` option on `build_chat_pipeline` (and `pipeline_for`) that places `ground` before `gate` and uses a guard that is correct there. S, consumer-neutral (any host whose gate needs grounded context).
2. **`_on_step_error`** converts a `ChatStageError` and raises anything else, which is `chat_step_error_strict` (`engine.py:615`). Present on 2.7.8; confirm it exists at the PR's 2.7.0 pin. Action: tell the author to use it after the pin moves. No japes work.
3. **`_drop_logged_stage_errors`** attaches a filter to the `jazzx_sdk.conductor.engine` logger because japes logs a warning for a stage that already logged its own `ChatStageError`. A host patching a library logger is fragile. Shape: japes skips the warning (or logs at debug) for a stage error it classifies deliberately. XS. Claim is the PR's; reproduce before building.
4. Smaller: `compose` runs after a refusal and the host returns `None` to keep the refusal (`_branch` is non-null for any branch). A compose that is skipped on `refuse` by default, or a documented "return None keeps the prior result", would remove the special case. Decide with item 1.
5. **`PreflightGate` cannot tell an unparseable verdict from a refusal.** The host passes a sentinel string as the fallback refusal and raises when it comes back (`gate.py`: `_UNPARSEABLE`). Shape: `PreflightGate` reports an unparseable verdict as a typed outcome (or `on_unparseable="raise"`), never as refusal text. S, consumer-neutral.
6. **A cancelled source is reported as failed.** `gather_degrading` reports a `CancelledError` source as failed, so the host wraps each thunk to record cancels and drops those reports (`pipeline.py`: `_recording_cancel`). Shape: `SourceProgress` carries the outcome (`ok`, `failed`, `cancelled`). XS.
7. **`retry_async` retries only on exceptions.** The old loop also retried a `None` result; the host raises a private `_RetryableAttempt` to get that and a custom final message (`store.py`). Shape: a `retry_if_result` predicate, and the last error passed to a `wrap_exhausted` callable. S.
8. **A stage that fails as a value** (`_GroundingFailed`, so the gate still runs after a grounding outage) is a host convention: a stage's `ChatStageError` halts. Decide with item 1 whether `ground_first` also gets a soft-fail mode (`on_error="emit"`). Not built until a second host needs it.

Already in japes and used by the PR: `on_skill_result`, `gather_degrading(on_progress=)`, `retry_async`, `backoff_delay`, the OTEL sanitizer, MLflow agent autolog, `generated_client`, `prepare_step`. The host's last commit (976eced, "suppressed dual error logs") removed the double log on its own side, so item 3 is now optional.

## For the author

- The pin is 2.7.0 (0d595af); 2.7.8 is on `dev`, not yet on `main` or tagged. Move to 2.7.8 once the tag exists: the modules the PR imports (`pipelines.chat.engine`, `concurrency`, `conductor`) kept their paths in the 2.7.8 layout moves.
- `ground` runs before the gate on every turn, so a refused turn still pays for grounding. That matches the old order (ground, then gate) and is deliberate in the PR; say so in the PR text if cost is a concern.

## Not done

No review comment was posted (never write to GitHub). If the user wants comments, draft them to a file.
