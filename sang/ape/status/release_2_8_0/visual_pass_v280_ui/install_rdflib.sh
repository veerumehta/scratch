#!/usr/bin/env bash
# Optional: installs rdflib (the `ontology` extra) into the visual-pass data directory only, so the ontology reader works there while the
# repo venv stays as it is. It downloads from PyPI. Run it before start_local.sh (or stop, run it, start again).
set -euo pipefail
DATA="${1:-/tmp/plato-visual-v280-ui}"
mkdir -p "$DATA"
/Users/sangit/src/japes/.venv/bin/python -m pip install --quiet --target "$DATA/site" rdflib
echo "rdflib installed in $DATA/site"
