#!/usr/bin/env python3
"""session-evidence.py — what agents open and what they read again, from this machine's session transcripts.

  skills/exobrain-audit/scripts/session-evidence.py [--agent claude] [--since YYYY-MM-DD]
      [--transcripts DIR]... [--situations FILE.json] [<repo>]

Evidence for the audit's second mode (earning.md), both ways. Loaded and unused: which
rows of the generated indexes sessions ever opened. Missing: what agents read, list, ask
--help for and fail on again and again, session after session. A report, never a gate:
it prints Markdown and exits 0, or 2 on a bad argument.

<repo> defaults to the main checkout of the repository the script sits in (a linked
worktree resolves to its main checkout); --since defaults to 28 days before today.

An agent's layout — where its transcripts sit, how a transcript line reads, what a
session loads before its first turn, and which files are its generated indexes — is one
class below, registered in LAYOUTS; --agent picks one. Claude Code's (ClaudeCodeLayout):
transcripts under ~/.claude/projects, $CLAUDE_CONFIG_DIR/projects when that is set, and
each --transcripts DIR; in each, the directories named after the checkout's absolute path
with every character but a letter or a digit replaced by "-" (Claude Code's own naming),
so sessions started in a subdirectory or in a sibling worktree <checkout>--<branch> are
included. A directory whose name goes on into a tmp/ copy (a test run, a sandbox), a
.claude/worktrees/ worktree (a sub-agent's) or a scratchpad is skipped. The load is every
file the root CLAUDE.md and .claude/CLAUDE.md reach by @-import, each once, as the
healthcheck sums it; the indexes are .claude/optional-skills.md, .claude/tools-index.md
and .claude/knowledge-index.md.

A session counts when it has a user turn, at least three tool calls and started on or
after --since; sidechain (sub-agent) lines are ignored. Printed: sessions and tool calls;
the words each auto-loaded surface carries; files read; areas read; directories listed;
--help asked; failed tool calls by kind and by command head; situations (a regex over
shell commands, the generic ones built in, an instance's own added with --situations
FILE.json, a {"label": "regex"} object); sub-agent calls by model; per index how many
rows exist, which were opened (a row's doc read, its skill invoked, or any file under a
README row's directory read) and which never were; the auto-loaded files read again.

Read-only, and no transcript text is printed: only counts, this repository's own paths
and command heads. A path counts only when it is this repository's, normalized to
repo-relative and bucketed: a workspace to workspaces/<ws>/, and a top-level directory
with no tracked file (tmp/, src/, local/ …; .claude/ aside, which holds the indexes) to
<dir>/*, so no clone, mount checkout or private scope is named. A command head or a
--help target is printed only when it names a tracked file or a program on PATH, an MCP
tool only as "mcp tool"; any other is "(other)". Index rows under a "## Mounted:" heading are a mount's and are not read. A
surface outside the checkout is summed, not named. Nothing is written.
"""
import argparse
import collections
import datetime
import json
import os
import re
import shutil
import statistics
import subprocess
import sys

GENERIC_SITUATIONS = {
    'landing script': r'\bland\.sh\b',
    'create-worktree': r'create-worktree\.sh',
    'git commit': r'\bgit commit\b',
    'git push': r'\bgit push\b',
    'validate': r'validate-exobrain\.sh',
    'authoring review': r'authoring-review\.sh',
    'behavior suite': r'behavior/run\.sh',
    'unit suite': r'unit/run\.sh',
    'A/B harness': r'exobrain-ab/scripts/run\.sh',
    'connect-agent': r'connect-agent\.sh',
    'security-findings': r'security-findings\.py',
    'dotenv touched': r'(^|[\s/])\.env\b',
    'tmp/ used': r'(^|[\s/"\'])tmp/',
    'claude -p spawned': r'\bclaude\b[^|;&]* -p\b',
}

ERR_HEADS = [
    ('zsh glob no matches', r'no matches found'),
    ('command not found', r'command not found'),
    ('no such file', r'No such file or directory'),
    ('permission denied / sandbox', r'[Pp]ermission denied|Operation not permitted|sandbox'),
    ('timeout', r'timed out|[Tt]imeout'),
    ('git not ff / diverged', r'Not possible to fast-forward|diverged|non-fast-forward'),
    ('git worktree / branch exists', r'already exists|already checked out|is already used by worktree'),
    ('python traceback', r'Traceback \(most recent call last\)'),
    ('module not found', r'ModuleNotFoundError|No module named'),
    ('json parse', r'JSONDecodeError|parse error|Unexpected token'),
    ('http 401/403', r'\b40[13]\b|[Uu]nauthorized|[Ff]orbidden'),
    ('http 404', r'\b404\b|Not Found'),
    ('file not read before edit', r'File has not been read yet'),
    ('edit string not found', r'String to replace not found|not unique'),
    ('file too large to read', r'exceeds maximum allowed|too large'),
    ('validator refused', r'validate-exobrain|refus'),
    ('user denied tool', r"user doesn't want to proceed|was rejected|denied"),
    ('unbound variable', r'unbound variable'),
    ('usage error', r'^[Uu]sage:|unrecognized arguments|unknown option|invalid option|illegal option'),
]

ROOT_SPECS = ('AGENTS.md', 'CLAUDE.md', 'CODEX.md')


def run_git(cwd, *args):
    try:
        r = subprocess.run(['git', '-C', cwd, '-c', 'core.quotePath=false'] + list(args),
                           capture_output=True, text=True)
    except OSError:
        return None
    return r.stdout if r.returncode == 0 else None


def main_checkout(start):
    """The main checkout of the repository containing start (a worktree resolves to it)."""
    out = run_git(start, 'rev-parse', '--git-common-dir')
    if not out:
        return None
    common = out.strip()
    if not os.path.isabs(common):
        common = os.path.join(start, common)
    return os.path.dirname(os.path.normpath(common))


class Repo:
    def __init__(self, path, given=None):
        self.path = path
        # the path as the agent saw it may differ from git's (symlinked temp dirs)
        self.bases = [path] + ([given] if given and given != path else [])
        tracked = (run_git(path, 'ls-files') or '').splitlines()
        tops, rootfiles, collections_ = set(), set(), set()
        for t in tracked:
            parts = t.split('/')
            if len(parts) == 1:
                rootfiles.add(parts[0])
            else:
                tops.add(parts[0])
            if len(parts) == 3 and parts[2] == 'AGENTS.md':
                collections_.add(parts[0])
        untracked = set()
        try:
            for e in os.listdir(path):
                if e not in ('.git', '.claude') and e not in tops and os.path.isdir(os.path.join(path, e)):
                    untracked.add(e)
        except OSError:
            pass
        self.names = {os.path.basename(t) for t in tracked}
        self.untracked = untracked
        self.collections = collections_
        alltops = tops | untracked
        self.top_rx = re.compile(r'(?:^|/)((?:%s)/[^\s\'"]*)$' % '|'.join(re.escape(t) for t in sorted(alltops))) if alltops else None
        self.root_rx = re.compile(r'(?:^|/)(%s)$' % '|'.join(re.escape(t) for t in sorted(rootfiles))) if rootfiles else None
        self.clone_rx = re.compile(r'^src/%s(?:--[^/]+)?/(.*)$' % re.escape(os.path.basename(path)))

    def norm(self, p):
        """A path as the repo-relative path it names, or None when it is not this repository's."""
        p = p.strip('\'"')
        if p.startswith('~'):
            p = os.path.expanduser(p)
        if p.startswith('/'):
            for base in self.bases:
                if p == base or p.startswith(base + '/'):
                    p = p[len(base) + 1:]
                    break
                if p.startswith(base + '--'):
                    rest = p[len(base) + 2:]
                    p = rest.split('/', 1)[1] if '/' in rest else ''
                    break
            else:
                return None
        m = re.match(r'\.claude/worktrees/[^/]+/(.*)$', p)
        if m:
            p = m.group(1)
        m = self.top_rx.search(p) if self.top_rx else None
        if m:
            q = m.group(1)
            m2 = self.clone_rx.match(q)
            if m2:
                return self.norm(m2.group(1)) or None
            return q
        m = self.root_rx.search(p) if self.root_rx else None
        return m.group(1) if m else None

    def bucket(self, p):
        """Collapse per-instance paths so recurring kinds of read are comparable, and name
        nothing under a directory the repository does not track."""
        top = p.split('/', 1)[0]
        if '/' in p and top in self.untracked:
            return top + '/*'
        return re.sub(r'^workspaces/\d{4}/\d{2}/[^/]+/', 'workspaces/<ws>/', p)

    def path_of(self, p):
        n = self.norm(p)
        return self.bucket(n) if n else None

    def area(self, p):
        parts = p.split('/')
        if len(parts) == 1 or parts[-1] == '*':
            return p
        n = 3 if parts[0] in self.collections else 2
        return '/'.join(parts[:n])

    def command(self, name):
        """A command head as printed: a tracked file's name or a program on PATH, else (other)."""
        if not name or name == '?':
            return '(other)'
        if name in self.names or shutil.which(name):
            return name
        return '(other)'


def command_head(cmd):
    body = re.sub(r'^\s*cd\s+\S+\s*(&&|;)\s*', '', cmd)
    hm = re.match(r'\s*(?:[A-Z_]+=\S+\s+)*([\w./~-]+)', body)
    return os.path.basename(hm.group(1)) if hm else '?'


def words(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        return len(f.read().split())


def at_imports(start_files):
    """Every file the start files reach by @-import lines, each once, in walk order."""
    seen, order, stack = set(), [], list(reversed(start_files))
    while stack:
        f = stack.pop()
        if not os.path.isfile(f):
            continue
        f = os.path.realpath(f)
        if f in seen:
            continue
        seen.add(f)
        order.append(f)
        here, nxt = os.path.dirname(f), []
        with open(f, encoding='utf-8', errors='replace') as fh:
            for line in fh:
                m = re.match(r'^@(\S+)\s*$', line)
                if m:
                    t = m.group(1)
                    t = os.path.expanduser(t) if t.startswith('~/') else (t if t.startswith('/') else os.path.join(here, t))
                    nxt.append(t)
        stack += reversed(nxt)
    return order


# ---------------------------------------------------------------- agent layouts
#
# Each layout says, for one agent: transcript_files(repo, extra_roots) -> [path];
# read_session(path, repo, situations) -> dict or None, with the keys report() reads;
# surfaces(main_path) -> [(repo-relative path or None when outside, words)], empty when
# the agent is not connected; INDEX_FILES, its generated indexes, repo-relative.

class ClaudeCodeLayout:
    name = 'Claude Code'
    INDEX_FILES = ('.claude/optional-skills.md', '.claude/tools-index.md', '.claude/knowledge-index.md')
    SKIP_RX = re.compile(r'-tmp-|-claude-worktrees-|scratchpad')

    @staticmethod
    def encode(path):
        return re.sub(r'[^A-Za-z0-9]', '-', path)

    def transcript_files(self, repo, extra_roots):
        roots = [os.path.expanduser('~/.claude/projects')]
        if os.environ.get('CLAUDE_CONFIG_DIR'):
            roots.append(os.path.join(os.path.expanduser(os.environ['CLAUDE_CONFIG_DIR']), 'projects'))
        roots += [os.path.expanduser(r) for r in extra_roots]
        prefixes = {self.encode(b) for b in repo.bases}
        files, seen = [], set()
        for r in roots:
            try:
                names = sorted(os.listdir(r))
            except OSError:
                continue
            for n in names:
                rests = [n[len(p):] for p in prefixes if n.startswith(p)]
                if not any(rest == '' or (rest.startswith('-') and not self.SKIP_RX.search(rest)) for rest in rests):
                    continue
                d = os.path.realpath(os.path.join(r, n))
                if d in seen or not os.path.isdir(d):
                    continue
                seen.add(d)
                try:
                    files += [os.path.join(d, f) for f in sorted(os.listdir(d)) if f.endswith('.jsonl')]
                except OSError:
                    pass
        return files

    def read_session(self, path, repo, situations):
        reads, lists, helps = [], [], []
        errs, err_cmd = collections.Counter(), collections.Counter()
        skills_used, agent_models = [], []
        trig = set()
        ts, user_turns, n_tools = [], 0, 0
        pending = {}
        with open(path, errors='replace') as fh:
            for line in fh:
                try:
                    o = json.loads(line)
                except ValueError:
                    continue
                if not isinstance(o, dict) or o.get('isSidechain'):
                    continue
                t = o.get('timestamp')
                if isinstance(t, str):
                    ts.append(t)
                m = o.get('message') or {}
                c = m.get('content') if isinstance(m, dict) else None
                if o.get('type') == 'user':
                    if isinstance(c, str):
                        user_turns += 1
                    elif isinstance(c, list):
                        for b in c:
                            if not isinstance(b, dict):
                                continue
                            if b.get('type') == 'text':
                                user_turns += 1
                            if b.get('type') == 'tool_result' and b.get('is_error'):
                                body = b.get('content')
                                if isinstance(body, list):
                                    body = ' '.join(x.get('text', '') for x in body if isinstance(x, dict))
                                body = str(body or '')[:4000]
                                for label, rx in ERR_HEADS:
                                    if re.search(rx, body, re.M):
                                        errs[label] += 1
                                        break
                                else:
                                    errs['other'] += 1
                                head = pending.get(b.get('tool_use_id'))
                                if head:
                                    err_cmd[head] += 1
                    continue
                if o.get('type') != 'assistant' or not isinstance(c, list):
                    continue
                for b in c:
                    if not isinstance(b, dict) or b.get('type') != 'tool_use':
                        continue
                    name = str(b.get('name', ''))
                    inp = b.get('input') or {}
                    if not isinstance(inp, dict):
                        inp = {}
                    n_tools += 1
                    pending[b.get('id')] = 'mcp tool' if name.startswith('mcp__') else name
                    if name == 'Bash':
                        cmd = str(inp.get('command', ''))
                        pending[b.get('id')] = repo.command(command_head(cmd))
                        for seg in re.split(r'\|\||&&|[;|\n]', cmd):
                            if not re.match(r'\s*(cat|sed|head|tail|less|bat)\b', seg):
                                continue
                            for p in re.findall(r'[\w./@~-]+\.(?:md|json|sh|py|csv|txt|ya?ml)\b', seg):
                                n = repo.path_of(p)
                                if n:
                                    reads.append(n)
                        for label, rx in situations.items():
                            if rx.search(cmd):
                                trig.add(label)
                        for mm in re.finditer(r'\b(?:ls|find|tree)\s+(?:-[\w-]+\s+)*([\w./~-]+)', cmd):
                            n = repo.norm(mm.group(1).rstrip('/') + '/x')
                            if n:
                                lists.append(repo.bucket(os.path.dirname(n)))
                        for mm in re.finditer(r'([\w./~-]+)\s+(?:-h\b|--help\b)', cmd):
                            helps.append(repo.command(os.path.basename(mm.group(1))))
                    elif name == 'Read':
                        n = repo.path_of(str(inp.get('file_path', '')))
                        if n:
                            reads.append(n)
                    elif name == 'Skill':
                        skills_used.append(str(inp.get('skill', '')).split(':')[-1].split('.')[0])
                    elif name in ('Agent', 'Task'):
                        trig.add('subagent')
                        agent_models.append(str(inp.get('model') or 'inherit'))
        if user_turns < 1 or not ts:
            return None
        return dict(trig=trig, skills_used=skills_used, agent_models=agent_models, reads=reads, lists=lists,
                    helps=helps, errs=errs, err_cmd=err_cmd, n_tools=n_tools, first=min(ts), last=max(ts))

    def surfaces(self, main_path):
        if not os.path.isfile(os.path.join(main_path, '.claude', 'CLAUDE.md')):
            return []
        root = os.path.realpath(main_path)
        rows = []
        for f in at_imports([os.path.join(main_path, 'CLAUDE.md'), os.path.join(main_path, '.claude', 'CLAUDE.md')]):
            rel = os.path.relpath(f, root)
            rows.append((None if rel.startswith('..') else rel, words(f)))
        return rows


LAYOUTS = {'claude': ClaudeCodeLayout}


# ---------------------------------------------------------------- the report

def parse_index(repo_path, rel):
    """Rows of a generated index: [(name, path)]. A line that is one backticked path holding
    <name> opens a group; a "## Mounted:" heading ends this checkout's rows."""
    f = os.path.join(repo_path, rel)
    if not os.path.isfile(f):
        return None
    rows, group = [], None
    with open(f, encoding='utf-8', errors='replace') as fh:
        for line in fh:
            line = line.rstrip('\n')
            if line.startswith('## Mounted:'):
                break
            if not line.strip():
                group = None
                continue
            g = re.match(r'^`([^`]*<name>[^`]*)`\s*$', line)
            if g:
                group = g.group(1)
                continue
            r = re.match(r'^- ([^:\s]+):', line)
            if r and group:
                rows.append((r.group(1), group.replace('<name>', r.group(1))))
    return rows


def opened_by(sessions, rows):
    """Per row, the number of sessions that opened it; and the number of sessions that opened any row."""
    counts = collections.Counter()
    any_n = 0
    for s in sessions:
        rs, su = set(s['reads']), set(s['skills_used'])
        hit = False
        for name, p in rows:
            ok = p in rs
            if not ok and p.endswith('/SKILL.md') and name in su:
                ok = True
            if not ok and p.endswith('/README.md'):
                d = os.path.dirname(p) + '/'
                ok = any(x.startswith(d) for x in rs)
            if ok:
                counts[name] += 1
                hit = True
        any_n += hit
    return counts, any_n


def load_situations(path):
    sits = dict(GENERIC_SITUATIONS)
    if path:
        with open(path) as fh:
            extra = json.load(fh)
        if not isinstance(extra, dict):
            raise ValueError('--situations: expected a {"label": "regex"} object')
        sits.update({str(k): str(v) for k, v in extra.items()})
    return {k: re.compile(v) for k, v in sits.items()}


def counted(sessions, key):
    c, tot = collections.Counter(), collections.Counter()
    for s in sessions:
        for x in set(s[key]):
            c[x] += 1
        for x in s[key]:
            tot[x] += 1
    return c, tot


def report(repo, layout, sessions, since):
    N = len(sessions)
    out = []
    pct = lambda v: f"{100 * v // N}%"
    out.append(f"# Session evidence: {layout.name}")
    out.append(f"sessions: {N} ({min(s['first'] for s in sessions)[:10]} .. {max(s['last'] for s in sessions)[:10]}), since {since}")
    out.append(f"tool calls per session: median {statistics.median(s['n_tools'] for s in sessions):.0f}, mean {statistics.mean(s['n_tools'] for s in sessions):.0f}")

    surfaces = layout.surfaces(repo.path)
    if surfaces:
        total = sum(w for _, w in surfaces)
        out.append(f"\n## The load: words a session carries before its first turn ({total}, about {total * 13 // 10} tokens)")
        inside = [(rel, w) for rel, w in surfaces if rel]
        for rel, w in sorted(inside, key=lambda r: -r[1]):
            out.append(f"- {rel}: {w}")
        outside = [w for rel, w in surfaces if not rel]
        if outside:
            out.append(f"- outside the checkout, {len(outside)} file(s): {sum(outside)}")

    rc, rt = counted(sessions, 'reads')
    out.append("\n## Files read, by sessions (top 70; reads total in brackets)")
    for k, v in rc.most_common(70):
        out.append(f"- {k}: {v} ({pct(v)}) [{rt[k]}]")

    area = collections.Counter()
    for s in sessions:
        for a in {repo.area(p) for p in s['reads']}:
            area[a] += 1
    out.append("\n## Areas read, by sessions (top 60)")
    for k, v in area.most_common(60):
        out.append(f"- {k}: {v} ({pct(v)})")

    lc, lt = counted(sessions, 'lists')
    out.append("\n## Directories listed (ls/find/tree), by sessions (top 30)")
    for k, v in lc.most_common(30):
        out.append(f"- {k}: {v} ({pct(v)}) [{lt[k]}]")

    hc, ht = counted(sessions, 'helps')
    out.append("\n## --help asked, by sessions (top 25)")
    for k, v in hc.most_common(25):
        out.append(f"- {k}: {v} ({pct(v)}) [{ht[k]}]")

    ec, et, cc, ct = collections.Counter(), collections.Counter(), collections.Counter(), collections.Counter()
    for s in sessions:
        for k, v in s['errs'].items():
            ec[k] += 1
            et[k] += v
        for k, v in s['err_cmd'].items():
            cc[k] += 1
            ct[k] += v
    tot_err, tot_tools = sum(et.values()), sum(s['n_tools'] for s in sessions)
    out.append(f"\n## Failed tool calls: {tot_err} of {tot_tools} ({100 * tot_err / tot_tools:.1f}%), by kind (sessions) [total]")
    for k, v in ec.most_common():
        out.append(f"- {k}: {v} ({pct(v)}) [{et[k]}]")
    out.append("\n## Failed tool calls by command head (sessions) [total] (top 30)")
    for k, v in cc.most_common(30):
        out.append(f"- {k}: {v} ({pct(v)}) [{ct[k]}]")

    tc = collections.Counter()
    for s in sessions:
        for k in s['trig']:
            tc[k] += 1
    out.append("\n## Situations, by sessions")
    for k, v in tc.most_common():
        out.append(f"- {k}: {v} ({pct(v)})")

    am = collections.Counter(m for s in sessions for m in s['agent_models'])
    out.append("\n## Sub-agent calls by model: " + (', '.join(f"{k}: {v}" for k, v in am.most_common()) or 'none'))

    out.append("\n## Index rows by sessions that opened the doc (or invoked the skill)")
    for idx in layout.INDEX_FILES:
        rows = parse_index(repo.path, idx)
        if rows is None:
            out.append(f"\n### {idx}: absent, skipped")
            continue
        counts, any_n = opened_by(sessions, rows)
        names = [n for n, _ in rows]
        zero = [n for n in names if counts[n] == 0]
        used = sorted(((counts[n], n) for n in names if counts[n]), key=lambda x: (-x[0], x[1]))
        out.append(f"\n### {idx}: {len(rows)} rows, {len(zero)} never opened; {any_n} of {N} sessions opened at least one row ({pct(any_n)})")
        out.append("opened: " + (", ".join(f"{n} {c}" for c, n in used) or "none"))
        out.append("never opened: " + (", ".join(zero) or "none"))

    auto = [rel for rel, _ in surfaces if rel] or \
        [f for f in ROOT_SPECS + layout.INDEX_FILES if os.path.isfile(os.path.join(repo.path, f))]
    out.append("\n## Auto-loaded files read again, by sessions")
    for f in auto:
        out.append(f"- {f}: {rc.get(f, 0)} ({pct(rc.get(f, 0))}) [{rt.get(f, 0)}]")
    return '\n'.join(out)


def main(argv=None):
    ap = argparse.ArgumentParser(description='What agents open and what they read again, from this machine\'s session transcripts.')
    ap.add_argument('--agent', default='claude', choices=sorted(LAYOUTS), help='whose transcripts to read (default: claude)')
    ap.add_argument('--since', default=(datetime.date.today() - datetime.timedelta(days=28)).isoformat(), help='YYYY-MM-DD')
    ap.add_argument('--transcripts', action='append', default=[], metavar='DIR', help='an extra transcripts root (repeatable)')
    ap.add_argument('--situations', metavar='FILE.json', help='extra {"label": "regex"} situations over shell commands')
    ap.add_argument('repo', nargs='?', help='the repository (default: the one this script sits in)')
    a = ap.parse_args(argv)
    try:
        datetime.date.fromisoformat(a.since)
    except ValueError:
        print(f"session-evidence: --since wants YYYY-MM-DD, got {a.since}", file=sys.stderr)
        return 2
    start = os.path.abspath(a.repo) if a.repo else os.path.dirname(os.path.abspath(__file__))
    main_path = main_checkout(start)
    if not main_path:
        print(f"session-evidence: not a repository: {start}", file=sys.stderr)
        return 2
    repo = Repo(main_path, os.path.abspath(a.repo) if a.repo else None)
    layout = LAYOUTS[a.agent]()
    try:
        situations = load_situations(a.situations)
    except (OSError, ValueError, re.error) as e:
        print(f"session-evidence: {e}", file=sys.stderr)
        return 2
    files = layout.transcript_files(repo, a.transcripts)
    if not files:
        print(f"session-evidence: no {layout.name} transcripts found for {repo.path}")
        return 0
    sessions = []
    for f in files:
        try:
            s = layout.read_session(f, repo, situations)
        except (OSError, ValueError, TypeError, AttributeError) as e:
            print(f"skip {os.path.basename(f)}: {type(e).__name__}", file=sys.stderr)
            continue
        if s and s['n_tools'] >= 3 and s['first'][:10] >= a.since:
            sessions.append(s)
    if not sessions:
        print(f"session-evidence: {len(files)} transcript files for {repo.path}, none a counted session since {a.since}")
        return 0
    print(report(repo, layout, sessions, a.since))
    return 0


if __name__ == '__main__':
    sys.exit(main())
