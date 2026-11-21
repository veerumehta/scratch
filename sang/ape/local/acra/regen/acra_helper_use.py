#!/usr/bin/env python3
"""Count which rules_lib helpers the stored python rules of a pack call, and how many coerce a case field by hand; no provider call.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

usage: acra_helper_use.py PACK [--run RUN_ID] [--ids-of OTHER_PACK]

Counts rules, not occurrences. A hand coercion is a call to `Decimal(`, `float(` or `int(` whose argument reads the case context:
`ctx[...]`, `ctx.get(...)`, or a name assigned from one of those (one level; a value passed through other names is not followed).
`--exclude` drops rule ids ending in the given text; `--ids-of` limits the count to the rule ids the other pack also holds, so two packs are compared on the same jobs.
"""

from __future__ import annotations

import argparse
import ast
import json
import sys
import urllib.request
from collections import Counter

API = "http://localhost:8000/api/v1"
HELPERS = ("to_decimal", "to_int", "flag", "norm", "day", "close", "latest", "percent")
COERCIONS = ("Decimal", "float", "int")


def rules_of(pack: str, run: str = "") -> dict[str, str]:
    """Rule id to python source for the pack's python rule proposals (one run's with ``run``)."""
    url = f"{API}/authoring/review/{pack}/proposals?limit=1000" + (f"&run_id={run}" if run else "")
    found = {}
    for item in json.load(urllib.request.urlopen(url)):
        rule = item.get("rule") or {}
        condition = rule.get("condition") or {}
        if item["name"].endswith(".python") and condition.get("kind") == "python":
            found[rule["rule_id"]] = condition["source"]
    return found


def reads_context(node: ast.AST, ctx: str, held: set[str]) -> bool:
    for sub in ast.walk(node):
        if isinstance(sub, ast.Name) and sub.id in held:
            return True
        if isinstance(sub, ast.Subscript) and isinstance(sub.value, ast.Name) and sub.value.id == ctx:
            return True
        if (isinstance(sub, ast.Call) and isinstance(sub.func, ast.Attribute) and sub.func.attr == "get"
                and isinstance(sub.func.value, ast.Name) and sub.func.value.id == ctx):
            return True
    return False


def profile(source: str) -> tuple[set[str], set[str]]:
    """(rules_lib helpers called, hand coercions of a case field) in one rule's source."""
    tree = ast.parse(source)
    used = {n.func.attr for n in ast.walk(tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute)
            and isinstance(n.func.value, ast.Name) and n.func.value.id == "rules_lib"}
    function = next((n for n in tree.body if isinstance(n, ast.FunctionDef) and n.args.args), None)
    if function is None:
        return used, set()
    ctx = function.args.args[0].arg
    held: set[str] = set()
    for node in ast.walk(function):
        if isinstance(node, ast.Assign) and reads_context(node.value, ctx, set()):
            held.update(t.id for t in node.targets if isinstance(t, ast.Name))
    coerced = {n.func.id for n in ast.walk(function) if isinstance(n, ast.Call) and isinstance(n.func, ast.Name)
               and n.func.id in COERCIONS and any(reads_context(a, ctx, held) for a in n.args)}
    return used, coerced


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("pack")
    parser.add_argument("--run", default="")
    parser.add_argument("--ids-of", default="")
    parser.add_argument("--exclude", action="append", default=[], help="a rule id suffix to leave out (repeatable)")
    args = parser.parse_args()
    rules = rules_of(args.pack, args.run)
    if args.ids_of:
        rules = {k: v for k, v in rules.items() if k in rules_of(args.ids_of)}
    rules = {k: v for k, v in rules.items() if not any(k.endswith(x) for x in args.exclude)}
    helpers, coercions, any_coercion = Counter(), Counter(), 0
    for source in rules.values():
        used, coerced = profile(source)
        helpers.update(used & set(HELPERS))
        coercions.update(coerced)
        any_coercion += 1 if coerced else 0
    print(json.dumps({"pack": args.pack, "rules": len(rules), "rules_using": {h: helpers[h] for h in HELPERS},
                      "rules_with_a_hand_coercion": any_coercion, "by_call": {c: coercions[c] for c in COERCIONS}}, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
