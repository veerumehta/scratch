#!/usr/bin/env python3
"""Write the Revolution JTBD set into a throwaway pack folder with the SDK importer; reads files only, no model, no Plato.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

usage: build_revolution_pack.py [--jtbds JSON] [--out DIR]

Each section becomes a policy of `procedure` rules (rule id = the JTBD mnemonic); each investor block becomes an overlay policy. The pack
id carries no Acra name, so a run on it cannot touch an Acra draft. Prints the counts the baseline note quotes.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import yaml
from jazzx_sdk.pipelines.policy.jtbdset import import_jtbdset, metrics_of

JTBDS = Path("/Users/sangit/src/kernel-lab/codec-suite/workflows/customers/revolution/jtbds.json")
OUT = Path(__file__).resolve().parent / "packs" / "revolution_home_mortgage_policy"
PACK_ID = "revolution-home-mortgage-policy"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--jtbds", type=Path, default=JTBDS)
    parser.add_argument("--out", type=Path, default=OUT)
    args = parser.parse_args()
    artifact = json.loads(args.jtbds.read_text(encoding="utf-8"))
    imported = import_jtbdset(artifact, pack_id=PACK_ID)
    policies = args.out / "policies"
    policies.mkdir(parents=True, exist_ok=True)
    for policy in imported.policies:
        document = {"policies": [policy.model_dump(mode="json", exclude_none=True)]}
        (policies / f"{policy.policy_id.lower()}.yaml").write_text(
            yaml.safe_dump(document, sort_keys=False, allow_unicode=True, width=100), encoding="utf-8")
    manifest = {"pack_id": PACK_ID, "pack_version": "0.1.0", "certification_status": "draft", "policies": {"dir": "policies"},
                "programs": {"core": [], **imported.programs}}
    (args.out / "pack_manifest.yaml").write_text(yaml.safe_dump(manifest, sort_keys=False, allow_unicode=True), encoding="utf-8")
    jobs = artifact.get("values") or []
    overlay_ids = {i for ids in imported.programs.values() for i in ids}
    base = [p for p in imported.policies if p.policy_id not in overlay_ids]
    overlay = {name: sum(len(p.rules) for p in imported.policies if p.policy_id in ids) for name, ids in imported.programs.items()}
    named = sum(1 for job in jobs if metrics_of(job, None))
    print(f"{len(jobs)} JTBDs; {len(imported.policies)} policies ({len(base)} base sections, "
          f"{sum(len(p.rules) for p in base)} base rules), {sum(len(p.rules) for p in imported.policies)} rules; overlay rules by program {overlay}")
    print(f"jobs declaring loan_metrics: {named}; none declared: {len(jobs) - named}")
    print(f"wrote {args.out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
