#!/usr/bin/env python3
"""dangling-names.py — what the tree still calls by name after a branch deletes or renames it.

  scripts/dangling-names.py <repo> <base>

Reads the paths the branch's commits delete or rename against <base> (`git diff
<base>...HEAD`), and prints "<file>:<line> -> <name>" for each line of a tracked text
file that still names one of them. Exits 0 either way; the caller counts the lines.
A link to a deleted file is scripts/broken-links.py's to report; this reads the
mentions a link check cannot see: a path or a name in prose, in backticks, in a
registry, a script or a comment.

A deleted path is looked for under these names:
  - its own repository path;
  - the path of each directory the branch empties (no tracked file is left under it);
  - a skill's name, in backticks, when the branch removes that skill's SKILL.md;
  - its file name, in backticks, when it has an extension and no tracked file shares
    the name (so `README.md` and `SKILL.md` are never looked for).
A renamed path is looked for under its old names; the new path is not a mention of it.

Not read, because they cite what was or hold another system's text: workspaces/, any
_raw/ folder, tmp/, TIMELINE.md, history files, adopted-feed.md and the canonical
seed's feed cards; nor files git ignores. Tests are read: a fixture that names a real
path goes stale with it. A path deleted under workspaces/, _raw/ or tmp/ is looked for
by its repository path only. Not judged: a line that says the thing
is gone (deleted, removed, retired, dissolved, renamed, replaced, superseded, formerly,
no longer, moved to), which is how a page records a removal on purpose.
"""
import os
import re
import subprocess
import sys

SKIP_FILE = re.compile(r'(^|/)(workspaces|_raw|tmp)/|(^|/)(TIMELINE\.md|history-[^/]*\.md)$|^adopted-feed\.md$|^seed/feed/')
PAST = re.compile(r'(^|/)(workspaces|_raw|tmp)/')
GONE = re.compile(r'\b(deleted|removed|retired|dissolved|renamed|replaced|superseded|formerly|no longer|moved to)\b', re.I)
TEXT_EXT = ('.md', '.json', '.sh', '.py', '.toml', '.yml', '.yaml', '.txt', '.tsv', '.sql', '.mjs', '.js', '.ts', '.example')


def git(repo, *args):
    return subprocess.run(['git', '-C', repo, '-c', 'core.quotePath=false', *args],
                          capture_output=True, check=True).stdout.decode('utf-8', 'replace')


def main():
    if len(sys.argv) < 3:
        return 0
    repo, base = sys.argv[1], sys.argv[2]
    try:
        raw = git(repo, 'diff', '--name-status', '-z', '-M', '--diff-filter=DR', f'{base}...HEAD').split('\0')
        tracked = [p for p in git(repo, 'ls-files', '-z').split('\0') if p]
    except (OSError, subprocess.CalledProcessError):
        return 0
    gone, i = [], 0
    while i < len(raw) and raw[i]:
        status = raw[i]
        if status.startswith('R'):
            gone.append(raw[i + 1]); i += 3
        else:
            gone.append(raw[i + 1]); i += 2
    if not gone:
        return 0
    live = set(tracked)
    gone = [p for p in gone if p not in live]
    dirs_live = set()
    for p in tracked:
        d = os.path.dirname(p)
        while d and d not in dirs_live:
            dirs_live.add(d); d = os.path.dirname(d)
    names = {}
    for p in tracked:
        names.setdefault(os.path.basename(p), 0)
        names[os.path.basename(p)] += 1
    needles = {}   # needle text -> (kind, how it reads in the report)
    for p in gone:
        needles.setdefault(p, p)
        if PAST.search(p):
            continue
        d = os.path.dirname(p)
        while d and d not in dirs_live:
            needles.setdefault(d + '/', d + '/')
            needles.setdefault('`' + d + '`', d)
            d = os.path.dirname(d)
        base_name = os.path.basename(p)
        if base_name == 'SKILL.md':
            skill = os.path.basename(os.path.dirname(p))
            if skill:
                needles.setdefault('`' + skill + '`', skill)
        elif '.' in base_name.strip('.') and names.get(base_name, 0) == 0 and len(base_name) > 4:
            needles.setdefault('`' + base_name + '`', base_name)
    if not needles:
        return 0
    # One pass per file: a cheap regex over the whole text first.
    probe = re.compile('|'.join(re.escape(n) for n in sorted(needles, key=len, reverse=True)))
    for f in tracked:
        if SKIP_FILE.search(f) or not f.endswith(TEXT_EXT):
            continue
        try:
            with open(os.path.join(repo, f), encoding='utf-8', errors='replace') as fh:
                text = fh.read()
        except OSError:
            continue
        if not probe.search(text):
            continue
        for n, line in enumerate(text.split('\n'), 1):
            if GONE.search(line):
                continue
            seen = set()
            for m in probe.finditer(line):
                label = needles[m.group(0)]
                # a longer live path that merely starts with the needle is not a mention
                end = m.end()
                if not m.group(0).startswith('`') and not m.group(0).endswith('/') and re.match(r'[A-Za-z0-9_\-]|[./][A-Za-z0-9_]', line[end:end + 2]):
                    continue
                if label not in seen:
                    seen.add(label)
                    print(f'{f}:{n} -> {label}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
