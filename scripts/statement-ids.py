#!/usr/bin/env python3
"""statement-ids.py — the statement IDs of the domain pages: one statement to an ID, and no pointer to none.

  scripts/statement-ids.py check [<repo>]     what breaks the two rules, a line each
  scripts/statement-ids.py refs <id> [<repo>] the statement that carries the ID and every line that points to it
  scripts/statement-ids.py new [<repo>]       an ID that no page uses, in its backticks

A statement ID is `#` and five characters, the first a letter, from an alphabet with no
i, l, o, 0 or 1, written in backticks: `#k3f9q` (knowledge/exobrain/authoring.md § Statement IDs).
The backticks are part of the form: an ID without them is not read.

  - A statement carries its ID in a round bracket of its line: (`#k3f9q`), alone or after the
    bracket's other entries.
  - A pointer names the ID after `see`, in a bracket: (see `#k3f9q`). Every ID that follows a
    `see` in its bracket points, and so does an ID outside any bracket.

`check` prints "<file>:<line>: <what is wrong>" for an ID that two lines carry, and for a pointer to
an ID that no line carries, and exits 0 either way; the caller counts the lines. One process reads
every domain, so a pointer broken by removing its statement is caught in a page the change never
touched. `refs` is for whoever changes or removes a statement that carries an ID: it exits 1 when
no line carries the ID.

Read: the Markdown under knowledge/. Not read, because they quote what a page no longer says or
hold another system's text: any _raw/ or _cache/ folder, a domain's _meta/settled.md, TIMELINE.md,
and fenced blocks. `#k3f9q` itself is the example the docs use and is never judged.
"""
import random
import re
import sys
from pathlib import Path

ALPHABET = "abcdefghjkmnpqrstuvwxyz23456789"
LETTERS = "abcdefghjkmnpqrstuvwxyz"
EXAMPLE = "#k3f9q"
ID = re.compile(r"`(#[%s][%s]{4})`" % (LETTERS, ALPHABET))
BRACKET = re.compile(r"\(([^()]*)\)")
FENCE = re.compile(r"^\s*(```|~~~)")
SKIP_DIRS = {"_raw", "_cache"}


def pages(repo):
    """The Markdown files of the domains that are read, sorted."""
    root = Path(repo) / "knowledge"
    for p in sorted(root.rglob("*.md")):
        rel = p.relative_to(repo)
        if SKIP_DIRS & set(rel.parts) or p.name == "TIMELINE.md" or rel.parts[-2:] == ("_meta", "settled.md"):
            continue
        yield p, str(rel)


def read(repo):
    """(carried, pointed): {id: [(file, line number, line)]} for the lines that carry an ID and those that point to one."""
    carried, pointed = {}, {}
    for p, rel in pages(repo):
        fenced = False
        try:
            lines = p.read_text(errors="replace").splitlines()
        except OSError:
            continue
        for n, line in enumerate(lines, 1):
            if FENCE.match(line):
                fenced = not fenced
                continue
            if fenced or "`#" not in line:
                continue
            inside = set()
            for b in BRACKET.finditer(line):
                for m in ID.finditer(b.group(1)):
                    inside.add(b.start(1) + m.start())
                    before = b.group(1)[:m.start()]
                    points = re.search(r"\bsee\b", before, re.I) is not None
                    (pointed if points else carried).setdefault(m.group(1), []).append((rel, n, line.strip()))
            for m in ID.finditer(line):
                if m.start() not in inside:
                    pointed.setdefault(m.group(1), []).append((rel, n, line.strip()))
    for d in (carried, pointed):
        d.pop(EXAMPLE, None)
    return carried, pointed


def check(repo):
    carried, pointed = read(repo)
    out = []
    for i, places in sorted(carried.items()):
        if len(places) > 1:
            first = f"{places[0][0]}:{places[0][1]}"
            for rel, n, _ in places[1:]:
                out.append(f"{rel}:{n}: `{i}` is carried by two statements (also {first}) — give one of them a new ID from `scripts/statement-ids.py new`")
    for i, places in sorted(pointed.items()):
        if i not in carried:
            for rel, n, _ in places:
                out.append(f"{rel}:{n}: points to `{i}`, which no statement carries — point to the statement that now says it, or drop the pointer")
    return out


def main(argv):
    if not argv or argv[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0 if argv else 2
    cmd, rest = argv[0], argv[1:]
    here = Path(__file__).resolve().parent.parent
    if cmd == "check":
        for line in check(rest[0] if rest else here):
            print(line)
        return 0
    if cmd == "new":
        carried, pointed = read(rest[0] if rest else here)
        used = set(carried) | set(pointed) | {EXAMPLE}
        while True:
            i = "#" + random.choice(LETTERS) + "".join(random.choice(ALPHABET) for _ in range(4))
            if i not in used:
                print(f"`{i}`")
                return 0
    if cmd == "refs" and rest:
        i = rest[0].strip("`")
        i = i if i.startswith("#") else "#" + i
        carried, pointed = read(rest[1] if len(rest) > 1 else here)
        for rel, n, line in carried.get(i, []):
            print(f"carried by {rel}:{n}: {line}")
        for rel, n, line in pointed.get(i, []):
            print(f"pointed to from {rel}:{n}: {line}")
        if i not in carried:
            print(f"statement-ids: no statement carries `{i}`", file=sys.stderr)
            return 1
        return 0
    print("statement-ids: usage: statement-ids.py check [<repo>] | refs <id> [<repo>] | new [<repo>]", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
