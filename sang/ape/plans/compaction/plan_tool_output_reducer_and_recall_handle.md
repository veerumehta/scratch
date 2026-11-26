# Tool-output compression with a recall handle, wired into runs

Author: Virendra Mehta <virendra.mehta@jazzx.ai>. Owner: sonnet-docs; SDK area owner: sonnet-runtime. Status: built in 2.7.9 (bounded store, `read_reference` tool, `run_agent` switch); the extra reducer is deferred. No provider call was made. Source analysis: `status/compaction/note_compaction_and_context_management_2_7_9.md` (gap 3).

## Status and modifications

- 2026-11-26 drafted as a design for a new reducer, store and tool.
- 2026-11-26 drift found while measuring: `tools/agent/tool_compression.py` and `tool_recall.py` already hold the content-hash `ReferenceStore`, the `ToolOutputCompressor` protocol, `PreviewCompressor` (head, tail, handle), `read_reference` and call-recall markers, and runtime's elision stubs already name the handle. What was missing: a bound on the store, `read_reference` as an agent tool, and any run path that used them. The plan was rewritten around that.
- 2026-11-26 the user accepted the build rule (20 percent cut in input size on transcripts with an output over the minimum size, prefix-unchanged share no lower than the trim baseline, every drop recoverable). Decided on SYNTHETIC data (no recorded non-Acra transcript was available; the span store and Acra data were not used). A real-transcript run stays open.
- 2026-11-26 built (branch `v279-docs`): bounded `ReferenceStore` with a typed read, `reference_tool`, `ToolOutputFilter`, and `run_agent(compress_tool_outputs=...)`, default off.

## What exists now

- `ReferenceStore(max_chars, max_entries)`: content-hash ids, oldest dropped first, a text longer than the bound is not held; `read(ref, start, length)` returns a `ReferenceRead` with status `found`, `evicted` ("no longer held") or `unknown`.
- `PreviewCompressor`: head 1,200 and tail 400 characters with the handle; it returns the text whole when the store could not hold it, so a marker never points at nothing.
- `reference_tool(store)`: the `read_reference(ref, start, length)` agent tool; one call returns at most `REFERENCE_READ_MAX_CHARS`, says where to continue, and answers an evicted or unknown handle in words.
- `ToolOutputFilter`: a `call_model_input_filter` that shows the model each long output compressed, leaves the session history whole, and runs an inner filter (the `InputFilter` trim) inside the store's scope so what the trim stubs is recoverable too. A pure function of each output, so the input's prefix stays put.
- `run_agent(compress_tool_outputs=True)`: one store per run, the tool added to `tools` and `continuation_tools`, the filter chained before the trim. Default off.
- Not covered: `InteractiveAgent` (it does not use `run_agent`; a host-injected session is the host's object).

## The measurement (SYNTHETIC; every number below)

`scripts/local/measure_reducer_savings.py` extends runtime's `measure_trim_prefix_stability.py` (same replay, same prefix share). Five seeded loops of 60 calls, budget 200 KB, outputs 2.5 to 20 KB with 20 percent under 400 characters, shapes grep, JSON, prose and log; sizes are characters, not tokens. Baseline is the `InputFilter` trim alone (runtime's 5354d4c3).

| Variant | Mean input | Cut | Prefix share | Recoverable |
|---|---|---|---|---|
| trim only | 152.2 KB | none | 0.810 (63 calls broke the prefix) | n/a |
| existing `PreviewCompressor` | 51.6 KB | 66.1% | 1.000 | 100% |
| prototype reducer (JSON elision, duplicate-line folding, head and tail) | 39.9 KB | 73.8% | 1.000 | 100% |

Prose only: preview 67.7 percent, prototype 67.9 percent. Loops of 15 calls (trim barely fires): 81.7 and 85.8 percent. The cut comes mostly from showing the model a preview instead of the whole output; the cut size depends on the output sizes assumed, and quality (does the model recall when it needs the detail) is not measurable offline.

## Deferred: a reducer beyond head and tail

The prototype (JSON elision, duplicate-line folding) lives only in the measurement script. It adds about 8 points on structured outputs and nothing on prose, on synthetic data. It is not built: it waits for a real-transcript run (`--transcript FILE` with a scrubbed JSON list of input items) showing structured outputs matter. A `ToolOutputCompressor` is already the plug-in point (a client's own, or a headroom adapter, drops in).

## Open

- A real-transcript run of the script (needs a scrubbed non-Acra file).
- A live check that models call `read_reference` when they need the detail (needs a figure the user types in a running session).
- Whether `InteractiveAgent` should offer the same switch (its tools and input path differ; not done).
