# Tool-output reducer with a recall handle, and the measurement that gates it

Author: Virendra Mehta <virendra.mehta@jazzx.ai>. Owner of the draft: sonnet-docs; build owner when approved: sonnet-runtime. Status: design and measurement plan only, 2.7.9 Tier 3; the build is gated on the Tier 0 cache-stable-trim measurement. No code, no provider call. Source analysis: `status/compaction/note_compaction_and_context_management_2_7_9.md` (gap 3 and the measurement plan).

## Status and modifications

- 2026-11-26 drafted; nothing built.

## Problem

Masking (`OutputMaskPolicy`), run-time elision (`run_kit.elide_tool_outputs`) and trimming drop tool output the model may later need, and leave it no way back: a placeholder names the tool and size, nothing more. The SDK also has no way to shrink a large tool output at the moment it is produced. A reducer that stores the original under a handle and always says how to recall it makes every one of these recoverable.

## Design

All names are neutral (reducer, run store, recall tool); no consumer is named.

1. **`ToolOutputReducer`** (protocol): a pure function `reduce(tool_name, output) -> Reduced`, where `Reduced` is `{text, original_size, handle | None}`. Pure means the same output gives the same text and handle, so a reduced result is stable across calls (a prerequisite for prompt-cache stability). Built-in reducers: head and tail with a byte cap; duplicate-line folding; structured JSON elision (keep keys and the first N array items, count the rest). A reducer returns the output unchanged below a minimum size.
2. **`RunOutputStore`**: bounded, per run, keyed by a content hash of the original (so the same output stores once). Bounds are named config: total bytes and entry count, oldest evicted first; an evicted handle recalls to an explicit "no longer held" result, never an empty string. In memory by default; a store that survives a restart is a later option, not part of this item.
3. **Recall tool**: `recall_output(handle, range=None)` returns the original, or a byte or line range of it, capped by a named maximum so a recall cannot re-flood the window. It is registered only on an agent whose spec enables reduction.
4. **Placeholders carry the handle.** The masking and elision placeholders name the handle when the original is held, so a masked or elided output is recoverable by one tool call. Masking stays a pure function of the stored items; the store is written when the output is first produced, not when it is masked.
5. **Opt-out per agent** (`reduce_outputs: false` default for agents that need verbatim output: extraction, classification, anything whose output feeds a deterministic check). Opt-in is the default for no agent until the measurement says otherwise.
6. **Failure never loses data**: a reducer that raises returns the original; a store write that fails returns the original and logs once.
7. **Placement**: a new subpackage `agents/interactive/context/` (reducer protocol, run store, recall tool, mask policies), per the note's placement section; the move of `memory.py` and `responses_compaction.py` into it is sonnet-runtime's phase-2 folder work. A host-injected session is not covered (it is the host's object).

## The gate: what must be measured first

The Tier 0 item 3 measurement (cache-stable run-time trim, offline) produces the replay harness and the prefix-unchanged share. This item reuses it and adds the reducer as a candidate policy. Offline, no spend:

1. Recorded transcripts from existing traces (tool outputs scrubbed of credentials first). Without enough real ones, synthetic transcripts built from real tool-output shapes (document search, directory read, JSON fetch).
2. Replay each transcript through: no reduction; masking with and without the newest exchange kept; the reducer with two cap settings; run-time elision; cache-stable trim; the reducer plus cache-stable trim.
3. Per policy: input tokens per call, the prefix-unchanged share between consecutive calls, items dropped, and recoverability (the share of dropped content a handle returns). Convert the prefix share to cost with the model card's cached and uncached rates.
4. Quality is not measurable offline; a quality check needs a live run and waits for a figure the user types in the running session.

**Build decision rule (to agree before measuring, so the result cannot be read to fit):** build the reducer if it cuts input tokens per call by a stated share (propose 20 percent on transcripts with a tool output over the minimum size) with the prefix-unchanged share no lower than the trim baseline, and every dropped item recoverable. Otherwise record the number and leave it unbuilt.

## Tests (fail first)

- The same output twice gives the same text and handle; a reducer below the minimum size returns the output unchanged.
- A run store at its bound evicts the oldest and an evicted handle recalls to the explicit "not held" result.
- A recall range is capped; a recall for an unknown handle is a typed result, not an exception.
- A masked placeholder names the handle when the original is held and does not when it is not.
- Production-shape: the tool is called through the real agent tool path with the SDK's own tool-call item shapes, not a stub that returns a string where the real path returns an item.
- An agent with reduction off sees verbatim output.

## Risks

- A model that does not recall when it needs the detail; the handle line in the output must say what was dropped and that recall exists. Judging whether models use it is the live check.
- An extra tool hop per recall; counted in the measurement as calls per run.
- Store growth: bounded by config, evictions visible.
- A reducer that is not deterministic would break cache stability: pure functions only, no clock, no random, no dict-order dependence (sort keys).

## Unknowns

- How many real transcripts the trace store holds with tool outputs large enough to matter (not counted).
- Whether the installed agents SDK passes tool outputs through a hook where the reducer can run before the item is stored, or only through an input filter (read `agents/run_kit.py` and the binding before the build plan).
- Credit if code is ever carried: the recall-store idea and the trim-stability idea are named in the source note's credit section.
