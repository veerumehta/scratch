#!/usr/bin/env bash
# Run the local Plato (:8000) from its own git worktree, pinned to a commit, so a branch switch in
# the main checkout cannot change the code a running server lazily imports.
#
# Author: Virendra Mehta <virendra.mehta@jazzx.ai>
#
#   plato_worktree.sh pin [<rev>]   create or move the worktree to <rev> (default: main checkout's HEAD)
#   plato_worktree.sh start         start Plato from the worktree (refuses if :8000 is taken)
#   plato_worktree.sh stop          stop whatever Plato listens on :8000
#   plato_worktree.sh restart [<rev>]  stop, pin, start
#   plato_worktree.sh status        the worktree's commit and the server's health
#
# Stopping or moving a running server kills the extraction runs it holds, so `stop`, `pin` and `restart` refuse (exit 3)
# while any extraction run is active (running with a heartbeat in the last STALE_SECONDS), and when the table cannot be
# read. `--dry-run` runs the check and says what would happen without touching anything. The override is
# `--override-active-runs=<run ids as listed, comma-separated>`: it names the runs it overrides, so it cannot be a default,
# and it is for the user to type.
#
# State that must survive a re-pin lives in the main checkout and is named absolutely: the env file,
# pack blobs and cache, and documents. The database is Postgres, named by the env file.
set -euo pipefail

MAIN=/Users/sangit/src/japes
WT=/Users/sangit/src/japes-plato
PORT=8000
LOG="$MAIN/.plato-local.log"
HEALTH_WAIT_SECONDS=60

# `|| true`: lsof exits 1 when nothing listens, and under `set -eo pipefail` that ended `stop`, and so
# `restart`, silently before it could start anything.
listener() { lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t 2>/dev/null | head -1 || true; }

# A run with no heartbeat this long counts as stopped (EXTRACTION_STALE_SECONDS in jazzx_sdk/server/policy_extract_runs.py).
STALE_SECONDS=300
PSQL="$(command -v psql || echo /opt/homebrew/bin/psql)"
REFUSED=3

# "<run id> <pack id>" for each extraction run that is active, one per line. Non-zero when the table cannot be read: a guard
# that cannot see the runs must not let a restart through.
active_runs() {
  local url re
  url="$(grep -m1 '^DB_ASYNC_CONNECTION_STR=' "$MAIN/.env" | cut -d= -f2-)"
  re='^postgresql(\+asyncpg)?://([^:/@]+):([^@]*)@([^:/]+):([0-9]+)/([^?]+)'
  [[ "$url" =~ $re ]] || { echo "cannot read the database address from $MAIN/.env" >&2; return 1; }
  PGPASSWORD="${BASH_REMATCH[3]}" "$PSQL" -h "${BASH_REMATCH[4]}" -p "${BASH_REMATCH[5]}" -U "${BASH_REMATCH[2]}" \
    -d "${BASH_REMATCH[6]}" -At -c "select run_id || ' ' || pack_id from japes_policy_extraction_run where status = 'running' and heartbeat_at > now() - interval '$STALE_SECONDS seconds' order by started_at"
}

# Exits $REFUSED, before anything is touched, when a server is up and an extraction run is active (or cannot be ruled out).
guard_runs() {
  [ -z "$(listener)" ] && return 0
  local runs ids
  runs="$(active_runs)" || { echo "refusing: cannot tell whether an extraction run is active" >&2; exit "$REFUSED"; }
  [ -z "$runs" ] && return 0
  ids="$(printf '%s\n' "$runs" | cut -d' ' -f1 | paste -sd, -)"
  if [ "$OVERRIDE_RUNS" = "$ids" ]; then
    echo "OVERRIDE: the user chose to kill these active runs: $ids" >&2
    return 0
  fi
  echo "refusing: extraction runs are active, and stopping the server kills them:" >&2
  printf '%s\n' "$runs" | sed 's/^/  /' >&2
  echo "wait for them to end; the user can override by typing --override-active-runs=<the run ids above, comma-separated>" >&2
  exit "$REFUSED"
}

pin() {
  guard_runs
  local rev="${1:-$(git -C "$MAIN" rev-parse HEAD)}"
  if [ ! -d "$WT" ]; then
    git -C "$MAIN" worktree add --detach "$WT" "$rev"
  else
    git -C "$WT" checkout --detach "$rev"
  fi
  # The submodule from the main checkout's clone: no network, same commit the tree records.
  # safe.directory per command: git refuses the main checkout's module dir otherwise.
  git -C "$WT" -c protocol.file.allow=always -c submodule.common.url="$MAIN/common" \
    -c safe.directory="$MAIN/.git/modules/common" -c safe.directory="$MAIN/common" \
    submodule update --init common
  echo "pinned $WT at $(git -C "$WT" log --oneline -1)"
}

start() {
  if [ -n "$(listener)" ]; then
    echo "port $PORT is taken (pid $(listener)); stop it first" >&2
    exit 1
  fi
  [ -d "$WT" ] || pin
  (
    cd "$WT"
    export VIRTUAL_ENV="$MAIN/.venv" PATH="$MAIN/.venv/bin:$PATH"
    export JAPES_ENV_FILE="$MAIN/.env" JAPES_ENVIRONMENT=local PORT="$PORT"
    export PLATO_WIRING=plato.wiring.default:build PLATO_PROFILE=packs
    export PLATO_PACK_BLOB_DIR="$MAIN/.plato-pack-blobs" PLATO_PACK_CACHE_DIR="$MAIN/.plato-pack-cache"
    export JAPES_LOCAL_DATA_DIR="$MAIN/documents"
    grep -q '^PLATO_DEFAULT_PACK=' "$MAIN/.env" 2>/dev/null || export PLATO_DEFAULT_PACK="${PLATO_DEFAULT_PACK:-acra-dscr-policy}"
    echo "=== $(date -u +%FT%TZ) start from $WT at $(git log --oneline -1)" >> "$LOG"
    nohup python -m plato >> "$LOG" 2>&1 &
  )
  for _ in $(seq "$HEALTH_WAIT_SECONDS"); do
    if curl -sf "localhost:$PORT/health" >/dev/null; then status; return; fi
    sleep 1
  done
  echo "not healthy after ${HEALTH_WAIT_SECONDS}s; see $LOG" >&2
  exit 1
}

stop() {
  local pid; pid="$(listener)"
  [ -z "$pid" ] && { echo "nothing on :$PORT"; return; }
  guard_runs
  [ "$DRY_RUN" = 1 ] && { echo "dry run: would stop pid $pid"; return; }
  kill "$pid"
  for _ in $(seq "$HEALTH_WAIT_SECONDS"); do [ -z "$(listener)" ] && { echo "stopped $pid"; return; }; sleep 1; done
  echo "pid $pid still listening" >&2
  exit 1
}

status() {
  [ -d "$WT" ] && echo "worktree: $(git -C "$WT" log --oneline -1)"
  local pid; pid="$(listener)"
  if [ -n "$pid" ]; then
    echo "server: pid $pid, cwd $(lsof -a -p "$pid" -d cwd -Fn | sed -n 's/^n//p'), $(curl -s "localhost:$PORT/health")"
  else
    echo "server: not running"
  fi
}

DRY_RUN=0
OVERRIDE_RUNS=""
ARGS=()
for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    --override-active-runs=*) OVERRIDE_RUNS="${arg#*=}" ;;
    *) ARGS+=("$arg") ;;
  esac
done
set -- ${ARGS[@]+"${ARGS[@]}"}

case "${1:-status}" in
  pin) guard_runs; [ "$DRY_RUN" = 1 ] && { echo "dry run: would pin ${2:-HEAD}"; exit 0; }; pin "${2:-}" ;;
  start) [ "$DRY_RUN" = 1 ] && { echo "dry run: would start"; exit 0; }; start ;;
  stop) stop ;;
  restart) stop; [ "$DRY_RUN" = 1 ] && { echo "dry run: would pin ${2:-HEAD} and start"; exit 0; }; pin "${2:-}"; start ;;
  status) status ;;
  *) echo "usage: $0 pin [rev] | start | stop | restart [rev] | status   (--dry-run, --override-active-runs=<ids>)" >&2; exit 2 ;;
esac
