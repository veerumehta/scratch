#!/usr/bin/env python3
"""Write a template block `types:` for the seed pack's case schema: each field the template reads, beside its declared type.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

usage: acra_schema_types.py [seed_pack_dir] [--out YAML]

Reads files only. The block is appended to a trial pack's jtbd_template.yaml (ACRA_TEMPLATE_EXTRA) so the code writer and the case
author are told a numeric field is a number, not text. A field the schema does not declare is left out and reported.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import yaml

SEED = Path("/Users/sangit/src/japes/plato/data/seed_packs/acra_dscr_policy")
#: JSON schema type to the template's type names (`str`, `int`, `float`, `bool`).
TYPE_NAMES = {"number": "float", "integer": "int", "boolean": "bool", "string": "str"}


def declared(prop: dict) -> str | None:
    """The template type name of one schema property (the non-null branch of an anyOf), or None when it is not a scalar."""
    options = prop.get("anyOf") or [prop]
    names = {TYPE_NAMES[o["type"]] for o in options if o.get("type") in TYPE_NAMES}
    return names.pop() if len(names) == 1 else None


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("seed", nargs="?", type=Path, default=SEED)
    parser.add_argument("--out", type=Path, default=None)
    args = parser.parse_args()
    properties = json.loads((args.seed / "schemas" / "loan_document_fields.json").read_text(encoding="utf-8"))["properties"]
    reads = yaml.safe_load((args.seed / "jtbd_template.yaml").read_text(encoding="utf-8"))["reads"]
    types, missing = {}, []
    for name in reads:
        kind = declared(properties[name]) if name in properties else None
        (types.__setitem__(name, kind) if kind else missing.append(name))
    text = "types:\n" + "".join(f"  {name}: {kind}\n" for name, kind in sorted(types.items()))
    if args.out:
        args.out.write_text(text, encoding="utf-8")
    else:
        print(text, end="")
    print(f"{len(types)} of {len(reads)} reads typed; not typed: {missing}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
