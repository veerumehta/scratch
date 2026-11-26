"""Stage D acceptance: per file, the share of triples that survive K9's round trip (its spike mapping) and the same file read with
`read_ontology` (labels, IRIs and every domain kept). No provider call, no write; reads the files given.

    PYTHONPATH=<japes checkout>:<rdflib> python3 measure_stage_d.py <spike script> <ttl file>...

Author: Virendra Mehta <virendra.mehta@jazzx.ai>
"""

from __future__ import annotations

import argparse
import contextlib
import importlib.util
import io
import sys
from pathlib import Path

from jazzx_sdk.fabric.graph.ontology_io.read import read_ontology


#: The share of triples that must survive, overall and for every file (fixed by the user for stage D).
FLOOR_PERCENT = 80


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("spike")
    parser.add_argument("files", nargs="+")
    parser.add_argument("--floor", type=int, default=FLOOR_PERCENT, help="percent of triples that must survive, overall and per file")
    args = parser.parse_args()
    spike_path, files = args.spike, args.files
    under: list[str] = []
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
        if 100 * read.loss.kept < args.floor * max(read.loss.read, 1):
            under.append(Path(path).name)
    print(f"{'overall':44} {total:8} {100 * total_spike // max(total, 1):7}% {100 * total_read // max(total, 1):13}%")
    if 100 * total_read < args.floor * max(total, 1):
        under.append("(overall)")
    if under:
        print(f"UNDER THE {args.floor}% FLOOR: {', '.join(under)}")
        return 1
    print(f"all at or above the {args.floor}% floor")
    return 0


if __name__ == "__main__":
    sys.exit(main())
