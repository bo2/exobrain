#!/usr/bin/env python3
"""broken-links.py — the relative Markdown links in a checkout that name no file.

  scripts/broken-links.py <repo>

Prints "<file>:<line> -> <target>" for each inline link ([text](target) or
![alt](target)) in a tracked Markdown file whose target, resolved from the file's
directory (from the repository root for a target that starts with "/"), is neither a
tracked file nor a directory of tracked files. A file removed from the working tree
counts as gone before the removal is staged. Exits 0 either way; the caller counts
the lines. One process reads the whole tree, so a link broken by moving or deleting
its target is caught in files the change never touched.

Not read, because they cite what was or hold another system's text: workspaces/,
any _raw/ folder, tmp/, test fixtures (tests/ at any depth), TIMELINE.md, history
files, adopted-feed.md, and on the canonical seed its feed cards (history), its site
sources (whose links are site routes) and its instance templates (whose links resolve
in the instance they render). Not judged: a URL with a scheme, a bare #anchor, a
target in a fenced block or in a code span that holds the whole link, a target
into a directory git ignores (.claude/, .agents/, local/, mounts/, src/, tmp/ —
generated or per machine), and a target that is not shaped like a path (no "/" and
no file extension: a placeholder such as "url").
"""
import os
import re
import subprocess
import sys
import urllib.parse

LINK = re.compile(r'\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)')
SPAN = re.compile(r'(`+)(.+?)\1')
FENCE = re.compile(r'^\s*(```|~~~)')
SCHEME = re.compile(r'^[A-Za-z][A-Za-z0-9+.\-]*:')
PATHLIKE = re.compile(r'/|\.[A-Za-z0-9]{1,6}$')
SKIP_FILE = re.compile(r'(^|/)(workspaces|_raw|tmp|tests)/|(^|/)(TIMELINE\.md|history-[^/]*\.md)$|^adopted-feed\.md$'
                       r'|^seed/(feed|site)/|^seed/skills/create-instance/')
IGNORED = ('.claude', '.agents', 'local', 'mounts', 'src', '.src', 'tmp')


def tracked(repo):
    try:
        out = subprocess.run(['git', '-C', repo, '-c', 'core.quotePath=false', 'ls-files', '-z',
                              '--cached', '--others', '--exclude-standard'],
                             capture_output=True, check=True).stdout.decode('utf-8', 'replace')
    except (OSError, subprocess.CalledProcessError):
        return None
    try:
        gone = subprocess.run(['git', '-C', repo, '-c', 'core.quotePath=false', 'ls-files', '-z', '--deleted'],
                              capture_output=True, check=True).stdout.decode('utf-8', 'replace')
    except (OSError, subprocess.CalledProcessError):
        gone = ''
    deleted = set(gone.split('\0'))
    return [p for p in out.split('\0') if p and p not in deleted]


def main():
    repo = sys.argv[1] if len(sys.argv) > 1 else '.'
    files = tracked(repo)
    if files is None:
        return 0
    known = set()
    for p in files:
        known.add(p)
        d = os.path.dirname(p)
        while d and d not in known:
            known.add(d)
            d = os.path.dirname(d)
    for f in files:
        if not f.endswith('.md') or SKIP_FILE.search(f):
            continue
        try:
            with open(os.path.join(repo, f), encoding='utf-8', errors='replace') as fh:
                lines = fh.read().split('\n')
        except OSError:
            continue
        base = os.path.dirname(f)
        fence = None
        for n, line in enumerate(lines, 1):
            m = FENCE.match(line)
            if m:
                fence = None if fence == m.group(1) else (fence or m.group(1))
                continue
            if fence or '](' not in line:
                continue
            line = SPAN.sub(lambda s: '' if '](' in s.group(2) else s.group(0), line)
            for m in LINK.finditer(line):
                raw = m.group(1)
                if SCHEME.match(raw) or raw.startswith(('#', '~')):
                    continue
                target = urllib.parse.unquote(raw.split('#', 1)[0].split('?', 1)[0])
                if not target or not PATHLIKE.search(target):
                    continue
                if target.startswith('/'):
                    resolved = os.path.normpath(target.lstrip('/'))
                else:
                    resolved = os.path.normpath(os.path.join(base, target))
                if resolved == '.' or resolved.startswith('..'):
                    continue  # the repository root, or out of it: the escape check's
                if resolved.split('/', 1)[0] in IGNORED:
                    continue
                if resolved not in known:
                    print(f'{f}:{n} -> {raw}')
    return 0


if __name__ == '__main__':
    sys.exit(main())
