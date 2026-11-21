#!/usr/bin/env python3
"""Re-run the Acra code stage on a copy of a trial pack and tally its independent cases; nothing is approved or merged.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

usage: acra_remeasure_cases.py SOURCE_PACK NEW_PACK [--types]

Copies SOURCE_PACK's draft into NEW_PACK, optionally appends the schema's `types:` block to its jtbd_template.yaml, starts one
python_jobs run per policy, waits, and counts from the run's proposals: rules, independent cases, cases the code answers otherwise
(a mismatch is a wrong verdict, an unknown answer or an error: the record keeps one count), and rules whose case call failed.
Needs Plato on :8000. Spends the code stage (about 0.15 USD for the Acra jobs).
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
TYPES_SCRIPT = HERE / "acra_schema_types.py"
PY = "/Users/sangit/src/japes/.venv/bin/python"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("source")
    parser.add_argument("new")
    parser.add_argument("--types", action="store_true")
    args = parser.parse_args()
    os.environ["ACRA_TRIAL"] = args.new
    os.environ.setdefault("ACRA_DIR", str(HERE.parents[1] / "coverage" / args.new))
    sys.path.insert(0, str(HERE))
    import httpx

    import acra_ledger_live as live

    live.SOURCE, live.TRIAL = args.source, args.new
    with httpx.Client(timeout=live.TIMEOUT_SECONDS, headers=live.HEAD) as http:
        live.copy(http)
        if args.types:
            block = subprocess.run([PY, str(TYPES_SCRIPT)], capture_output=True, text=True, check=True).stdout
            template = live._check(http.get(f"{live.API}/packs/drafts/{args.new}", params={"path": live.TEMPLATE}))["content"]
            if "\ntypes:" in template:
                sys.exit("the template already has a types block")
            live._check(http.put(f"{live.API}/packs/drafts/{args.new}", json={
                "rel_path": live.TEMPLATE, "content": template.rstrip("\n") + "\n\n" + block}))
            print("appended the types block")
        runs = {}
        for policy in live.POLICIES:
            run = live._check(http.post(f"{live.API}/authoring/extract/{args.new}/job-runs", json={"policy_id": policy}))
            runs[policy] = run["run_id"]
            print(f"job run {run['run_id']} for {policy}", flush=True)
        finished = {p: live._wait(http, r) for p, r in runs.items()}
        total = {"rules": 0, "cases": 0, "mismatched": 0, "rules_with_mismatch": 0, "case_call_failed": 0}
        for policy, run in finished.items():
            listing = live._check(http.get(f"{live.API}/authoring/review/{args.new}/proposals", params={"run_id": run["run_id"], "limit": 1000}))
            print(f"{policy}: {len(listing)} proposals listed, run says {run['proposals']}")
            for item in listing:
                rule = item.get("rule") or {}
                meta = json.dumps(rule)
                if '"independent_cases"' not in meta:
                    continue
                found = {k: _value(rule, k) for k in ("independent_cases", "independent_case_mismatches", "independent_case_failed")}
                total["rules"] += 1
                total["cases"] += found["independent_cases"] or 0
                total["mismatched"] += found["independent_case_mismatches"] or 0
                total["rules_with_mismatch"] += 1 if found["independent_case_mismatches"] else 0
                total["case_call_failed"] += 1 if found["independent_case_failed"] else 0
        print(json.dumps({"runs": runs, **total, "agreed": total["cases"] - total["mismatched"]}, indent=1))
    return 0


def _value(node, key):
    """The first value stored under ``key`` anywhere in the proposal's rule."""
    if isinstance(node, dict):
        for name, value in node.items():
            if name == key:
                return value
            found = _value(value, key)
            if found is not None:
                return found
    elif isinstance(node, list):
        for item in node:
            found = _value(item, key)
            if found is not None:
                return found
    return None


if __name__ == "__main__":
    sys.exit(main())
