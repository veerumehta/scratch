"""Offline measure of how stable the model input's prefix stays across the calls of one run when
``InputFilter`` trims it (no provider call, no spend).

Each call re-sends the whole history plus the newest items; a provider's prompt cache only helps
while the rendered input starts the same as the call before. Per call this renders the filtered input
and reports the share of the previous call's input that is still its prefix, for each filter variant.

Replays a synthetic tool-loop transcript, or ``--transcript FILE`` (a JSON list of input items, for
example scrubbed from a recorded trace). Run with the checkout on ``PYTHONPATH``.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>
"""

from __future__ import annotations

import argparse
import inspect
import json
import os
import random
import sys
from types import SimpleNamespace

from jazzx_sdk.agents.run_kit import InputFilter

DEFAULT_CALLS = 60
DEFAULT_BUDGET_KB = 200
OUTPUT_MIN_CHARS = 2_000
OUTPUT_MAX_CHARS = 20_000
BROKEN_BELOW = 0.99
#: (label, InputFilter keyword arguments); a variant whose keyword the checkout lacks is skipped.
VARIANTS = [
    ("default", {}),
    ("no slack", {"slack_fraction": 0.0}),
    ("slack 0.3", {"slack_fraction": 0.3}),
    ("slack 0.5", {"slack_fraction": 0.5}),
]


def synthetic_transcript(calls: int, seed: int) -> list[list[dict]]:
    """The input of each of ``calls`` model calls of one tool loop: the history so far."""
    rng = random.Random(seed)
    history: list[dict] = [{"role": "user", "content": "investigate"}]
    inputs = [list(history)]
    for i in range(calls - 1):
        history += [
            {"type": "reasoning", "id": f"rs{i}", "summary": []},
            {"type": "function_call", "call_id": f"c{i}", "name": "grep", "arguments": f'{{"q": "{i}"}}'},
            {"type": "function_call_output", "call_id": f"c{i}",
             "output": "x" * rng.randint(OUTPUT_MIN_CHARS, OUTPUT_MAX_CHARS)},
        ]
        inputs.append(list(history))
    return inputs


def transcript_from_file(path: str) -> list[list[dict]]:
    """One input per item boundary after the first user message of a recorded item list."""
    with open(path, encoding="utf-8") as handle:
        items = json.load(handle)
    return [items[:end] for end in range(1, len(items) + 1)]


def common_prefix(first: str, second: str) -> int:
    limit = min(len(first), len(second))
    low = 0
    while low < limit and first[low] == second[low]:
        low += 1
    return low


def measure(inputs: list[list[dict]], budget_kb: int, kwargs: dict) -> dict:
    trim = InputFilter(budget_kb, **kwargs)
    previous = ""
    shares: list[float] = []
    sizes: list[int] = []
    for items in inputs:
        data = SimpleNamespace(model_data=SimpleNamespace(input=list(items)))
        rendered = json.dumps(trim(data).input, default=str)
        sizes.append(len(rendered))
        if previous:
            shares.append(common_prefix(previous, rendered) / len(previous))
        previous = rendered
    return {
        "calls": len(inputs),
        "mean_input_kb": round(sum(sizes) / len(sizes) / 1024, 1),
        "mean_prefix_share": round(sum(shares) / len(shares), 3) if shares else 1.0,
        "min_prefix_share": round(min(shares), 3) if shares else 1.0,
        "calls_that_broke_the_prefix": sum(1 for share in shares if share < BROKEN_BELOW),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--transcript", help="JSON list of input items (default: a synthetic loop)")
    parser.add_argument("--calls", type=int, default=DEFAULT_CALLS)
    parser.add_argument("--budget-kb", type=int, default=DEFAULT_BUDGET_KB)
    parser.add_argument("--seed", type=int, default=0)
    args = parser.parse_args()
    inputs = (transcript_from_file(args.transcript) if args.transcript
              else synthetic_transcript(args.calls, args.seed))
    accepted = set(inspect.signature(InputFilter.__init__).parameters)
    print(f"checkout: {os.path.dirname(inspect.getfile(InputFilter))}")
    for label, kwargs in VARIANTS:
        if not set(kwargs) <= accepted:
            print(f"{label}: skipped (not supported by this checkout)")
            continue
        print(f"{label}: {json.dumps(measure(inputs, args.budget_kb, kwargs))}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
