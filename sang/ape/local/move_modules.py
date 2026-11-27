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
    parser.add_argument("--rewrite-only", action="store_true",
                        help="the modules are already moved: only rewrite the references that remain (prose, docstrings) and verify")
    args = parser.parse_args()
    repo, root = Path(args.repo).resolve(), args.root
    table: dict[str, str] = json.loads(Path(args.table).read_text())
    root_path = root.replace(".", "/")

    if sh("git", "status", "--porcelain", "--untracked-files=no", cwd=repo).strip():
        sys.exit("the tree has uncommitted changes; commit or reset first")

    if args.rewrite_only:
        clashes = sorted(old for old, new in table.items() if new == old or new.startswith(old + "."))
        if clashes:
            sys.exit(f"--rewrite-only would rewrite the new names of {clashes} (an old name is the package of its new one)")
    for old, new in ({} if args.rewrite_only else table).items():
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

    # The path without its leading package (``pack/lint_runs.py``), as a test that lists modules relative to the SDK root writes it.
    short_root = root_path.split("/", 1)[1] if "/" in root_path else root_path
    shortform = re.compile(rf"(?<![\w/.]){re.escape(short_root)}/({alternation})\.py\b")

    # A bare ``pack.old_name`` (no leading package) is REPORTED, never rewritten: it is as often an attribute of a Pack object in
    # code (``pack.document_registry``) as a stale module name in a docstring, so a person reads each hit. Only names with an
    # underscore, since a one-word old name (``pack.lint``) is also an attribute.
    tail = root.rsplit(".", 1)[-1]
    multiword = [n for n in names if "_" in n]
    bare = re.compile(rf"(?<![\w.]){re.escape(tail)}\.({'|'.join(re.escape(n) for n in multiword)})(?!\w)") if multiword else None

    def to_short(match: re.Match) -> str:
        return f"{short_root}/{table[match.group(1)].replace('.', '/')}.py"

    def to_dotted(match: re.Match) -> str:
        return f"{root}.{table[match.group(1)]}"

    def to_path(match: re.Match) -> str:
        return f"{root_path}/{table[match.group(1)].replace('.', '/')}.py"

    # ``from <root> import old [as alias]`` (one name, on its own line): the module is imported under its old name, so a
    # caller's ``old.attr`` keeps working.
    through_package = re.compile(rf"^([ \t]*)from {re.escape(root)} import ({alternation})(?: as (\w+))?[ \t]*$", re.MULTILINE)

    # The same with several names on one line (``from <root> import a, b``): the moved ones each get their own import.
    many = re.compile(rf"^([ \t]*)from {re.escape(root)} import ((?:\w+(?: as \w+)?)(?:, (?:\w+(?: as \w+)?))+)[ \t]*$", re.MULTILINE)

    def split_many(match: re.Match) -> str:
        indent, kept, lines = match.group(1), [], []
        for item in match.group(2).split(", "):
            base, _, alias = item.partition(" as ")
            if base in table:
                package, _, module = table[base].rpartition(".")
                label = alias or base
                lines.append(f"{indent}from {root}.{package} import {module if label == module else f'{module} as {label}'}")
            else:
                kept.append(item)
        if not lines:
            return match.group(0)
        if kept:
            lines.insert(0, f"{indent}from {root} import {', '.join(kept)}")
        return "\n".join(lines)

    def to_through_package(match: re.Match) -> str:
        package, _, module = table[match.group(2)].rpartition(".")
        alias = match.group(3) or match.group(2)
        name = module if alias == module else f"{module} as {alias}"
        return f"{match.group(1)}from {root}.{package} import {name}"

    changed = 0
    for path in tracked_text_files(repo):
        if not path.exists():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        rewritten = shortform.sub(to_short, pathform.sub(to_path, dotted.sub(to_dotted, text)))
        rewritten = through_package.sub(to_through_package, rewritten)
        rewritten = many.sub(split_many, rewritten)
        if rewritten != text:
            path.write_text(rewritten, encoding="utf-8")
            changed += 1
    print(f"rewrote {changed} files")

    new_alternation = "|".join(re.escape(n) for n in sorted(table.values(), key=len, reverse=True))
    new_names = re.compile(rf"{re.escape(root)}\.(?:{new_alternation})(?!\w)|{re.escape(root_path)}/(?:{new_alternation.replace(chr(92) + '.', '/')})\.py\b")
    packages = "|".join(re.escape(p) for p in sorted({n.rpartition(".")[0] for n in table.values() if "." in n}))
    package_import = re.compile(rf"{re.escape(root)}\.(?:{packages}) import ") if packages else None
    problems: list[str] = []
    for path in tracked_text_files(repo) + [repo / root_path / (new.replace(".", "/") + ".py") for new in table.values()]:
        if not path.exists():
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        # A new name can start with an old one (``pack.catalog`` is the package of ``pack.catalog.core``): drop the new names first.
        residue = new_names.sub("", text)
        if package_import is not None:
            residue = package_import.sub("", residue)
        if dotted.search(residue) or pathform.search(residue) or shortform.search(residue):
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
    if bare is not None:
        for path in tracked_text_files(repo):
            try:
                text = path.read_text(encoding="utf-8")
            except (UnicodeDecodeError, OSError):
                continue
            for number, line in enumerate(text.splitlines(), 1):
                if bare.search(line):
                    print(f"CHECK BY HAND (bare name, maybe an attribute): {path.relative_to(repo)}:{number}: {line.strip()[:110]}")
    if problems:
        sys.exit("VERIFY FAILED:\n" + "\n".join(problems))
    print(f"ok: {len(table)} modules moved, ruff clean, lint-imports 0 broken")


if __name__ == "__main__":
    main()
