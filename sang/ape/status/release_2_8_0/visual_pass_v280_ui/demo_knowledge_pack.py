"""Prints the JSON body that puts one file of a made-up demo pack into a draft. Invented food-safety rules, no real data.
Usage: demo_knowledge_pack.py a|b manifest|policy|taxonomy

  kn-demo-a  three rules (a cooking limit, the corrective action it triggers, a log that verifies it) that cite haccp.md
  kn-demo-b  another kitchen's rules: its cooking limit differs, and it has a cooling rule that A lacks
Both use the food-safety taxonomy the knowledge tests ship (rule types, severities and conflict types of their own).
"""
import json
import os
import sys
from pathlib import Path

import yaml

TAXONOMY = Path(os.environ.get("WT", "/Users/sangit/src/japes-v280-ui2"), "tests/fixtures/knowledge/food_safety/taxonomy.yaml").read_text()


def rule(rule_id, value, rule_type, links=(), cites=()):
    return {"rule_id": rule_id, "description": f"{rule_id} at {value}", "action": "deny",
            "condition": {"kind": "expression", "field": "temp", "operator": "<=", "value": value},
            **({"citations": list(cites)} if cites else {}),
            "domain_extensions": {"knowledge": {"rule_type": rule_type, **({"links": list(links)} if links else {})}}}


RULES = {
    "a": [rule("cooking_temp", 165, "critical_limit", cites=["haccp.md#1"]),
          rule("discard_batch", 70, "corrective_action", links=[{"to": "cooking_temp", "type": "triggers", "strength": 3}], cites=["haccp.md#2"]),
          rule("temp_log", 5, "record_keeping", links=[{"to": "cooking_temp", "type": "verifies"}], cites=["haccp.md#3"])],
    "b": [rule("cooking_temp", 155, "critical_limit"), rule("cooling_time", 120, "critical_limit"),
          rule("temp_log", 5, "record_keeping", links=[{"to": "cooking_temp", "type": "verifies"}])],
}
which, part = sys.argv[1], sys.argv[2]
pack = f"kn-demo-{which}"
policy = {"policies": [{"policy_id": "haccp", "version": "1", "name": "Food safety", "description": "Invented demo rules",
                        "policy_type": "institutional", "effective_date": "2020-01-01", "pack_id": pack, "rules": RULES[which]}]}
manifest = {"pack_id": pack, "pack_name": f"Knowledge demo {which.upper()}", "pack_version": "0.1.0", "certification_status": "draft",
            "domain": "food_service", "segment": "demo", "regulatory_context": [], "policies": {"core": "policies/haccp.yaml"},
            "knowledge": "knowledge_taxonomy.yaml"}
files = {"manifest": ("pack_manifest.yaml", yaml.safe_dump(manifest, sort_keys=False)),
         "policy": ("policies/haccp.yaml", yaml.safe_dump(policy, sort_keys=False)), "taxonomy": ("knowledge_taxonomy.yaml", TAXONOMY)}
rel_path, content = files[part]
print(json.dumps({"rel_path": rel_path, "content": content}))
