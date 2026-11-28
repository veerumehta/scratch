"""Prints the JSON bodies that put a made-up demo pack's two files into a draft: a manifest that declares an ontology file, and
that ontology (two entities and one relationship). Invented, no real data. Usage: demo_ontology_pack.py manifest|ontology"""
import json
import sys

from jazzx_sdk.fabric.graph import Concept, Relationship, Vocabulary
from jazzx_sdk.fabric.graph.pack_ontology import to_pack_ontology
from jazzx_sdk.fabric.graph.vocabulary import TypeRef

PACK = "vocab-demo-ontology"
MANIFEST = (f"pack_id: {PACK}\npack_name: Vocabulary demo with an ontology file\npack_version: 0.1.0\ncertification_status: draft\n"
            "domain: residential_lending\nsegment: demo\nregulatory_context: []\nontology: ontology.yaml\n")
vocabulary = Vocabulary(pack_id=PACK, concepts=[Concept(name="Loan", description="Money lent"),
                                                Concept(name="Account", description="A ledger of a customer")],
                        relationships=[Relationship(source="Account", predicate="holds", target=TypeRef(kind="concept", name="Loan"))])
which = sys.argv[1]
print(json.dumps({"rel_path": "pack_manifest.yaml", "content": MANIFEST} if which == "manifest"
                 else {"rel_path": "ontology.yaml", "content": to_pack_ontology(vocabulary)}))
