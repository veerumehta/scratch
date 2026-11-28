#!/usr/bin/env bash
# Fills the visual-pass Plato (default :8765) with synthetic data: the bundled sample packs, a draft of mortgage-vocabulary-demo, and
# eleven made-up vocabulary proposals in two runs. Calls no provider. Safe to run again: it resets the proposals' states.
set -euo pipefail
PORT="${1:-8765}"
DATA="${2:-/tmp/plato-visual-v280-ui}"
HERE="$(cd "$(dirname "$0")" && pwd)"
B="localhost:$PORT/api/v1"
post() { curl -sf -X POST -H "Idempotency-Key: $(uuidgen)" -H 'content-type: application/json' -d "$2" "$B/$1" >/dev/null; }
post packs/initialize '{}'
curl -sf -X DELETE -H "Idempotency-Key: $(uuidgen)" "$B/packs/drafts/mortgage-vocabulary-demo" >/dev/null || true
post packs/drafts/mortgage-vocabulary-demo '{"from_version":"0.1.0"}'
# A made-up pack whose manifest declares an ontology file, so Apply to draft and Export both succeed.
DEMO=vocab-demo-ontology
curl -sf -X DELETE -H "Idempotency-Key: $(uuidgen)" "$B/packs/drafts/$DEMO" >/dev/null || true
post packs/drafts/$DEMO '{}'
cd /Users/sangit/src/japes-v280-ui
PY="/Users/sangit/src/japes/.venv/bin/python"
for part in manifest ontology; do
  curl -sf -X PUT -H "Idempotency-Key: $(uuidgen)" -H 'content-type: application/json' \
    -d "$(PYTHONPATH=. "$PY" "$HERE/demo_ontology_pack.py" $part)" "$B/packs/drafts/$DEMO" >/dev/null
done
for pack in $DEMO mortgage-vocabulary-demo; do
  PYTHONPATH=. "$PY" "$HERE/seed_review.py" $pack demo "$DATA/plato.sqlite"
done
echo "open http://localhost:$PORT/api/v1/vocabulary/ui?pack=$DEMO"
