#!/usr/bin/env python3
"""code-refs.py — code the knowledge pages name that no local clone tracks any more.

  scripts/code-refs.py [--domain <name>] [--json] [<repo-root>]

An on-demand report, never a gate: it exits 0 and the reader judges. Domain pages cite
code as a backticked path (`api/src/jobs/registry.ts`), or a symbol in a path
("`SYMBOL` in `path/to/file.ext` of `Org/repo`", "`Class::method()` in `path`"); when
the code is renamed or removed the page keeps pointing at nothing.

Read: tracked Markdown under knowledge/ (one domain with --domain), and per clone one
`git ls-files` plus the text of a file only to look for a cited symbol. Clones are the
real repositories (a .git directory) in <repo-root>/src/, or, in a linked worktree with
none, in the main checkout's; a directory with `--` in its name or a .git file is a
worktree and is ignored. A clone can be old: every miss lists the
clones it looked in with each one's last commit date.

Cited as code: a backticked token with a "/" and a code or config extension (ts tsx js
jsx mjs cjs php py go rb sh yaml yml json prisma sql scss css toml) or ending in
Makefile / Dockerfile, once a trailing "()", ":<line>" or "#L<n>" is dropped.
Not read: _raw/, TIMELINE.md, history*.md, timeline.md, _meta/sources.md, sources.json,
knowledge/exobrain/ and knowledge/harness-engineering/ (their paths are this repo's
own), and any fenced block. Not judged: a token that is a URL, absolute, "~" or
"."-relative, holds < > * { } $ … or a space, starts at a host name (a dot in its first
segment) or a generated directory (logs dist build vendor …), starts at a directory of
this repo (knowledge workspaces people groups teams hosts .claude .agents local mounts;
scripts skills tools tests only when no clone tracks the path, since other repos have
those directories too), a "(Source: PR
org/repo#123)" citation (no backticked path), and any line that says the code is gone
on purpose (removed, deleted, renamed, retired, formerly, no longer, previously, used
to, replaced, deprecated, legacy, old, dropped).

Which repository: an Org/repo or a repo's name (any clone, any repo a sources.json lists)
in the same sentence, or as the path's first segment (that prefix is dropped), or
the repo whose declared sources.json paths the path sits under (its github source, the
knowledge skill's update.md § `sources.json` schema); else the domain's repos from it;
else every clone. A path is FOUND when any clone tracks a file equal to it or ending in
"/" + it, so a hint never turns a sound path into a miss. A path found nowhere is
"missing"; but when the sentence names a repo with no clone here it is "not checked:
no clone", and a miss the domain's sources.json could place in a clone-less repo says so. The symbol, for the regular form only, must occur
in the found file's text, as a whole identifier (the method after "::"); else "symbol
not in file".
"""
import json
import os
import re
import subprocess
import sys

EXTS = ('ts', 'tsx', 'js', 'jsx', 'mjs', 'cjs', 'php', 'py', 'go', 'rb', 'sh', 'yaml',
        'yml', 'json', 'prisma', 'sql', 'scss', 'css', 'toml')
SPAN = re.compile(r'(`+)(.+?)\1')
FENCE = re.compile(r'^\s*(```|~~~)')
OWN_DIRS = {'knowledge', 'workspaces', 'people', 'groups', 'teams', 'hosts', '.claude', '.agents',
            'local', 'mounts', 'tmp'}
SHARED_DIRS = {'scripts', 'skills', 'tools', 'tests'}  # this repo's, but other repos have them too
SKIP_PAGE = re.compile(r'(^|/)(_raw)/|(^|/)(TIMELINE\.md|timeline\.md|history[^/]*\.md)$|'
                       r'(^|/)_meta/sources\.md$|^knowledge/(exobrain|harness-engineering)/')
BAD_CHARS = re.compile(r'[<>*{}$…\s|\\;,"\'()\[\]]')
GONE = re.compile(r'\b(removed|deleted|renamed|retired|formerly|no longer|previously|used to|'
                  r'replaced|deprecated|legacy|old|dropped)\b', re.I)
SYMBOL_FORM = re.compile(r'`([^`\s]+)`\s+in\s+`([^`\s]+)`')
SENTENCE_END = re.compile(r'(?<=[.;!?])\s+|\s+[—–]\s+')
GENERATED = {'logs', 'log', 'dist', 'build', 'node_modules', 'vendor', 'coverage', 'output', 'out'}
IDENT = re.compile(r'^[A-Za-z_$][\w$]*$')


def git(args, cwd):
    try:
        return subprocess.run(['git', '-C', cwd, '-c', 'core.quotePath=false'] + args,
                              capture_output=True, check=True).stdout.decode('utf-8', 'replace')
    except (OSError, subprocess.CalledProcessError):
        return None


def find_clones(root):
    dirs = [os.path.join(root, 'src')]
    found = {}

    def scan(dirs):
        for d in dirs:
            if not os.path.isdir(d):
                continue
            for name in sorted(os.listdir(d)):
                p = os.path.realpath(os.path.join(d, name))
                if '--' in name or not os.path.isdir(os.path.join(p, '.git')):
                    continue
                found.setdefault(name, p)

    scan(dirs)
    if not found:  # a linked worktree keeps its clones in the main checkout
        common = git(['rev-parse', '--git-common-dir'], root)
        if common:
            main = os.path.dirname(os.path.realpath(os.path.join(root, common.strip())))
            scan([os.path.join(main, 'src')])
    clones = {}
    for name, path in found.items():
        out = git(['ls-files'], path)
        if out is None:
            continue
        date = (git(['log', '-1', '--format=%cs'], path) or '').strip() or 'unknown'
        clones[name] = {'path': path, 'files': set(out.split('\n')) - {''}, 'date': date,
                        'ends': None}
    return clones


def build_index(clone):
    """basename -> files, for the suffix match."""
    idx = {}
    for f in clone['files']:
        idx.setdefault(os.path.basename(f), []).append(f)
    clone['ends'] = idx


def lookup(clone, path):
    if clone['ends'] is None:
        build_index(clone)
    if path in clone['files']:
        return [path]
    return [f for f in clone['ends'].get(os.path.basename(path), []) if f.endswith('/' + path)]


def clean_token(tok):
    tok = tok.strip()
    tok = re.sub(r'#L?\d+(-L?\d+)?$', '', tok)
    tok = re.sub(r':\d+(-\d+)?$', '', tok)
    tok = re.sub(r'\(\)$', '', tok)
    return tok


def path_shaped(tok):
    if not tok or '/' not in tok or BAD_CHARS.search(tok) or '://' in tok:
        return False
    if tok.startswith(('/', '~', '.', '@')) or tok.endswith('/') or '//' in tok:
        return False
    base = os.path.basename(tok)
    ext = base.rsplit('.', 1)[1] if '.' in base else ''
    if not (ext in EXTS or base in ('Makefile', 'Dockerfile')):
        return False
    first = tok.split('/', 1)[0]
    if first in OWN_DIRS or first in GENERATED or '.' in first:
        return False  # this repo's own, generated output, or a host name
    return True


def repo_hints(sentence, names, orgs):
    """Clone names and Org/repo mentions in a sentence -> set of repo names."""
    hit = set()
    for n in names:
        if re.search(r'(?<![\w.-])' + re.escape(n) + r'(?![\w-])', sentence, re.I):
            hit.add(n)
    for m in re.finditer(r'(?<![\w/.-])(' + '|'.join(map(re.escape, orgs)) + r')/([\w.-]+)',
                         sentence) if orgs else []:
        hit.add(m.group(2).rstrip('.'))
    return hit


def github_sources(root, domain):
    """The github repo entries of a domain's sources.json (update.md § `sources.json` schema)."""
    try:
        with open(os.path.join(root, 'knowledge', domain, 'sources.json'), encoding='utf-8') as f:
            data = json.load(f)
    except (OSError, ValueError):
        return []
    srcs = data.get('sources') if isinstance(data, dict) else None
    return [r for s in srcs if isinstance(s, dict) and s.get('tool') == 'github'
            for r in (s.get('repos') if isinstance(s.get('repos'), list) else [])
            if isinstance(r, dict) and r.get('repo')] if isinstance(srcs, list) else []


def domain_repos(root, domain):
    repos, orgs = [], set()
    for g in github_sources(root, domain):
        repos.append(g['repo'])
        if g.get('org'):
            orgs.add(g['org'])
    return repos, orgs


def domain_paths(root, domain):
    """(path, repo) for each non-root path a domain's sources.json declares."""
    return [(p.strip('/'), g['repo']) for g in github_sources(root, domain)
            for p in g.get('paths', []) if isinstance(p, str) and p not in ('.', '')]


def main():
    args = sys.argv[1:]
    domain, as_json, root = None, False, None
    while args:
        a = args.pop(0)
        if a == '--domain' and args:
            domain = args.pop(0)
        elif a == '--json':
            as_json = True
        else:
            root = a
    root = root or os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
    listing = git(['ls-files', '--cached', '--others', '--exclude-standard', '-z', 'knowledge'], root)
    if listing is None:
        return 0
    pages = sorted(p for p in listing.split('\0')
                   if p.endswith('.md') and not SKIP_PAGE.search(p)
                   and (domain is None or p.startswith('knowledge/%s/' % domain)))
    clones = find_clones(root)
    names = sorted(clones)
    vocab = set(names)
    for d in sorted(os.listdir(os.path.join(root, 'knowledge'))) if os.path.isdir(os.path.join(root, 'knowledge')) else []:
        vocab.update(domain_repos(root, d)[0])
    vocab = sorted(vocab)
    dom_cache, dom_paths = {}, {}
    counts = {'checked': 0, 'found': 0, 'missing': 0, 'symbols': 0, 'nocheck': 0, 'skipped': 0}
    rows, nocheck = [], []

    for page in pages:
        dom = page.split('/')[1]
        if dom not in dom_cache:
            dom_cache[dom] = domain_repos(root, dom)
        drepos, dorgs = dom_cache[dom]
        if dom not in dom_paths:
            dom_paths[dom] = domain_paths(root, dom)
        orgs = set(dorgs)
        try:
            with open(os.path.join(root, page), encoding='utf-8', errors='replace') as fh:
                lines = fh.read().split('\n')
        except OSError:
            continue
        fence = None
        for n, line in enumerate(lines, 1):
            m = FENCE.match(line)
            if m:
                fence = None if fence == m.group(1) else (fence or m.group(1))
                continue
            if fence or '`' not in line:
                continue
            symbols = {}
            for m in SYMBOL_FORM.finditer(line):
                symbols[clean_token(m.group(2))] = m.group(1)
            spans = [(m.start(), clean_token(m.group(2))) for m in SPAN.finditer(line)]
            seen = set()
            for pos, tok in spans:
                if tok in seen or not path_shaped(tok):
                    continue
                seen.add(tok)
                if GONE.search(line):
                    counts['skipped'] += 1
                    continue
                # the sentence holding the span
                start, end = 0, len(line)
                for s in SENTENCE_END.finditer(line):
                    if s.end() <= pos:
                        start = s.end()
                    elif s.start() >= pos:
                        end = s.start()
                        break
                sentence = line[start:end]
                path = tok
                hints = repo_hints(sentence.replace(tok, ' '), vocab, orgs)
                lead = re.search(r'`([A-Za-z][\w-]*)`\s*\(?\s*$', line[:pos])
                if lead:  # "(`webapp` `src/x.tsx`)": a repo named just before the path
                    hints.add(lead.group(1))
                first, _, rest = path.partition('/')
                m = re.match(r'^(%s)/([\w.-]+)/(.+)$' % '|'.join(map(re.escape, orgs)), path)
                if m:
                    hints, path = {m.group(2)}, m.group(3)
                elif first in vocab and '/' in rest:
                    hints, path = {first}, rest
                if '/' not in path:
                    continue
                if not hints:  # a path under a clone-less repo's declared paths belongs to it
                    for d in dom_paths.get(dom, []):
                        if d[1] not in clones and path.startswith(d[0] + '/') or path == d[0]:
                            hints = {d[1]}
                            break
                named = bool(hints)
                cand = sorted(hints) if hints else (drepos if drepos else names)
                hits = []
                for cn in names:
                    for f in lookup(clones[cn], path):
                        hits.append((cn, f))
                if not hits and path.split('/', 1)[0] in SHARED_DIRS:
                    continue  # this repo's own file, or too ambiguous to call missing
                counts['checked'] += 1
                if hits:
                    counts['found'] += 1
                    sym = symbols.get(tok)
                    if sym:
                        s = sym[:-2] if sym.endswith('()') else sym
                        s = s.split('::')[-1]
                        if IDENT.match(s):
                            pat = re.compile(r'(?<![\w$])' + re.escape(s) + r'(?![\w$])')
                            ok = False
                            for cn, f in hits:
                                try:
                                    with open(os.path.join(clones[cn]['path'], f), encoding='utf-8',
                                              errors='replace') as fh:
                                        if pat.search(fh.read()):
                                            ok = True
                                            break
                                except OSError:
                                    ok = True  # cannot read: not judged
                                    break
                            if not ok:
                                counts['symbols'] += 1
                                where = ', '.join('%s@%s' % (cn, clones[cn]['date']) for cn in
                                                  sorted({c for c, _ in hits}))
                                rows.append({'page': page, 'line': n, 'kind': 'symbol not in file',
                                             'symbol': sym, 'path': path, 'looked_in': where})
                    continue
                lacking = [c for c in cand if c not in clones]
                if named and lacking or not clones:
                    counts['nocheck'] += 1
                    nocheck.append({'page': page, 'line': n, 'path': path, 'repos': lacking})
                    continue
                counts['missing'] += 1
                looked = ', '.join('%s@%s' % (c, clones[c]['date'])
                                   for c in (cand if cand != names else names) if c in clones)
                if not named and not drepos:
                    looked = 'every clone, last commits below'
                if lacking:
                    looked += '; the domain also draws on %s, with no clone here' % ', '.join(lacking)
                rows.append({'page': page, 'line': n, 'kind': 'missing path', 'path': path,
                             'looked_in': looked})

    if as_json:
        print(json.dumps({'summary': counts, 'problems': rows, 'not_checked': nocheck,
                          'clones': {c: clones[c]['date'] for c in names}}, indent=1))
        return 0
    cur = None
    for r in rows:
        if r['page'] != cur:
            cur = r['page']
            print(cur)
        if r['kind'] == 'missing path':
            print('  %s:%d  missing path  %s  (looked in: %s)' % (r['page'], r['line'], r['path'], r['looked_in']))
        else:
            print('  %s:%d  symbol not in file  %s  %s  (found in: %s)' % (
                r['page'], r['line'], r['symbol'], r['path'], r['looked_in']))
    print()
    print('references checked: %d' % counts['checked'])
    print('found: %d' % counts['found'])
    print('missing: %d' % counts['missing'])
    print('symbols missing: %d' % counts['symbols'])
    print('not checked, no clone: %d' % counts['nocheck'])
    print('left out, line says the code is gone on purpose: %d' % counts['skipped'])
    if nocheck:
        repos = {}
        for r in nocheck:
            for repo in r['repos'] or ['(no clones here)']:
                repos[repo] = repos.get(repo, 0) + 1
        print('  no clone for: ' + ', '.join('%s (%d)' % kv for kv in sorted(repos.items())))
    print('clones (last commit):')
    for c in names:
        print('  %s  %s' % (c, clones[c]['date']))
    return 0


if __name__ == '__main__':
    sys.exit(main())
