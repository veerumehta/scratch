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
# Made-up demo packs: a base pack and a pack that depends on it, both declaring an ontology file, the second with the tier `standards`
# owned by the base pack and with document kinds. Apply, Export, the closure layers and the kind picker all have something to show.
BASE=vocab-demo-base
DEMO=vocab-demo-ontology
PY="/Users/sangit/src/japes/.venv/bin/python"
cd /Users/sangit/src/japes-v280-ui
put() {  # put <pack> <part>
  curl -sf -X PUT -H "Idempotency-Key: $(uuidgen)" -H 'content-type: application/json' \
    -d "$(PYTHONPATH=. "$PY" "$HERE/demo_ontology_pack.py" "$2")" "$B/packs/drafts/$1" >/dev/null
}
for pack in $BASE $DEMO; do
  curl -sf -X DELETE -H "Idempotency-Key: $(uuidgen)" "$B/packs/drafts/$pack" >/dev/null || true
  post packs/drafts/$pack '{}'
done
put $BASE base-manifest; put $BASE base-ontology
put $DEMO manifest; put $DEMO ontology; put $DEMO prose
for pack in $DEMO mortgage-vocabulary-demo; do
  PYTHONPATH=. "$PY" "$HERE/seed_review.py" $pack demo "$DATA/plato.sqlite"
done
echo "open http://localhost:$PORT/api/v1/vocabulary/ui?pack=$DEMO"
