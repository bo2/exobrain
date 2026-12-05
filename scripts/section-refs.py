#!/usr/bin/env python3
"""section-refs.py — the § references in a file's lines that name no section of
the file they point into.

  <lines> | scripts/section-refs.py <repo> <file>

Reads "<line>:<text>" lines on stdin (validate-exobrain.sh's added_lines; `grep -n`
output works the same) and prints "<line>: § <ref> is not a section of <target>"
for each reference that resolves to a file but to none of its headings or bold
labels. <file> is the repo-relative path the lines come from.

Four forms are read, each with the § right after the file it points into:

  `path.md` § X     path.md § X     [text](path.md) § X     the `name` skill § X

(the last also as "the `name` SKILL.md § X").

A path resolves from <file>'s directory, then from the repo root, with its exact
spelling (a case-insensitive filesystem would otherwise find AGENTS.md where only
agents.md exists). A skill name resolves to its SKILL.md when exactly one tracked
skills/ directory holds it. A reference that resolves to no file is left unchecked,
as is a § that stands alone.

A reference names a heading, a **bold** label or an *italic* label when the two are
equal, or one begins with the other at a word boundary, case and surrounding
punctuation aside: "§ Collision avoidance" names "## Collision avoidance — parallel
work", "§ Isolation above" names "## Isolation". A heading's leading number is
optional ("§ Handover" names "### 7. Handover"), and "§ 4" names the heading
numbered 4. The reference ends at the first closing punctuation, dash, "and" or "or".
"""
import os
import re
import subprocess
import sys

FORM = re.compile(
    r'(?:`([^`\s]+\.md)`'                              # `path.md`
    r'|\]\(([^)\s#]+\.md)(?:#[^)]*)?\)'                # [text](path.md) or (path.md#anchor)
    r'|(?<![\w`/.(\[-])([A-Za-z0-9_][\w./-]*\.md)'     # path.md, bare
    r'|the `([A-Za-z0-9_.-]+)` (?:skill|SKILL\.md))'    # the `name` skill / SKILL.md
    r'\s*§\s*')
END = re.compile(r'[.,;:)|\]`"]|\s+[—–-]\s|\s+(?:and|or)\s+')
HEADING = re.compile(r'^#{1,6}\s+(.+?)\s*#*\s*$', re.M)
BOLD = re.compile(r'\*\*([^*\n]{3,80})\*\*')
ITALIC = re.compile(r'(?<!\*)\*([^*\n]{3,80})\*(?!\*)')
NUMBERED = re.compile(r'^\d+[a-z]?\s*[.):·—-]\s+')

_labels = {}


def norm(text):
    return re.sub(r'\s+', ' ', text).strip().strip('*_`').rstrip('.:').strip().lower()


def labels(path):
    """The normalized headings and bold/italic labels of a file, each also without
    a leading section number."""
    if path not in _labels:
        try:
            with open(path, encoding='utf-8', errors='replace') as fh:
                text = fh.read()
        except OSError:
            text = ''
        found = {norm(m.group(1)) for rx in (HEADING, BOLD, ITALIC) for m in rx.finditer(text)}
        found |= {NUMBERED.sub('', label) for label in found}
        _labels[path] = found - {''}
    return _labels[path]


def names(ref, label):
    if ref == label:
        return True
    head = ref.split(' ', 1)[0]
    if head.isdigit():
        return re.match(rf'{head}(\.|\s|$)', label) is not None
    short, long_ = sorted((ref, label), key=len)
    return len(short) >= 3 and long_.startswith(short) and not long_[len(short)].isalnum()


def exact_case(path):
    try:
        return os.path.basename(path) in os.listdir(os.path.dirname(path) or '.')
    except OSError:
        return False


def resolve(repo, src, path, skill):
    if skill:
        out = subprocess.run(
            ['git', '-C', repo, 'ls-files', '--', f'skills/{skill}/SKILL.md', f'*/skills/{skill}/SKILL.md'],
            capture_output=True, text=True).stdout.split()
        return os.path.join(repo, out[0]) if len(out) == 1 else None
    for base in (os.path.dirname(os.path.join(repo, src)), repo):
        cand = os.path.normpath(os.path.join(base, path))
        if os.path.isfile(cand) and exact_case(cand):
            return cand
    return None


def main():
    if len(sys.argv) != 3:
        sys.exit('usage: section-refs.py <repo> <file>   (lines as "<n>:<text>" on stdin)')
    repo, src = sys.argv[1], sys.argv[2]
    for line in sys.stdin:
        n, _, text = line.rstrip('\n').partition(':')
        for m in FORM.finditer(text):
            rest = text[m.end():]
            end = END.search(rest)
            shown = (rest[:end.start()] if end else rest).strip()
            ref = norm(shown)
            if len(ref) < 3 and not ref.isdigit():
                continue
            target = resolve(repo, src, m.group(1) or m.group(2) or m.group(3), m.group(4))
            if not target or any(names(ref, label) for label in labels(target)):
                continue
            print(f"{n}: § {shown} is not a section of {os.path.relpath(target, repo)}")


if __name__ == '__main__':
    main()
