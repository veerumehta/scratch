"""Stage D acceptance: per file, the share of triples that survive K9's round trip (its spike mapping) and the same file read with
`read_ontology` (labels, IRIs and every domain kept). No provider call, no write; reads the files given.

    PYTHONPATH=<japes checkout>:<rdflib> python3 measure_stage_d.py <spike script> <ttl file>...

Author: Virendra Mehta <virendra.mehta@jazzx.ai>
"""

from __future__ import annotations

import contextlib
import importlib.util
import io
import sys
from pathlib import Path

from jazzx_sdk.fabric.graph.ontology_io.read import read_ontology


def main() -> int:
    spike_path, files = sys.argv[1], sys.argv[2:]
    spec = importlib.util.spec_from_file_location("spike", spike_path)
    spike = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(spike)
    total_spike = total_read = total = 0
    print(f"{'file':44} {'triples':>8} {'spike':>8} {'read_ontology':>14}  worst lost predicates (read_ontology)")
    for path in files:
        with contextlib.redirect_stdout(io.StringIO()):
            kept_spike, triples = spike.report(path, 0)
        read = read_ontology(Path(path), resolve_imports=True)
        worst = ", ".join(f"{p} {l.lost}" for p, l in read.loss.worst(3))
        print(f"{Path(path).name:44} {triples:8} {100 * kept_spike // max(triples, 1):7}% {100 * read.loss.kept // max(read.loss.read, 1):13}%  {worst}")
        total_spike, total_read, total = total_spike + kept_spike, total_read + read.loss.kept, total + triples
    print(f"{'overall':44} {total:8} {100 * total_spike // max(total, 1):7}% {100 * total_read // max(total, 1):13}%")
    return 0


if __name__ == "__main__":
    sys.exit(main())
