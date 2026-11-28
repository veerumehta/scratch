"""Prints the JSON body that puts one file of a made-up demo pack into a draft. Invented, no real data.
Usage: demo_ontology_pack.py base-manifest|base-ontology|manifest|ontology|prose

  vocab-demo-base      an ontology file with one entity (Party), the pack the demo depends on
  vocab-demo-ontology  an ontology file (Loan, Account, one relationship), a dependency on the base pack, the tier `standards`
                       owned by the base pack, and document kinds (extraction/prose.yaml)
"""
import json
import sys

from jazzx_sdk.fabric.graph import Concept, Relationship, Vocabulary
from jazzx_sdk.fabric.graph.pack_ontology import to_pack_ontology
from jazzx_sdk.fabric.graph.vocabulary import TypeRef

BASE, PACK = "vocab-demo-base", "vocab-demo-ontology"


def manifest(pack_id: str, extra: str = "") -> str:
    return (f"pack_id: {pack_id}\npack_name: Vocabulary demo ({pack_id})\npack_version: 0.1.0\ncertification_status: draft\n"
            f"domain: residential_lending\nsegment: demo\nregulatory_context: []\nontology: ontology.yaml\n{extra}")


FILES = {
    "base-manifest": ("pack_manifest.yaml", manifest(BASE)),
    "base-ontology": ("ontology.yaml", to_pack_ontology(Vocabulary(pack_id=BASE, concepts=[
        Concept(name="Party", description="Someone who takes part in a loan", tier="standards")]))),
    "manifest": ("pack_manifest.yaml", manifest(PACK, f"tiers: {{standards: {BASE}}}\ndepends_on:\n  - pack_id: {BASE}\n")),
    "ontology": ("ontology.yaml", to_pack_ontology(Vocabulary(
        pack_id=PACK, concepts=[Concept(name="Loan", description="Money lent"), Concept(name="Account", description="A ledger of a customer")],
        relationships=[Relationship(source="Account", predicate="holds", target=TypeRef(kind="concept", name="Loan"))]))),
    "prose": ("extraction/prose.yaml", "tiers: [standards]\ndocument_kinds:\n  policy: Extract every loan type, requirement and limit.\n"
              "  form: Extract every field and section.\n  default: Extract all significant concepts and relationships.\n"
              "detect:\n  form: ['*form*']\n  policy: ['*policy*']\ndefault_document_kind: default\n"),
}
rel_path, content = FILES[sys.argv[1]]
print(json.dumps({"rel_path": rel_path, "content": content}))
