"""Offline measure of what reducing tool outputs when they are produced saves, against the run-time trim alone (no provider
call, no spend). Extends ``measure_trim_prefix_stability.py``: the same replay and the same prefix-share measure.

Variants, each replayed through ``InputFilter`` (the trim baseline) inside a reference scope:

- ``trim only``: outputs enter the history whole; ``InputFilter`` is the only reduction.
- ``preview``: the SDK's existing ``PreviewCompressor`` (head and tail with a handle) applied as each output is produced.
- ``reducer``: the prototype reducer below (JSON elision, duplicate-line folding, then head and tail, each with a handle).

Reported per variant: mean input size (characters; tokens are not counted offline), its share below ``trim only``, the mean
and minimum share of the previous call's input that is still the next call's prefix (the prompt-cache proxy), and
recoverability: the share of reduced outputs whose original the reference store returns through the handle chain.

EVERY NUMBER FROM THE DEFAULT RUN IS SYNTHETIC: transcripts are generated from the shapes tool outputs have (many matching
lines with repeats, a JSON list, prose), seeded. They show the mechanism, not the saving on real runs. ``--transcript FILE`` (a
JSON list of input items, scrubbed from a recorded trace) replays real ones through the same variants. Run with the checkout on
``PYTHONPATH``.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>
"""

from __future__ import annotations

import argparse
import json
import random
import re
import sys
from pathlib import Path
from typing import Any, Callable

sys.path.insert(0, str(Path(__file__).resolve().parent))

from measure_trim_prefix_stability import (  # noqa: E402
    DEFAULT_BUDGET_KB,
    measure,
)

from jazzx_sdk.tools.agent.tool_compression import (  # noqa: E402
    PreviewCompressor,
    ReferenceStore,
    compression_scope,
)

DEFAULT_CALLS = 60
DEFAULT_SEEDS = 5
#: Outputs shorter than this are never reduced (the rule's "minimum size").
MINIMUM_CHARS = 2_000
HEAD_CHARS = 1_200
TAIL_CHARS = 400
JSON_KEEP_ITEMS = 3
OUTPUT_MIN_CHARS = 2_500
OUTPUT_MAX_CHARS = 20_000
SMALL_OUTPUT_SHARE = 0.2
SMALL_OUTPUT_CHARS = 400
#: The rule the plan states: a cut of at least this share of input size.
REQUIRED_CUT = 0.20
HANDLE = re.compile(r"read_reference\('(ref_[0-9a-f]+)'\)")
SHAPES = ("grep", "json", "prose", "log")


# ── synthetic outputs, from the shapes real tool outputs have ─────────────────

def _grep_output(rng: random.Random, chars: int) -> str:
    files = [f"src/module_{i}/file_{j}.py" for i in range(8) for j in range(4)]
    phrases = ["TODO handle the empty case", "def process(self, item):", "raise ValueError(item)", "return result"]
    lines: list[str] = []
    while sum(len(line) + 1 for line in lines) < chars:
        lines.append(f"{rng.choice(files)}:{rng.randint(1, 900)}: {rng.choice(phrases)}")
    return "\n".join(lines)


def _json_output(rng: random.Random, chars: int) -> str:
    rows: list[dict[str, Any]] = []
    while len(json.dumps(rows)) < chars:
        rows.append({"id": len(rows), "name": f"record {rng.randint(0, 999)}", "status": rng.choice(["open", "closed"]),
                     "amount": round(rng.random() * 1000, 2), "tags": ["a", "b", "c"]})
    return json.dumps({"total": len(rows), "items": rows})


def _prose_output(rng: random.Random, chars: int) -> str:
    words = ["the", "loan", "borrower", "income", "verified", "statement", "is", "held", "at", "bank", "and", "reviewed"]
    out: list[str] = []
    while sum(len(w) + 1 for w in out) < chars:
        out.append(rng.choice(words))
    return " ".join(out)


def _log_output(rng: random.Random, chars: int) -> str:
    lines: list[str] = []
    while sum(len(line) + 1 for line in lines) < chars:
        line = f"INFO worker {rng.randint(0, 3)} polled the queue, nothing to do"
        lines.extend([line] * rng.randint(1, 30))
        lines.append(f"WARN worker {rng.randint(0, 3)} slow response {rng.randint(100, 999)}ms")
    return "\n".join(lines)


MAKERS: dict[str, Callable[[random.Random, int], str]] = {
    "grep": _grep_output, "json": _json_output, "prose": _prose_output, "log": _log_output}


def synthetic_items(calls: int, seed: int, shapes: tuple[str, ...]) -> list[dict]:
    """One tool loop's items: a user message, then per call a reasoning item, a call and its output."""
    rng = random.Random(seed)
    items: list[dict] = [{"role": "user", "content": "investigate"}]
    for i in range(calls - 1):
        small = rng.random() < SMALL_OUTPUT_SHARE
        size = SMALL_OUTPUT_CHARS if small else rng.randint(OUTPUT_MIN_CHARS, OUTPUT_MAX_CHARS)
        shape = rng.choice(shapes)
        items += [
            {"type": "reasoning", "id": f"rs{i}", "summary": []},
            {"type": "function_call", "call_id": f"c{i}", "name": shape, "arguments": f'{{"q": "{i}"}}'},
            {"type": "function_call_output", "call_id": f"c{i}", "output": MAKERS[shape](rng, size)},
        ]
    return items


def call_inputs(items: list[dict]) -> list[list[dict]]:
    """The input of each model call: the history up to the first message and after each tool output."""
    ends = [1] + [i + 1 for i, item in enumerate(items) if item.get("type") == "function_call_output"]
    return [items[:end] for end in ends]


# ── the prototype reducer: a pure function of the output ─────────────────────

def _elide_json(value: Any) -> Any:
    if isinstance(value, list):
        kept = [_elide_json(v) for v in value[:JSON_KEEP_ITEMS]]
        return kept + ([f"... {len(value) - JSON_KEEP_ITEMS} more items"] if len(value) > JSON_KEEP_ITEMS else [])
    if isinstance(value, dict):
        return {k: _elide_json(v) for k, v in value.items()}
    return value


def _fold_lines(text: str) -> str:
    out: list[str] = []
    previous, run = None, 0
    for line in text.split("\n") + [None]:
        if line == previous:
            run += 1
            continue
        if previous is not None:
            out.append(previous if run == 1 else f"{previous}  (x{run})")
        previous, run = line, 1
    return "\n".join(out)


def _head_tail(text: str, note: str) -> str:
    return f"{text[:HEAD_CHARS]}\n...[{note}]...\n{text[-TAIL_CHARS:]}"


def reduce_output(text: str, store: ReferenceStore) -> str:
    """JSON elision, else duplicate-line folding, then head and tail when still long; the original goes to ``store``."""
    if not isinstance(text, str) or len(text) <= MINIMUM_CHARS:
        return text
    ref = store.put(text)
    note = f"{len(text)} chars reduced; read_reference('{ref}') for the full output"
    try:
        reduced = json.dumps(_elide_json(json.loads(text)))
    except ValueError:
        reduced = _fold_lines(text)
    if len(reduced) > MINIMUM_CHARS:
        reduced = _head_tail(reduced, note)
    else:
        reduced = f"{reduced}\n[{note}]"
    return reduced if len(reduced) < len(text) else text


def reduce_items(items: list[dict], reduce: Callable[[str, ReferenceStore], str], store: ReferenceStore) -> list[dict]:
    return [{**item, "output": reduce(item["output"], store)} if item.get("type") == "function_call_output" else item
            for item in items]


def preview(text: str, store: ReferenceStore) -> str:
    return PreviewCompressor().compress(text, store=store) if isinstance(text, str) else text


# ── measurement ───────────────────────────────────────────────────────────────

def recoverable_share(originals: list[str], store: ReferenceStore, reduced: list[str]) -> float:
    """Of the outputs that were reduced, the share whose original the handle chain returns."""
    changed = [(o, r) for o, r in zip(originals, reduced) if o != r]
    if not changed:
        return 1.0
    found = 0
    for original, text in changed:
        seen: set[str] = set()
        while True:
            match = HANDLE.search(text)
            if match is None or match.group(1) in seen:
                break
            seen.add(match.group(1))
            text = store.get(match.group(1)) or ""
            if text == original:
                found += 1
                break
    return found / len(changed)


def run_variant(name: str, items: list[dict], reduce: Callable | None, inputs_for: Callable, budget_kb: int) -> dict:
    store = ReferenceStore()
    with compression_scope(store):
        reduced_items = reduce_items(items, reduce, store) if reduce else items
        stats = measure(inputs_for(reduced_items), budget_kb, {})
    originals = [i["output"] for i in items if i.get("type") == "function_call_output"]
    reduced = [i["output"] for i in reduced_items if i.get("type") == "function_call_output"]
    return {"variant": name, **stats, "recoverable": round(recoverable_share(originals, store, reduced), 3),
            "outputs_reduced": sum(1 for o, r in zip(originals, reduced) if o != r)}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--transcript", help="JSON list of input items (default: synthetic loops, every number synthetic)")
    parser.add_argument("--calls", type=int, default=DEFAULT_CALLS)
    parser.add_argument("--seeds", type=int, default=DEFAULT_SEEDS)
    parser.add_argument("--budget-kb", type=int, default=DEFAULT_BUDGET_KB)
    parser.add_argument("--shapes", default=",".join(SHAPES), help="comma list of: " + ", ".join(SHAPES))
    args = parser.parse_args()
    shapes = tuple(args.shapes.split(","))
    if args.transcript:
        runs = [(args.transcript, json.load(open(args.transcript, encoding="utf-8")), transcript_from_file_inputs)]
    else:
        runs = [(f"synthetic seed {s} ({'+'.join(shapes)})", synthetic_items(args.calls, s, shapes), call_inputs)
                for s in range(args.seeds)]
    label = "REAL TRANSCRIPT" if args.transcript else "SYNTHETIC"
    totals: dict[str, list[dict]] = {}
    for title, items, inputs_for in runs:
        for name, reduce in (("trim only", None), ("preview", preview), ("reducer", reduce_output)):
            totals.setdefault(name, []).append(run_variant(name, items, reduce, inputs_for, args.budget_kb))
    print(f"[{label}] budget {args.budget_kb} KB, {len(runs)} run(s); sizes in KB of rendered input (characters, not tokens)")
    base = _mean(totals["trim only"], "mean_input_kb")
    base_prefix = _mean(totals["trim only"], "mean_prefix_share")
    for name, rows in totals.items():
        size, prefix = _mean(rows, "mean_input_kb"), _mean(rows, "mean_prefix_share")
        cut = 1 - size / base
        verdict = ""
        if name != "trim only":
            met = cut >= REQUIRED_CUT and prefix >= base_prefix and all(r["recoverable"] == 1.0 for r in rows)
            verdict = f"  rule {'MET' if met else 'not met'} (cut >= {REQUIRED_CUT:.0%}, prefix >= {base_prefix:.3f}, all recoverable)"
        print(f"{name:10s} mean_input_kb={size:7.1f} cut={cut:6.1%} mean_prefix={prefix:.3f} "
              f"min_prefix={min(r['min_prefix_share'] for r in rows):.3f} "
              f"broke_prefix={sum(r['calls_that_broke_the_prefix'] for r in rows):3d} "
              f"recoverable={min(r['recoverable'] for r in rows):.3f} reduced={sum(r['outputs_reduced'] for r in rows)}{verdict}")
    return 0


def transcript_from_file_inputs(items: list[dict]) -> list[list[dict]]:
    return [items[:end] for end in range(1, len(items) + 1)]


def _mean(rows: list[dict], key: str) -> float:
    return sum(r[key] for r in rows) / len(rows)


if __name__ == "__main__":
    sys.exit(main())
