#!/usr/bin/env python3
"""auto-close-workspaces.py — mark as auto-closed the workspaces still called active long after work on them stopped.

  skills/exobrain-audit/scripts/auto-close-workspaces.py [<repo>] [--days N] [--sweep N]
                                                         [--owner <id>] [--today YYYY-MM-DD] [--write]

Lists every workspace whose README.md frontmatter says `status: active` and whose last
work is N days old or older (default 90), oldest first, as "<date>  <owner>  <path>".
With --write it sets `status: auto-closed` in those READMEs and changes nothing else;
landing the edit is the caller's. --owner keeps the workspaces of one owner, so each
owner's can land as a change of its own.

The last work on a workspace is the author date of the newest commit that changed a
file in it, leaving out sweeps: a commit that changes --sweep workspaces or more
(default 5) is a cleanup across the tree, an audit's own included, and says nothing
about any one of them. A workspace only sweeps ever touched is dated by its oldest commit.

Left alone, and counted in the last line: a workspace with no README.md, with no
frontmatter, or with a status that is not `active`. `paused` is its owner's word that
the work is on hold, so it is never closed here.

<repo> defaults to the checkout this script sits in. Exit 0; 2 for a bad argument.
"""
import argparse
import collections
import datetime
import os
import re
import subprocess
import sys

WS = re.compile(r'(workspaces/\d{4}/\d{2}/[^/]+)/')
FRONT = re.compile(r'\A---\n(.*?)\n---\n', re.S)
STATUS = re.compile(r'^status:[ \t]*(\S+)[^\n]*$', re.M)
OWNER = re.compile(r'^owner:[ \t]*\[?["\']?([A-Za-z0-9_.-]+)', re.M)


def git(repo, *args):
    return subprocess.run(['git', '-C', repo, '-c', 'core.quotePath=false', *args],
                          capture_output=True, check=True).stdout.decode('utf-8', 'replace')


def last_work(repo, sweep):
    """workspace -> date of its newest commit that is no sweep, else of its oldest commit."""
    newest, oldest = {}, {}
    date, touched = None, set()

    def close():
        for w in touched:
            oldest[w] = date
            if len(touched) < sweep:
                newest.setdefault(w, date)

    for line in git(repo, 'log', '--format=%x01%ad', '--date=short', '--name-only', '--', 'workspaces').split('\n'):
        if line.startswith('\x01'):
            close()
            date, touched = line[1:], set()
        else:
            m = WS.match(line)
            if m:
                touched.add(m.group(1))
    close()
    return {w: newest.get(w, d) for w, d in oldest.items()}


def main():
    ap = argparse.ArgumentParser(add_help=False)
    ap.add_argument('repo', nargs='?')
    ap.add_argument('--days', type=int, default=90)
    ap.add_argument('--sweep', type=int, default=5)
    ap.add_argument('--owner')
    ap.add_argument('--today')
    ap.add_argument('--write', action='store_true')
    ap.add_argument('-h', '--help', action='store_true')
    try:
        a = ap.parse_args()
        today = datetime.date.fromisoformat(a.today) if a.today else datetime.date.today()
    except (SystemExit, ValueError):
        print(__doc__.strip().split('\n\n')[1], file=sys.stderr)
        return 2
    if a.help:
        print(__doc__.strip())
        return 0
    repo = a.repo or git(os.path.dirname(os.path.abspath(__file__)), 'rev-parse', '--show-toplevel').strip()
    tracked = {m.group(1) for f in git(repo, 'ls-files', 'workspaces').split('\n') for m in [WS.match(f)] if m}
    worked = last_work(repo, a.sweep)
    left = collections.Counter()
    due = []
    for w in sorted(tracked):
        readme = os.path.join(repo, w, 'README.md')
        if not os.path.isfile(readme):
            left['no README.md'] += 1
            continue
        text = open(readme, encoding='utf-8', errors='replace').read()
        front = FRONT.match(text)
        status = STATUS.search(front.group(1)) if front else None
        if not status:
            left['no status'] += 1
            continue
        if status.group(1) != 'active':
            left[status.group(1)] += 1
            continue
        owner = OWNER.search(front.group(1))
        owner = owner.group(1) if owner else '-'
        if a.owner and owner != a.owner:
            continue
        date = worked.get(w)
        if not date or (today - datetime.date.fromisoformat(date)).days < a.days:
            left['active, worked on since'] += 1
            continue
        due.append((date, owner, w, readme, text, front))
    for date, owner, w, readme, text, front in sorted(due):
        print(f'{date}  {owner}  {w}')
        if a.write:
            head = STATUS.sub('status: auto-closed', front.group(1), count=1)
            with open(readme, 'w', encoding='utf-8') as fh:
                fh.write('---\n' + head + '\n---\n' + text[front.end():])
    verb = 'set to auto-closed' if a.write else 'to close'
    rest = ', '.join(f'{n} {k}' for k, n in sorted(left.items())) or 'none'
    print(f'{len(due)} {verb}: active with no work for {a.days} days · left alone: {rest}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
