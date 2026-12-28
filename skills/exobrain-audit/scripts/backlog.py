#!/usr/bin/env python3
"""backlog.py — what stands in the tree that no check refuses, listed without a model.

  skills/exobrain-audit/scripts/backlog.py [--since <ref>] [--only <section>[,<section>]] [<repo>]

The validator reads mostly what a branch adds, so what was in the tree before a check
existed stays, and some things no check reads at all. Each section below lists one kind
as candidates: a screen for the audit's reading pass, never a verdict. A line is read
before anything is done about it. Exits 0; writes nothing; reads tracked files only,
except the last section.

Sections (--only takes their names):
  paths        A repository path in backticks that resolves nowhere: not from the root,
               not from the naming file's directory or any directory above it (a skill's
               or a scope's own paths), not in a clone under src/, and not a path git
               ignores (a generated file exists per machine). Judged: a token that starts
               at one of this repository's top-level directories, or one ending in .md
               whose first directory this repository has somewhere. Two lists: a path
               the history shows this repository once held and deleted or renamed, and a
               path under its own directories that it never held. A path under a name
               many repositories share (scripts/, tests/, tools/, skills/, src/, docs/)
               that it never held is taken for another repository's and left out. Not
               judged: a placeholder (< > { } $ * … YYYY NNNN), a URL, an absolute or ~
               path, a <mount>:<path> citation, a line that says the thing is gone.
  sections     A `file` § Heading reference naming no heading of that file, over the
               whole tree, through scripts/section-refs.py when the instance has it.
  binaries     Tracked binary files by area, and the largest tracked files of any kind
               outside workspaces/.
  ws-links     A Markdown link from outside workspaces/ into a dated workspace.
  machine      A machine's absolute home path outside a host scope.
  env          A skill or tool doc that reads a value out of an .env file in a command.
  skills       Per skill: a frontmatter name that differs from its directory; no commit
               for 180 days; declared at the always tier with no behavior case beside it
               and none that covers it.
  covers       A path a behavior case's meta.json or a unit harness's "# covers:" line
               names that the tree does not hold.
  tests        A test file no runner reaches: not a test-*.sh or test_*.py directly in a
               tests/unit/ directory or in the unit suite's own skills/exobrain-tests/unit/,
               where the unit runner looks, and named by no other tracked script, registry
               or workflow.
  retired      With --since <ref> (default: the last commit older than 90 days): how many
               paths were deleted or renamed since, the directories they left, and what
               the tree still calls by a deleted name (scripts/dangling-names.py).
  local        This machine, not the tree: worktrees by last commit, dirty state and
               whether their branch is merged; clones under src/ with their last commit
               date; the size of tmp/ and src/.

Not read by any section: workspaces/ (records that outdate by design), _raw/ folders,
tmp/, TIMELINE.md, history files, adopted-feed.md and the canonical seed's feed cards
(seed/feed/). `paths`, `machine` and `sections` also
leave out tests/, fixtures/ and cases/ directories, which hold made-up paths on purpose.
"""
import argparse
import collections
import datetime
import json
import os
import re
import subprocess
import sys

CAP = 40
BINARY = ("png jpg jpeg gif webp heic ico bmp tiff pdf mp3 wav m4a mp4 mov avi zip gz tgz tar 7z "
          "docx xlsx pptx doc xls ppt woff woff2 ttf otf sqlite db").split()
PAST = re.compile(r"(^|/)(workspaces|_raw|tmp)/|(^|/)(TIMELINE\.md|history[^/]*\.md|timeline\.md)$|^adopted-feed\.md$|^seed/feed/")
MADE_UP = re.compile(r"(^|/)(tests|fixtures|cases)/")
# Top-level names many repositories share: a path under one that this repository never held is taken
# for another repository's.
SHARED = {"scripts", "tests", "tools", "skills", "src", "docs", "lib", "bin"}
GONE = re.compile(r"\b(deleted|removed|retired|dissolved|renamed|replaced|superseded|formerly|no longer|moved to)\b", re.I)
PLACEHOLDER = re.compile(r"[<>{}$*…|]|\.\.\.|YYYY|NNNN|XXXX")
TICK = re.compile(r"`([^`\s]{3,200})`")
LINK = re.compile(r"\]\(\s*<?([^)\s>]+)")
HOME = re.compile(r"(?<![\w.])(/Users|/home)/([a-z][a-z0-9_.-]*)/")
NOBODY = {"you", "me", "user", "username", "name", "example", "runner", "someone", "shared"}
ENV_READ = re.compile(r"\b(grep|cat|source|sed|awk|cut)\b[^|;&]*\s\S*\.env\b(?!\.example)|^\s*(\$\s*)?\.\s+\S*\.env\b(?!\.example)")
# The suite's own cases and harnesses sit in skills/exobrain-tests/, a skill's own in its tests/.
CASE_META = re.compile(r"((^|/)tests/behavior/|^skills/exobrain-tests/behavior/).*/meta\.json$")
HARNESS = re.compile(r"((^|/)tests/unit/|^skills/exobrain-tests/unit/)(test-[^/]+\.sh|test_[^/]+\.py)$")
TEST_FILE = re.compile(r"(^|/)(test-[^/]+\.sh|test_[^/]+\.py|[^/]+_test\.py)$")


def git(repo, *args, timeout=120):
    try:
        return subprocess.run(["git", "-C", repo, "-c", "core.quotePath=false", *args],
                              capture_output=True, text=True, timeout=timeout).stdout
    except (subprocess.TimeoutExpired, OSError):
        return ""


def read(repo, path):
    try:
        with open(os.path.join(repo, path), encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def head(title, count=None):
    print(f"\n-- {title}" + (f": {count}" if count is not None else ""))


def listing(rows, cap=CAP):
    for r in rows[:cap]:
        print(f"  {r}")
    if len(rows) > cap:
        print(f"  … and {len(rows) - cap} more")


def prose_lines(text):
    """(line number, line) outside fenced blocks."""
    fenced = False
    for n, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith(("```", "~~~")):
            fenced = not fenced
            continue
        if not fenced:
            yield n, line


class Tree:
    def __init__(self, repo):
        self.repo = repo
        self.files = [f for f in git(repo, "ls-files", "-z").split("\0") if f]
        self.set = set(self.files)
        self.dirs = set()
        for f in self.files:
            d = os.path.dirname(f)
            while d and d not in self.dirs:
                self.dirs.add(d)
                d = os.path.dirname(d)
        self.top = {f.split("/", 1)[0] for f in self.files if "/" in f}
        self.live_md = [f for f in self.files if f.endswith(".md") and not PAST.search(f)]

    def holds(self, path):
        path = os.path.normpath(path)
        return path in self.set or path in self.dirs or os.path.exists(os.path.join(self.repo, path))


# ------------------------------------------------------------------------- sections

def ignored_tops(tree):
    out = set()
    for name in sorted(os.listdir(tree.repo)):
        if name not in tree.top and os.path.isdir(os.path.join(tree.repo, name)) and name != ".git":
            out.add(name)
    return out


def clones(tree):
    src = os.path.join(tree.repo, "src")
    if not os.path.isdir(src):
        return []
    return sorted(d for d in os.listdir(src)
                  if os.path.isdir(os.path.join(src, d, ".git")) and "--" not in d)


def once_held(tree):
    """Every path this repository tracked and deleted or renamed away, as a set."""
    out = set()
    for line in git(tree.repo, "log", "--format=", "--name-status", "--diff-filter=DR", "-M", "HEAD",
                    timeout=300).splitlines():
        parts = line.split("\t")
        if len(parts) > 1:
            out.add(parts[1])
    return out


def paths(tree, args):
    skip_top = ignored_tops(tree)
    cl = clones(tree)
    dir_names = {os.path.basename(d) for d in tree.dirs}
    cands = []
    for f in tree.live_md:
        if MADE_UP.search(f):
            continue
        here = os.path.dirname(f)
        for n, line in prose_lines(read(tree.repo, f)):
            if "`" not in line or GONE.search(line):
                continue
            for tok in TICK.findall(line):
                if PLACEHOLDER.search(tok) or "://" in tok or "@" in tok or tok[0] in "~/-.#":
                    continue
                tok = re.sub(r"(:\d+(-\d+)?|#L\d+(-L?\d+)?|\(\))$", "", tok).rstrip(".,;:")
                if ":" in tok or "/" not in tok:
                    continue
                first = tok.split("/", 1)[0]
                if first in skip_top:
                    continue
                own = first in tree.top
                if not own and not (tok.endswith(".md") and first in dir_names):
                    continue
                bases, d = [""], here
                while d:
                    bases.append(d)
                    d = os.path.dirname(d)
                if any(tree.holds(os.path.join(b, tok)) for b in bases):
                    continue
                tail = "/" + tok.rstrip("/")
                if not own and any(g.endswith(tail) for g in tree.set):
                    continue
                if any(os.path.exists(os.path.join(tree.repo, "src", c, tok)) for c in cl):
                    continue
                cands.append((f, n, tok, own and first not in SHARED))
    if cands:
        try:
            res = subprocess.run(["git", "-C", tree.repo, "check-ignore", "--stdin"],
                                 input="\n".join(sorted({c[2].rstrip("/") for c in cands})) + "\n",
                                 capture_output=True, text=True, timeout=60).stdout.split("\n")
        except (subprocess.TimeoutExpired, OSError):
            res = []
        ignored = set(res)
        cands = [c for c in cands if c[2].rstrip("/") not in ignored]
    held = once_held(tree) if cands else set()
    held_dirs = set()
    for h in held:
        d = os.path.dirname(h)
        while d and d not in held_dirs:
            held_dirs.add(d)
            d = os.path.dirname(d)
    was, never = [], []
    for f, n, tok, own in cands:
        t = tok.rstrip("/")
        once = t in held or t in held_dirs or any(h.endswith("/" + t) for h in held)
        if once:
            was.append(f"{f}:{n}  `{tok}`")
        elif own:
            never.append(f"{f}:{n}  `{tok}`")
    head("paths in backticks that resolve nowhere and that this repository once held", len(was))
    listing(was)
    head("paths in backticks under this repository's own directories that it never held", len(never))
    listing(never)


def sections(tree, args):
    script = os.path.join(tree.repo, "scripts", "section-refs.py")
    if not os.path.isfile(script):
        head("§ references")
        print("  skipped: no scripts/section-refs.py in this instance")
        return
    out = []
    for f in tree.live_md:
        if MADE_UP.search(f):
            continue
        text = read(tree.repo, f)
        if "§" not in text:
            continue
        feed = "".join(f"{n}:{line}\n" for n, line in prose_lines(text) if "§" in line)
        try:
            res = subprocess.run([sys.executable, script, tree.repo, f], input=feed,
                                 capture_output=True, text=True, timeout=60).stdout
        except (subprocess.TimeoutExpired, OSError):
            continue
        out += [f"{f}:{line}" for line in res.splitlines() if line.strip()]
    head("§ references that name no heading of the file they follow", len(out))
    listing(out)


def binaries(tree, args):
    rows, by_area, total = [], collections.Counter(), 0
    for f in tree.files:
        ext = f.rsplit(".", 1)[-1].lower() if "." in os.path.basename(f) else ""
        if ext in BINARY:
            try:
                size = os.path.getsize(os.path.join(tree.repo, f))
            except OSError:
                continue
            rows.append((size, f))
            total += size
            by_area[f.split("/", 1)[0] if "/" in f else "."] += 1
    head(f"tracked binary files ({total / 1048576:.1f} MB)", len(rows))
    for area, n in by_area.most_common(8):
        print(f"  {n:5d}  {area}/")
    listing([f"{s / 1024:8.0f} KB  {f}" for s, f in sorted(rows, reverse=True)], 15)
    big = []
    for f in tree.files:
        if f.startswith("workspaces/"):
            continue
        try:
            size = os.path.getsize(os.path.join(tree.repo, f))
        except OSError:
            continue
        if size > 300 * 1024:
            big.append((size, f))
    head("tracked files over 300 KB outside workspaces/", len(big))
    listing([f"{s / 1024:8.0f} KB  {f}" for s, f in sorted(big, reverse=True)], 15)


def ws_links(tree, args):
    per = collections.Counter()
    for f in tree.live_md:
        for n, line in prose_lines(read(tree.repo, f)):
            for target in LINK.findall(line):
                if re.search(r"(^|/)workspaces/\d{4}/", target):
                    per[f] += 1
    head("Markdown links from outside workspaces/ into a dated workspace", sum(per.values()))
    listing([f"{n:4d}  {f}" for f, n in per.most_common()], 20)


def machine(tree, args):
    per = collections.Counter()
    for f in tree.files:
        if PAST.search(f) or MADE_UP.search(f) or re.search(r"(^|/)hosts/", f):
            continue
        if not f.endswith((".md", ".sh", ".py", ".json", ".toml", ".yml", ".yaml", ".txt", ".zsh")):
            continue
        for m in HOME.finditer(read(tree.repo, f)):
            if m.group(2) not in NOBODY:
                per[f] += 1
    head("a machine's home path outside a host scope", sum(per.values()))
    listing([f"{n:4d}  {f}" for f, n in per.most_common()], 20)


def env(tree, args):
    out = []
    for f in tree.live_md:
        if not (f.endswith("SKILL.md") or re.search(r"(^|/)(tools|skills)/", f)):
            continue
        for n, line in enumerate(read(tree.repo, f).splitlines(), 1):
            if ".env" in line and ENV_READ.search(line):
                out.append(f"{f}:{n}  {line.strip()[:100]}")
    head("skill and tool docs that read a value out of an .env file in a command", len(out))
    listing(out)


def frontmatter(text):
    m = re.match(r"---\s*\n(.*?)\n---\s*(\n|$)", text, re.S)
    return m.group(1) if m else None


def skills(tree, args):
    today = datetime.date.today()
    dirs = sorted(os.path.dirname(f) for f in tree.files if os.path.basename(f) == "SKILL.md"
                  and not PAST.search(f) and not MADE_UP.search(f))
    named, idle = [], []
    for d in dirs:
        fm = frontmatter(read(tree.repo, os.path.join(d, "SKILL.md"))) or ""
        m = re.search(r"^name:\s*[\"']?([^\"'\n]+?)[\"']?\s*$", fm, re.M)
        if m and m.group(1) != os.path.basename(d):
            named.append(f"{d}/SKILL.md  name: {m.group(1)}")
        last = git(tree.repo, "log", "-1", "--format=%cs", "--", d).strip()
        if last:
            days = (today - datetime.date.fromisoformat(last)).days
            if days > 180:
                idle.append((last, d))
    head("skills whose frontmatter name differs from their directory", len(named))
    listing(named)
    head(f"skills with no commit for 180 days, of {len(dirs)} (oldest first; age is not disuse)", len(idle))
    listing([f"{last}  {d}" for last, d in sorted(idle)])
    metas = [f for f in tree.files if CASE_META.search(f)]
    covered = "\n".join(read(tree.repo, f) for f in metas)
    bare = []
    for reg in [f for f in tree.files if os.path.basename(f) == "skills.json"]:
        try:
            entries = json.loads(read(tree.repo, reg)).get("skills", [])
        except (ValueError, AttributeError):
            continue
        scope = os.path.dirname(reg)
        for e in entries:
            if not isinstance(e, dict) or e.get("tier") != "always" or e.get("from") or e.get("source"):
                continue
            d = os.path.join(scope, "skills", str(e.get("name")))
            if os.path.join(d, "SKILL.md") not in tree.set:
                continue
            beside = any(f.startswith(d + "/tests/behavior/") for f in metas)
            if not beside and f"{d}/SKILL.md" not in covered and f"{d}/" not in covered:
                bare.append(d)
    head("always-tier skills with no behavior case beside them or covering them", len(bare))
    listing(bare)


def covers(tree, args):
    out = []
    for f in tree.files:
        if CASE_META.search(f):
            try:
                cov = json.loads(read(tree.repo, f)).get("covers") or []
            except (ValueError, AttributeError):
                continue
            for c in cov if isinstance(cov, list) else []:
                if isinstance(c, str) and not PLACEHOLDER.search(c) and not tree.holds(c):
                    out.append(f"{f}  covers {c}")
        elif HARNESS.search(f):
            for line in read(tree.repo, f).splitlines()[:5]:
                m = re.match(r"#\s*covers:\s*(\S+)", line)
                if m:
                    c = m.group(1).rstrip(",;:")
                    if "/" in c and not PLACEHOLDER.search(c) and not tree.holds(c) \
                            and not tree.holds(os.path.join(os.path.dirname(f), c)):
                        out.append(f"{f}  covers {c}")
    head("paths a test says it covers that the tree does not hold", len(out))
    listing(out)


def tests(tree, args):
    cands = [f for f in tree.files if TEST_FILE.search(f) and not PAST.search(f)
             and "/fixtures/" not in f"/{f}"]
    callers = [f for f in tree.files if f.endswith((".sh", ".py", ".json", ".yml", ".yaml", ".toml", ".mjs"))
               and not PAST.search(f)]
    texts = {f: read(tree.repo, f) for f in callers}
    out = []
    for f in cands:
        if HARNESS.search(f):
            continue
        base = os.path.basename(f)
        if not any(base in t for g, t in texts.items() if g != f):
            out.append(f)
    head("test files outside a tests/unit/ directory that no script, registry or workflow names", len(out))
    listing(out)


def retired(tree, args):
    base = args.since
    if not base:
        base = git(tree.repo, "rev-list", "-1", "--before=90 days ago", "HEAD").strip()
    if not base or not git(tree.repo, "rev-parse", "--verify", "-q", base + "^{commit}").strip():
        head("deleted or renamed since")
        print(f"  skipped: no commit to count from ({args.since or 'the history is younger than 90 days'})")
        return
    when = git(tree.repo, "log", "-1", "--format=%cs", base).strip()
    rows = [l.split("\t") for l in git(tree.repo, "diff", "--diff-filter=DR", "--name-status", "-M",
                                       f"{base}...HEAD").splitlines() if l.strip()]
    gone = [r[1] for r in rows if len(r) > 1 and not r[1].startswith(("workspaces/", "tmp/"))]
    head(f"paths deleted or renamed since {base[:10]} ({when}), outside workspaces/", len(gone))
    by = collections.Counter(os.path.dirname(p) or "." for p in gone)
    listing([f"{n:4d}  {d}/" for d, n in by.most_common()], 25)
    script = os.path.join(tree.repo, "scripts", "dangling-names.py")
    if not os.path.isfile(script):
        print("  skipped: no scripts/dangling-names.py in this instance, so mentions of them are not listed")
        return
    try:
        res = subprocess.run([sys.executable, script, tree.repo, base], capture_output=True,
                             text=True, timeout=300).stdout.splitlines()
    except (subprocess.TimeoutExpired, OSError):
        res = []
    head("lines that still name one of them", len(res))
    listing(res)


def local(tree, args):
    repo = tree.repo
    default = git(repo, "rev-parse", "--abbrev-ref", "origin/HEAD").strip().replace("origin/", "")
    if not default:
        for cand in ("trunk", "main", "master"):
            if git(repo, "rev-parse", "--verify", "-q", cand).strip():
                default = cand
                break
    merged = {b.strip().lstrip("*+ ") for b in git(repo, "branch", "--merged", default).splitlines()} if default else set()
    today = datetime.date.today()
    rows, cur = [], {}
    for line in git(repo, "worktree", "list", "--porcelain").splitlines() + [""]:
        if line.startswith("worktree "):
            cur = {"path": line[9:]}
        elif line.startswith("branch "):
            cur["branch"] = line[7:].replace("refs/heads/", "")
        elif not line and cur:
            rows.append(cur)
            cur = {}
    out = []
    for w in rows[1:]:
        last = git(w["path"], "log", "-1", "--format=%cs").strip()
        dirty = bool(git(w["path"], "status", "--porcelain", timeout=30).strip())
        days = (today - datetime.date.fromisoformat(last)).days if last else -1
        tags = [t for t in ("merged" if w.get("branch") in merged else "", "dirty" if dirty else "") if t]
        out.append((days, f"{last or '?':10}  {days:4d} d  {','.join(tags) or '-':12}  {os.path.basename(w['path'])}"))
    head("worktrees besides the main checkout (oldest first; a squash-merged branch does not read as merged)", len(out))
    listing([r for _, r in sorted(out, reverse=True)], 30)
    cl = clones(tree)
    head("clones under src/ by last commit (a clone older than a page is no evidence against it)", len(cl))
    dated = sorted((git(os.path.join(repo, "src", c), "log", "-1", "--format=%cs").strip() or "?", c) for c in cl)
    listing([f"{d}  src/{c}" for d, c in dated], 30)
    head("scratch and clone size")
    for d in ("tmp", "src"):
        p = os.path.join(repo, d)
        if not os.path.isdir(p):
            print(f"  {d}/: none")
            continue
        try:
            kb = subprocess.run(["du", "-sk", os.path.realpath(p)], capture_output=True, text=True,
                                timeout=60).stdout.split()[0]
            print(f"  {d}/: {int(kb) / 1048576:.1f} GB")
        except (subprocess.TimeoutExpired, OSError, IndexError, ValueError):
            print(f"  {d}/: not measured within a minute")


SECTIONS = collections.OrderedDict([
    ("paths", paths), ("sections", sections), ("binaries", binaries), ("ws-links", ws_links),
    ("machine", machine), ("env", env), ("skills", skills), ("covers", covers), ("tests", tests),
    ("retired", retired), ("local", local)])


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--since")
    ap.add_argument("--only")
    ap.add_argument("repo", nargs="?", default=".")
    args = ap.parse_args()
    repo = git(os.path.abspath(args.repo), "rev-parse", "--show-toplevel").strip()
    if not repo:
        print(f"backlog: not a repository: {args.repo}", file=sys.stderr)
        sys.exit(2)
    want = [s.strip() for s in args.only.split(",")] if args.only else list(SECTIONS)
    unknown = [s for s in want if s not in SECTIONS]
    if unknown:
        print(f"backlog: no section {', '.join(unknown)} (sections: {', '.join(SECTIONS)})", file=sys.stderr)
        sys.exit(2)
    tree = Tree(repo)
    for name in want:
        SECTIONS[name](tree, args)


if __name__ == "__main__":
    main()
