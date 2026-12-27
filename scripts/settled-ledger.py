#!/usr/bin/env python3
"""settled-ledger.py — what the domains' settled ledgers hold that their curator has not marked as read.

    settled-ledger.py [--curator <name>] [--domain <name>] [--all] [--root <checkout>]

Reads every `knowledge/<name>/_meta/settled.md` (knowledge/exobrain/authoring.md § The settled ledger) and
prints, per domain, the entries without the curator's `Verified: <curator>, <date>.` mark, each in full.
The curator is the `curator:` of the domain's README.md. A mark that names anyone else does not count,
and the entry is printed with who made it. A list item that does not open with `**<date>, <title>.**`
is printed as unreadable, so that nothing in a ledger goes unlisted.

--curator keeps the domains of one curator, --domain one domain, --all prints verified entries too.
It changes no file: the curator's own session adds the mark.

Exit: 0 listed (also when nothing is left to verify) · 2 usage, or a domain that does not exist.
"""
import argparse
import re
import sys
from pathlib import Path

ENTRY = re.compile(r"^- \*\*(\d{4}-\d{2}-\d{2}), (.+?)\.?\*\*\s*(.*)$", re.S)
BY = re.compile(r"\bBy: ([A-Za-z0-9_-]+)")
VERIFIED = re.compile(r"\bVerified: ([A-Za-z0-9_-]+), (\d{4}-\d{2}-\d{2})")


def curator_of(domain):
    """The `curator:` of the domain's README frontmatter, or None."""
    try:
        lines = (domain / "README.md").read_text().splitlines()
    except OSError:
        return None
    if not lines or lines[0].strip() != "---":
        return None
    for line in lines[1:]:
        if line.strip() == "---":
            break
        m = re.match(r"curator:\s*(\S+)", line)
        if m:
            return m.group(1).strip("\"'")
    return None


def entries_of(path):
    """The ledger's list items, each as one string: a `- ` line with the indented lines under it."""
    items, cur, fenced = [], None, False
    for line in path.read_text().splitlines():
        if line.lstrip().startswith("```"):
            fenced = not fenced
            continue
        if fenced:
            continue
        if line.startswith("- "):
            cur = [line]
            items.append(cur)
        elif cur is not None and line.startswith((" ", "\t")) and line.strip():
            cur.append(line.strip())
        else:
            cur = None
    return [" ".join(i) for i in items]


def read(entry, curator):
    """{date, title, by, state, text}; state is verified | open | other:<name> | unreadable."""
    m = ENTRY.match(entry)
    if not m:
        return {"date": "", "title": "", "by": "", "state": "unreadable", "text": entry[2:].strip()}
    by = BY.search(m.group(3))
    marks = VERIFIED.findall(m.group(3))
    state = "open"
    if any(name == curator for name, _ in marks):
        state = "verified"
    elif marks:
        state = "other:" + marks[-1][0]
    return {"date": m.group(1), "title": m.group(2), "by": by.group(1) if by else "",
            "state": state, "text": m.group(3).strip()}


def main():
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument("--curator")
    ap.add_argument("--domain")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--root", default=str(Path(__file__).resolve().parent.parent))
    ap.add_argument("-h", "--help", action="store_true")
    try:
        a = ap.parse_args()
    except SystemExit:
        return 2
    if a.help:
        print(__doc__.strip())
        return 0
    domains = Path(a.root) / "knowledge"
    if a.domain and not (domains / a.domain).is_dir():
        print(f"settled-ledger: no domain named {a.domain}", file=sys.stderr)
        return 2

    left = with_left = total = 0
    for ledger in sorted(domains.glob("*/_meta/settled.md")):
        domain = ledger.parent.parent
        if a.domain and domain.name != a.domain:
            continue
        curator = curator_of(domain)
        if a.curator and curator != a.curator:
            continue
        found = [read(e, curator) for e in entries_of(ledger)]
        waiting = [e for e in found if e["state"] != "verified"]
        total += len(found)
        left += len(waiting)
        shown = found if a.all else waiting
        if not shown:
            continue
        with_left += bool(waiting)
        print(f"{domain.name} (curator: {curator or 'none named'}): {len(waiting)} of {len(found)} not verified")
        for e in shown:
            if e["state"] == "unreadable":
                print(f"  unreadable entry: {e['text']}")
                continue
            note = {"verified": " Verified.", "open": ""}.get(
                e["state"], f" Marked by {e['state'][6:]}, who is not the curator.")
            print(f"  {e['date']}, {e['title']}.{note}")
            print(f"    {e['text']}")
        print()
    print(f"settled-ledger: {left} of {total} entries not verified"
          + (f", in {with_left} domain{'s' if with_left != 1 else ''}" if left else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
