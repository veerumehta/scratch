#!/usr/bin/env bash
# Start a throwaway Plato from the v280-ui worktree on a free port, on its own sqlite file, with no provider keys.
# Never touches :8000 or Postgres :55432 and never reads the checkout's .env.
set -euo pipefail
WT="${WT:-/Users/sangit/src/japes-v280-ui}"
PY=/Users/sangit/src/japes/.venv/bin/python
PORT="${1:-8765}"
DATA="${2:-/tmp/plato-visual-v280-ui}"
if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t >/dev/null 2>&1; then echo "port $PORT is taken" >&2; exit 1; fi
mkdir -p "$DATA"
# rdflib for the ontology reader, when install_rdflib.sh put it in $DATA/site (the repo venv stays untouched).
EXTRA=""; [ -d "$DATA/site" ] && EXTRA=":$DATA/site"
: > "$DATA/empty.env"
cd "$WT"
BASE=(env -i PATH="/usr/bin:/bin:/opt/homebrew/bin" HOME="$HOME"
  PYTHONPATH="$WT:$WT/jazzx_plato_client$EXTRA"
  JAPES_ENV_FILE="$DATA/empty.env" JAPES_ENVIRONMENT=local PORT="$PORT"
  PLATO_WIRING=plato.wiring.default:build PLATO_PROFILE=packs
  PLATO_DB_BACKEND=sqlite PLATO_SQLITE_PATH="$DATA/plato.sqlite"
  PLATO_PACK_BLOB_DIR="$DATA/blobs" PLATO_PACK_CACHE_DIR="$DATA/cache" JAPES_LOCAL_DATA_DIR="$DATA/documents"
  PLATO_LOCAL_TENANT=demo)
"${BASE[@]}" JAPES_RUN_MODE=job:migrate "$PY" -m plato > "$DATA/migrate.log" 2>&1 || { echo "migrate failed; see $DATA/migrate.log" >&2; exit 1; }
env -i PATH="/usr/bin:/bin:/opt/homebrew/bin" HOME="$HOME" \
  PYTHONPATH="$WT:$WT/jazzx_plato_client$EXTRA" \
  JAPES_ENV_FILE="$DATA/empty.env" JAPES_ENVIRONMENT=local PORT="$PORT" \
  PLATO_WIRING=plato.wiring.default:build PLATO_PROFILE=packs \
  PLATO_DB_BACKEND=sqlite PLATO_SQLITE_PATH="$DATA/plato.sqlite" \
  PLATO_PACK_BLOB_DIR="$DATA/blobs" PLATO_PACK_CACHE_DIR="$DATA/cache" JAPES_LOCAL_DATA_DIR="$DATA/documents" \
  PLATO_LOCAL_TENANT=demo JAPES_RUN_MODE=server \
  nohup "$PY" -m plato > "$DATA/plato.log" 2>&1 &
echo "pid $!; log $DATA/plato.log"
for _ in $(seq 60); do
  if curl -sf "localhost:$PORT/health" >/dev/null; then echo "healthy on :$PORT"; exit 0; fi
  sleep 1
done
echo "not healthy; see $DATA/plato.log" >&2
exit 1
