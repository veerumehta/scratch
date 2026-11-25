#!/usr/bin/env python3
"""Move SDK modules and rewrite every reference to them, then verify nothing was left behind.

Usage: move_modules.py <repo> <table.json> [--root jazzx_sdk.pack]

``table.json`` is ``{"old_basename": "new/dotted/relative/path"}`` relative to ``--root`` (a dotted package under the repo),
for example ``{"catalog_adopt": "catalog.adopt"}`` moves ``jazzx_sdk/pack/catalog_adopt.py`` to
``jazzx_sdk/pack/catalog/adopt.py``. The new package's ``__init__.py`` must already exist (written by hand, with its docstring).

What it does, in order:
1. ``git mv`` each file.
2. In every tracked text file, one regex pass rewrites ``<root>.<old>`` (dotted, not followed by a word character) and
   ``<root path>/<old>.py`` (file path form) to the new names. One pass, so a new name is never rewritten again.
3. Verifies: no tracked file still holds an old dotted or path name; no ``from <root> import <old>`` remains (AST);
   every new module imports; ``ruff check`` and ``lint-imports`` pass. Exits nonzero on any failure and leaves the tree as it is
   for inspection (the caller drops a failing move with ``git reset --hard`` and ``git clean``).
"""

from __future__ import annotations

import argparse
import ast
import json
import re
import subprocess
import sys
from pathlib import Path

SKIP_DIRS = ("node_modules/", ".git/")
TEXT_SUFFIXES_SKIPPED = (".png", ".jpg", ".jpeg", ".gif", ".ico", ".pdf", ".xlsx", ".zip", ".woff", ".woff2", ".ttf", ".docx")


def sh(*args: str, cwd: Path, check: bool = True) -> str:
    result = subprocess.run(args, cwd=cwd, capture_output=True, text=True)
    if check and result.returncode:
        sys.exit(f"FAILED: {' '.join(args)}\n{result.stdout}{result.stderr}")
    return result.stdout


def tracked_text_files(repo: Path) -> list[Path]:
    names = sh("git", "ls-files", "-z", cwd=repo).split("\0")
    return [repo / n for n in names if n and not n.startswith(SKIP_DIRS) and not n.endswith(TEXT_SUFFIXES_SKIPPED)]


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("repo")
    parser.add_argument("table")
    parser.add_argument("--root", default="jazzx_sdk.pack")
    args = parser.parse_args()
    repo, root = Path(args.repo).resolve(), args.root
    table: dict[str, str] = json.loads(Path(args.table).read_text())
    root_path = root.replace(".", "/")

    if sh("git", "status", "--porcelain", "--untracked-files=no", cwd=repo).strip():
        sys.exit("the tree has uncommitted changes; commit or reset first")

    for old, new in table.items():
        source = repo / root_path / f"{old}.py"
        target = repo / root_path / (new.replace(".", "/") + ".py")
        if not source.exists():
            sys.exit(f"missing {source}")
        if not (target.parent / "__init__.py").exists():
            sys.exit(f"{target.parent} has no __init__.py: write it first")
        target.parent.mkdir(parents=True, exist_ok=True)
        sh("git", "mv", str(source), str(target), cwd=repo)

    names = sorted(table, key=len, reverse=True)
    alternation = "|".join(re.escape(n) for n in names)
    dotted = re.compile(rf"(?<![\w.]){re.escape(root)}\.({alternation})(?!\w)")
    pathform = re.compile(rf"(?<![\w/]){re.escape(root_path)}/({alternation})\.py\b")

    def to_dotted(match: re.Match) -> str:
        return f"{root}.{table[match.group(1)]}"

    def to_path(match: re.Match) -> str:
        return f"{root_path}/{table[match.group(1)].replace('.', '/')}.py"

    changed = 0
    for path in tracked_text_files(repo):
        if not path.exists():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        rewritten = pathform.sub(to_path, dotted.sub(to_dotted, text))
        if rewritten != text:
            path.write_text(rewritten, encoding="utf-8")
            changed += 1
    print(f"rewrote {changed} files")

    problems: list[str] = []
    for path in tracked_text_files(repo) + [repo / root_path / (new.replace(".", "/") + ".py") for new in table.values()]:
        if not path.exists():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        if dotted.search(text) or pathform.search(text):
            problems.append(f"old name still cited in {path.relative_to(repo)}")
        if path.suffix == ".py":
            try:
                tree = ast.parse(text)
            except SyntaxError as exc:
                problems.append(f"{path.relative_to(repo)}: {exc}")
                continue
            for node in ast.walk(tree):
                if isinstance(node, ast.ImportFrom) and node.module == root and any(a.name in table for a in node.names):
                    problems.append(f"{path.relative_to(repo)}:{node.lineno}: imports a moved module through the package")
    for new in table.values():
        module = f"{root}.{new}"
        imported = subprocess.run([sys.executable, "-c", f"import {module}"], cwd=repo, capture_output=True, text=True)
        if imported.returncode:
            problems.append(f"{module} does not import: {imported.stderr.strip().splitlines()[-1] if imported.stderr else ''}")
    ruff = subprocess.run(["ruff", "check", "jazzx_sdk", "plato", "tests", "jazzx_plato_client"], cwd=repo, capture_output=True, text=True)
    if ruff.returncode:
        problems.append("ruff:\n" + ruff.stdout[-1500:])
    lint = subprocess.run(["lint-imports"], cwd=repo, capture_output=True, text=True)
    if lint.returncode:
        problems.append("lint-imports:\n" + lint.stdout[-1500:])
    if problems:
        sys.exit("VERIFY FAILED:\n" + "\n".join(problems))
    print(f"ok: {len(table)} modules moved, ruff clean, lint-imports 0 broken")


if __name__ == "__main__":
    main()
