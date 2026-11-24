#!/usr/bin/env python3
"""Sum ledger.agreement() over a pack's stored python rule ledgers, read-only through the Plato API; no provider call.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

usage: acra_agreement.py PACK [--run RUN_ID] [--checkout CHECKOUT]

The ledgers are the `domain_extensions.ledger` blocks of the pack's python proposals. `agreement` is imported from CHECKOUT
(default the main japes tree), and its per-rule results are summed; shares are recomputed from the sums.
"""

from __future__ import annotations

import argparse
import json
import sys
import urllib.request

API = "http://localhost:8000/api/v1"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("pack")
    parser.add_argument("--run", default="")
    parser.add_argument("--checkout", default="/Users/sangit/src/japes")
    args = parser.parse_args()
    sys.path.insert(0, args.checkout)
    from jazzx_sdk.pipelines.policy.ledger import agreement

    url = f"{API}/authoring/review/{args.pack}/proposals?limit=1000" + (f"&run_id={args.run}" if args.run else "")
    total = {"rules": 0, "cases": 0, "agreed": 0, "incomplete": 0, "complete": 0, "dropped": 0}
    for item in json.load(urllib.request.urlopen(url)):
        rule = item.get("rule") or {}
        if not item["name"].endswith(".python") or (rule.get("condition") or {}).get("kind") != "python":
            continue
        result = agreement((rule.get("domain_extensions") or {}).get("ledger") or {})
        total["rules"] += 1
        for key in ("cases", "agreed", "incomplete", "complete", "dropped"):
            total[key] += result[key]
    total["agreed_share"] = total["agreed"] / total["cases"] if total["cases"] else None
    total["agreed_of_complete_share"] = total["agreed"] / total["complete"] if total["complete"] else None
    print(json.dumps(total, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
