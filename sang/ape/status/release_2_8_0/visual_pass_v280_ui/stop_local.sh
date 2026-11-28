#!/usr/bin/env bash
# Stop the throwaway visual-pass Plato (default :8765) and only that: it refuses if the listener's working directory is not the
# v280-ui worktree, so it can never stop the :8000 Plato or anything else.
set -euo pipefail
PORT="${1:-8765}"
PID="$(lsof -nP -iTCP:"$PORT" -sTCP:LISTEN -t 2>/dev/null | head -1 || true)"
[ -z "$PID" ] && { echo "nothing on :$PORT"; exit 0; }
CWD="$(lsof -a -p "$PID" -d cwd -Fn | sed -n 's/^n//p')"
[ "$CWD" = "/Users/sangit/src/japes-v280-ui" ] || [ "$CWD" = "/Users/sangit/src/japes-v280-ui2" ] || { echo "pid $PID on :$PORT runs from $CWD, not the v280-ui worktree; not stopping it" >&2; exit 1; }
kill "$PID" && echo "stopped $PID"
