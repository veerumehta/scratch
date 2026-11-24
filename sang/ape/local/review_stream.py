"""Live view of a `claude -p --output-format stream-json` review, and the final result for the caller.

Author: Virendra Mehta <virendra.mehta@jazzx.ai>

    claude -p ... --output-format stream-json --verbose | review_stream.py RESULT_JSON LABEL

Reads the event stream on stdin and prints, as each message completes, the findings it carries
(`[DEFECT]`, `[NOTE]`, `[SYMMETRY]`, `[PLACEMENT]`, `[RISK]` headlines and, on a fix round, the `WAS:` lines),
prefixed with LABEL. With REVIEW_LIVE_TOOLS=1 it also names each file the reviewer reads. The `result`
event, which has the same shape `--output-format json` returns, is written to RESULT_JSON; nothing is
written when the stream ends without one, so the caller reads that as a failed pass.
"""

import json
import os
import re
import sys

FINDING = re.compile(r"^\s*(\[(DEFECT|NOTE|SYMMETRY|PLACEMENT|RISK)\]|WAS:)")
HEADLINE_CHARS = 300
TOOL_ARGS = ("file_path", "path", "pattern", "command")


def emit(label: str, text: str) -> None:
    print(f"  [{label}] {text}", flush=True)


def tool_line(block: dict) -> str:
    args = block.get("input") or {}
    detail = next((str(args[k]) for k in TOOL_ARGS if args.get(k)), "")
    return f"{block.get('name', 'tool')} {detail}"[:HEADLINE_CHARS]


def main() -> int:
    result_path, label = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else "") or "review"
    show_tools = bool(os.environ.get("REVIEW_LIVE_TOOLS"))
    seen: set[str] = set()
    for raw in sys.stdin:
        try:
            event = json.loads(raw)
        except ValueError:
            continue
        kind = event.get("type")
        if kind == "result":
            with open(result_path, "w") as handle:
                json.dump(event, handle)
        elif kind == "assistant":
            for block in (event.get("message") or {}).get("content") or []:
                if block.get("type") == "tool_use" and show_tools:
                    emit(label, tool_line(block))
                elif block.get("type") == "text":
                    for line in str(block.get("text", "")).splitlines():
                        if FINDING.match(line) and line.strip() not in seen:
                            seen.add(line.strip())
                            emit(label, line.strip()[:HEADLINE_CHARS])
    return 0


if __name__ == "__main__":
    sys.exit(main())
