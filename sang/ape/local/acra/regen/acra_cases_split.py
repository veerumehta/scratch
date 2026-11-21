#!/usr/bin/env python3
"""Run each stored python rule's own cases locally and count agreed, wrong verdict, unknown answer and exception apart.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

usage: acra_cases_split.py PACK [--run RUN_ID] [--lib CHECKOUT]

Reads the rules from Plato's proposal list for PACK (all python rules, or one run's with --run) and executes them against the
rules_lib of CHECKOUT (default the served worktree). No provider call. The cases are the ones stored on each rule, written
by its own code writer; the independent cases are not stored, only their counts, so this is not the independent-case figure.
"""

from __future__ import annotations

import argparse
import json
import sys
import urllib.request
from collections import Counter

API = "http://localhost:8000/api/v1"
SERVED = "/Users/sangit/src/japes-plato"
EXPECTED = {"satisfied": True, "violated": False}


def verdict(outcome) -> str:
    """`satisfied`, `violated` or `unknown` for a rule's return value (a bool, a (bool, evidence) pair, or None)."""
    result = outcome[0] if isinstance(outcome, tuple) else outcome
    return {True: "satisfied", False: "violated"}.get(result, "unknown") if result is None or isinstance(result, bool) else "unknown"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("pack")
    parser.add_argument("--run", default="")
    parser.add_argument("--lib", default=SERVED)
    args = parser.parse_args()
    sys.path.insert(0, args.lib)
    import jazzx_sdk.rules.lib as lib

    sys.modules["rules_lib"] = lib
    url = f"{API}/authoring/review/{args.pack}/proposals?limit=1000" + (f"&run_id={args.run}" if args.run else "")
    rules = [p["rule"] for p in json.load(urllib.request.urlopen(url)) if p.get("rule") and p["name"].endswith(".python")]
    tally, by_rule = Counter(), {}
    for rule in rules:
        condition = rule["condition"]
        if condition.get("kind") != "python":
            continue
        namespace: dict = {}
        exec(condition["source"], namespace)  # noqa: S102 - the pack's own generated rule, read from a local Plato
        counts = Counter()
        for case in condition.get("cases") or []:
            want = case["expected"]
            try:
                got = verdict(namespace[condition["entrypoint"]](dict(case["context"])))
            except Exception:  # noqa: BLE001 - an exception is its own count
                got = "exception"
            counts["agreed" if got == want else {"unknown": "unknown", "exception": "exception"}.get(got, "wrong verdict")] += 1
        by_rule[rule["rule_id"]] = counts
        tally.update(counts)
    cases = sum(tally.values())
    print(json.dumps({"rules": len(by_rule), "cases": cases, **{k: tally[k] for k in ("agreed", "wrong verdict", "unknown", "exception")},
                      "rules_with_a_disagreement": sum(1 for c in by_rule.values() if set(c) - {"agreed"}),
                      "lib": getattr(lib, "LIB_VERSION", "?")}, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
