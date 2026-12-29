#!/usr/bin/env python3
"""domain-conflicts.py — the intake gate of the knowledge domains: a change to a domain's pages lands
only when what it adds does not leave the pages saying a thing two ways.

    domain-conflicts.py <base> [--root <checkout>] [--settled "<id>[,<id>…]: <reason>"]…
                        [--budget <dollars>] [--minutes <n>]

It reads the lines the branch adds or changes on the pages under knowledge/ (HEAD against its merge
base with <base>) with the change read of scripts/knowledge-reads.py: one call per changed page,
which searches every domain for what else the pages say about the same things, then one call per flag
that reads around it. Which pages are read and which are never read (a `_raw/` capture, a `TIMELINE.md`,
a generated page) are that script's header. Whatever the read says needs a person — a line elsewhere the
change contradicts or makes stale, two added lines that disagree, a changed line that goes against a rule
the pages hold — is a conflict here, and it blocks.

A conflict is settled in the pages, not here, by the agent whose change it is (knowledge/exobrain/authoring.md
§ Gaps and conflicts), and recorded in the domain's `_meta/settled.md`; the read runs again on the next land.
Each conflict is printed as the question the read worded, with its answers and what each changes.

--settled is the author's word that a finding is no conflict (a reading error, a past value kept as
history): the ids it names are dropped, and whoever calls this script records the reason where the
change is read. An id is the read's own, made from the lines a finding flags, so a later read of changed
pages can give the same finding another id: the lines of each settled finding are kept beside the reads
(settled.json), and a finding that flags only lines of one the author still names is dropped with it.

A read is kept beside the change it judged, under tmp/domain-conflicts/ of the checkout read, keyed by
the knowledge folder's tree at the merge base and at HEAD, so a second run on unchanged pages calls no
model, and neither does one after the base moved without touching the folder. A read that lost a call or stopped at its budget or clock is not kept.

What the read is not shown to catch (knowledge/harness-engineering/claim-checking.md): a clash that only
several statements give together, and what a source left out of the pages says. Passing means no
conflict was found, not that none exists.

Environment: EXOBRAIN_CONFLICTS_BUDGET (dollars a read may spend, default 20) and
EXOBRAIN_CONFLICTS_MINUTES (its wall clock, default 30), which the flags override.
KNOWLEDGE_READS_CLAUDE_BIN names the agent CLI, as for the reads.

Exit: 0 no conflict, or nothing to read (no page of a domain changed) · 1 conflicts, printed · 2 usage ·
3 the read did not answer in full (a lost call, a stop at the budget or the clock) · 4 it could not start
(no base, no scripts/knowledge-reads.py) · 5 this machine has no agent CLI the read can call, so nothing
was read. The first line of output says which.
"""
import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
ID = set("0123456789abcdef")


def git(root, *args):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True)


def say(first, *rest):
    print(f"domain-conflicts: {first}")
    for line in rest:
        print(line)


FOLDER = "knowledge"              # the knowledge folder, one sub-folder per domain


def folder_of(root):
    """The knowledge folder's name, or None when HEAD has none."""
    if git(root, "rev-parse", "--verify", "--quiet", f"HEAD:{FOLDER}").returncode == 0:
        return FOLDER
    return None


def settled_ids(values):
    """{id: reason} from the --settled values; exits 2 on one that names no id or no reason."""
    out = {}
    for v in values:
        ids, sep, reason = v.partition(":")
        ids = [i.strip() for i in ids.split(",") if i.strip()]
        if not sep or not reason.strip() or not ids or any(len(i) != 16 or set(i) - ID for i in ids):
            print(f'domain-conflicts: --settled takes "<id>[,<id>…]: <reason>", each id the 16 hex characters '
                  f"a conflict is printed with, not: {v[:80]}", file=sys.stderr)
            sys.exit(2)
        for i in ids:
            out[i] = reason.strip()
    return out


def lines_of(item):
    """The lines an item flags: a question's `lines`, a fix's wrong lines and the lines that settle it."""
    if item.get("type") == "fix":
        c = item.get("change") or {}
        return list(c.get("wrong") or []) + list(c.get("settled_by") or [])
    return list(item.get("lines") or [])


def groups_of(items):
    """Items that flag a line in common are one conflict: [[item, …], …], in the items' order."""
    parent = list(range(len(items)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    seen = {}
    for n, item in enumerate(items):
        for key in item.get("keys") or []:
            if key in seen:
                parent[find(n)] = find(seen[key])
            else:
                seen[key] = n
    out = {}
    for n, item in enumerate(items):
        out.setdefault(find(n), []).append(item)
    return sorted(out.values(), key=lambda g: items.index(g[0]))


def printed(groups):
    rows = []
    for n, group in enumerate(groups, 1):
        first = group[0]
        ids = ",".join(i["id"] for i in group)
        rows.append(f"\n{n}. [{ids}] {first.get('domain') or ''}".rstrip())
        rows.append(f"   {first.get('question', '').strip()}")
        for a in first.get("answers") or []:
            rows.append(f"     - {a.get('label', '').strip()}: {a.get('change', '').strip()}")
        shown = set()
        for item in group:
            for loc in lines_of(item):
                at = (loc.get("file"), loc.get("line"))
                if at in shown:
                    continue
                shown.add(at)
                text = " ".join(str(loc.get("text") or "").split())
                rows.append(f"   {loc.get('file')}:{loc.get('line')}  {text[:220]}{'…' if len(text) > 220 else ''}")
        for item in group[1:]:
            rows.append(f"   also asked as [{item['id']}]: {item.get('question', '').strip()[:300]}")
    return rows


def number(name, default):
    raw = os.environ.get(name, "")
    try:
        return float(raw) if raw else default
    except ValueError:
        sys.exit(f"domain-conflicts: {name} takes a number, not {raw[:40]}")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0], formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("base", help="the ref the change is measured against")
    ap.add_argument("--root", default=".", help="the checkout holding the change; default the current directory")
    ap.add_argument("--settled", action="append", default=[], metavar='"<id>[,<id>…]: <reason>"')
    ap.add_argument("--budget", type=float)
    ap.add_argument("--minutes", type=float)
    a = ap.parse_args()
    budget = a.budget if a.budget is not None else number("EXOBRAIN_CONFLICTS_BUDGET", 20.0)
    minutes = a.minutes if a.minutes is not None else number("EXOBRAIN_CONFLICTS_MINUTES", 30.0)
    waived = settled_ids(a.settled)

    top = git(a.root, "rev-parse", "--show-toplevel")
    if top.returncode != 0:
        say(f"could not start: {a.root} is no git checkout")
        return 4
    root = Path(top.stdout.strip())
    mb = git(root, "merge-base", a.base, "HEAD")
    if mb.returncode != 0 or not mb.stdout.strip():
        say(f"could not start: no merge base of {a.base} and HEAD")
        return 4
    mb = mb.stdout.strip()
    folder = folder_of(root)
    if folder is None:
        say("nothing to read: this checkout holds no knowledge folder")
        return 0
    # -z: git quotes a name outside ASCII in its line form, and the quoted form ends in no ".md".
    changed = git(root, "diff", "--name-only", "-z", "--diff-filter=AMR", f"{mb}..HEAD", "--", f"{folder}/")
    if changed.returncode != 0:
        say(f"could not start: the pages changed since {mb[:9]} could not be listed")
        return 4
    pages = [p for p in changed.stdout.split("\0") if p.endswith(".md")]
    if not pages:
        say(f"nothing to read: the change adds or changes no page under {folder}/")
        return 0
    reads = next((p for p in (root / "scripts" / "knowledge-reads.py", HERE / "knowledge-reads.py") if p.is_file()), None)
    if reads is None:
        say("could not start: no scripts/knowledge-reads.py to read with")
        return 4
    cli = os.environ.get("KNOWLEDGE_READS_CLAUDE_BIN") or "claude"
    if shutil.which(cli) is None:
        say(f"nothing was read: this machine has no `{cli}`, the agent CLI the read calls")
        return 5

    tree = git(root, "rev-parse", f"HEAD:{folder}").stdout.strip()
    # The read sees the folder at the merge base and at HEAD, and nothing else: a base
    # that moved without touching the folder keeps the read.
    base_tree = git(root, "rev-parse", "--verify", "--quiet", f"{mb}:{folder}").stdout.strip() or mb
    key = hashlib.sha256(f"{base_tree} {tree}".encode()).hexdigest()[:16]
    out = root / "tmp" / "domain-conflicts" / key
    outbox, record = out / "outbox.json", out / "run.json"
    kept = None
    if outbox.is_file() and record.is_file():
        try:
            kept = (json.loads(outbox.read_text()), json.loads(record.read_text()))
        except ValueError:
            kept = None
    if kept is None:
        shutil.rmtree(out, ignore_errors=True)
        out.parent.mkdir(parents=True, exist_ok=True)
        domains = [d.split("/", 1)[1] for d in git(root, "ls-tree", "-d", "--name-only", "HEAD", f"{folder}/").stdout.split()]
        cmd = [sys.executable, str(reads), "run", "--root", str(root), "--since", mb, "--kinds", "change",
               "--domains", ",".join(domains), "--no-pace", "--budget", str(budget), "--minutes", str(minutes),
               "--out", str(out)]
        skip = None
        if waived:
            skip = out.parent / f"{key}.skip"
            skip.write_text("".join(f"{i}\n" for i in sorted(waived)))
            cmd += ["--skip-ids", str(skip)]
        r = subprocess.run(cmd, capture_output=True, text=True)
        if skip is not None:
            skip.unlink(missing_ok=True)
        try:
            kept = (json.loads(outbox.read_text()), json.loads(record.read_text()))
        except (OSError, ValueError):
            say("the read did not answer: scripts/knowledge-reads.py left no outbox",
                *(r.stderr.strip().splitlines()[-5:] or r.stdout.strip().splitlines()[-5:]))
            shutil.rmtree(out, ignore_errors=True)
            return 3
    box, run = kept
    # The lines of each finding settled by word, kept across reads: a later read may give it another id.
    memo_path, memo = out.parent / "settled.json", {}
    try:
        memo = {k: set(v) for k, v in json.loads(memo_path.read_text()).items() if k in waived}
    except (OSError, ValueError, AttributeError, TypeError):
        memo = {}
    for i in box.get("items") or []:
        if i.get("id") in waived and i.get("keys"):
            memo[i["id"]] = memo.get(i["id"], set()) | set(i["keys"])
    if memo:
        memo_path.write_text(json.dumps({k: sorted(v) for k, v in sorted(memo.items())}, indent=1) + "\n")
    same = lambda i: bool(i.get("keys")) and any(set(i["keys"]) <= lines for lines in memo.values())
    items = [i for i in box.get("items") or [] if i.get("id") not in waived and not same(i)]
    dropped = len(box.get("items") or []) - len(items) + int((run.get("counts") or {}).get("skipped_ids") or 0)
    whole = not run.get("stopped") and not run.get("lost") and not run.get("undecided")
    cost = f"{run.get('calls', 0)} calls, ${float(run.get('dollars') or 0):.2f}"
    where = f"{out.relative_to(root)}/items.md"

    if items:
        groups = groups_of(items)
        say(f"{len(groups)} conflict{'s' if len(groups) != 1 else ''} between what this change adds and what the pages "
            f"say ({len(pages)} pages read, {cost}{f', {dropped} settled by the author' if dropped else ''})",
            *printed(groups), "",
            "Settle each yourself, in the pages, without parking a question: look for the evidence before anything "
            "else, in each domain's sources.md first, and before asking anyone; else keep what is in effect, "
            "as a standing rule is against a new line that breaks it; else put the options to the person in the "
            "session, and with nobody there take the disputed statement off every page (knowledge/exobrain/authoring.md "
            "§ Gaps and conflicts). Record each in the _meta/settled.md of the domain that lost a statement, and name "
            "them in your reply. The read runs again on the next land.",
            'A finding that is no conflict (a reading error, a past value kept as history, two options under a heading "Under consideration") is dropped with --settled "<id>[,<id>…]: <reason>"; from the land, '
            '--conflict-settled "<id>[,<id>…]: <reason>", and the reason lands in the PR body.',
            f"The read in full, with each call's reasons: {where}")
        if not whole:
            print("The read also did not answer in full (a lost call, or a stop at its budget or clock): more may be found.")
            shutil.rmtree(out, ignore_errors=True)
        return 1
    if not whole:
        why = f"it stopped at the {run['stopped']}" if run.get("stopped") else "a call was lost"
        say(f"the read did not answer in full: {why} ({len(pages)} pages, {cost}) — run it again; "
            f"EXOBRAIN_CONFLICTS_BUDGET (now {budget:g}) and EXOBRAIN_CONFLICTS_MINUTES (now {minutes:g}) set its limits")
        shutil.rmtree(out, ignore_errors=True)
        return 3
    if not run.get("calls"):
        say("nothing to read: no line changed on a page the read takes")
        return 0
    say(f"no conflict found: {len(pages)} pages read against every domain ({cost}"
        f"{f', {dropped} findings settled by the author' if dropped else ''})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
