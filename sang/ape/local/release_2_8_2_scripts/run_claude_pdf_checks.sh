#!/usr/bin/env bash
# One-off direct live PDF checks on claude-haiku-5-5. Run by the owner in a regular shell that has ANTHROPIC_API_KEY set.
# Synthetic documents only. Spend counts against the 5 USD cap (about 0.56 spent before the luna run); the scripts append to the shared ledger
# with path "direct" and stop at their own hard stop. L1 runs first, L2 and L4 only if L1 was accepted.
set -euo pipefail
[ -n "${ANTHROPIC_API_KEY:-}" ] || { echo "ANTHROPIC_API_KEY is empty in this shell" >&2; exit 1; }
LIVE=/private/tmp/claude-506/-Users-sangit-src-japes/0ada5688-2795-449b-bc12-2468a883386a/scratchpad/live
PY=/Users/sangit/src/japes/.venv/bin/python
export LIVE_MODEL=claude-haiku-5-5
export PYTHONPATH=/Users/sangit/src/japes-v282:$LIVE
cd /Users/sangit/src/japes-v282
echo "== L1 wire shape"; "$PY" "$LIVE/l1_wire.py" 2>&1 | tee /tmp/claude_l1.out
if grep -q -i -E "accepted|3/3" /tmp/claude_l1.out; then
  echo "== L2 per-page cost (pdf)"; "$PY" "$LIVE/l2_cost.py" pdf 1 2>&1 | tee /tmp/claude_l2.out
  echo "== L4 agreement"; "$PY" "$LIVE/l4_agree.py" 2>&1 | tee /tmp/claude_l4.out
else
  echo "L1 not accepted; L2 and L4 skipped"
fi
echo "ledger tail:"; tail -5 "$LIVE/ledger.jsonl"
