#!/usr/bin/env bash
# mechanical.sh — the part of the exobrain audit that needs no model: what the existing
# checks say, what stands in the tree that no check refuses, and the counts the reading
# pass starts from. Prints a plain report; exits 0.
#
#   skills/exobrain-audit/scripts/mechanical.sh [--since <ref>] [--units] [<repo>]
#
# <repo> defaults to the checkout this script sits in. --since names the commit the last
# audit ended at: what was deleted or renamed after it is listed with the lines that
# still name it (default: the last commit older than 90 days). --units also runs the
# unit suite, which takes minutes.
#
# It reads the repository only, except two sections: the one on this machine's
# worktrees, clones and scratch, and the last, which lists open pull requests through
# `gh`, run inside the checkout so it reaches the origin's forge; that section is
# skipped with a note when the checkout has no origin, `gh` is not installed, or the
# forge does not answer. A check the instance does not have is skipped with a note.
# Nothing is written: the healthcheck runs with its scratch pruning off.
set -uo pipefail

SINCE=""; UNITS=0; ARG=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --since) SINCE="${2:-}"; shift ;;
        --units) UNITS=1 ;;
        *)       ARG="$1" ;;
    esac
    shift
done
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="${ARG:-$(git -C "$HERE" rev-parse --show-toplevel 2>/dev/null)}"
[[ -n "$REPO" ]] && cd "$REPO" 2>/dev/null || { echo "mechanical: not a repository: ${ARG:-$HERE}" >&2; exit 2; }
section() { printf '\n== %s ==\n' "$1"; }
have()    { [[ -f "$1" ]] || { echo "skipped: no $1 in this instance"; return 1; }; }

section "validator"
have scripts/validate-exobrain.sh && bash scripts/validate-exobrain.sh 2>&1 | tail -n 12

section "skills"
have scripts/skills-validate.sh && bash scripts/skills-validate.sh 2>&1 | tail -n 12

section "healthcheck"
have scripts/exobrain-healthcheck.sh && EXOBRAIN_SCRATCH_PRUNE=0 bash scripts/exobrain-healthcheck.sh 2>&1 | tail -n 15

section "unit suite"
if (( UNITS )); then
    have skills/exobrain-tests/unit/run.sh && bash skills/exobrain-tests/unit/run.sh 2>&1 | tail -n 15
else
    echo "not run: pass --units"
fi

section "code the knowledge pages name (a miss lists the clones it looked in, with their dates)"
have scripts/code-refs.py && python3 scripts/code-refs.py . 2>&1 | tail -n 40

section "workspaces by status, open and idle, heaviest"
python3 - <<'PY'
import collections, datetime, os, re, subprocess
files = subprocess.run(["git", "-c", "core.quotePath=false", "ls-files", "-z", "workspaces"], capture_output=True).stdout.decode("utf-8", "replace").split("\0")
ws = collections.defaultdict(lambda: [0, 0])
for f in files:
    m = re.match(r"(workspaces/\d{4}/\d{2}/[^/]+)/", f)
    if m and os.path.isfile(f):
        ws[m.group(1)][0] += 1
        ws[m.group(1)][1] += os.path.getsize(f)
status = collections.Counter()
open_ws = []
for w in sorted(ws):
    readme = os.path.join(w, "README.md")
    s = "(no README)"
    if os.path.isfile(readme):
        head = open(readme, encoding="utf-8", errors="replace").read()
        fm = re.match(r"---\n(.*?)\n---", head, re.S)
        m = re.search(r"^status:\s*(\S+)", fm.group(1), re.M) if fm else None
        s = m.group(1) if m else ("(no status)" if fm else "(no frontmatter)")
    status[s] += 1
    if s in ("active", "paused"):
        open_ws.append(w)
print(f"{len(ws)} workspaces, {sum(v[0] for v in ws.values())} files, {sum(v[1] for v in ws.values()) / 1048576:.1f} MB")
for s, n in status.most_common():
    print(f"  {n:4d}  {s}")
today = datetime.date.today()
idle = []
for w in open_ws:
    d = subprocess.run(["git", "log", "-1", "--format=%ad", "--date=short", "--", w], capture_output=True, text=True).stdout.strip()
    if d and (today - datetime.date.fromisoformat(d)).days > 30:
        idle.append((d, w))
print(f"open and without a commit for 30 days: {len(idle)} (oldest first)")
for d, w in sorted(idle)[:15]:
    print(f"  {d}  {w}")
print("heaviest:")
for w, (n, b) in sorted(ws.items(), key=lambda kv: -kv[1][1])[:10]:
    print(f"  {b / 1048576:6.1f} MB  {n:5d} files  {w}")
PY

section "what stands in the tree that no check refuses (candidates, each read before anything is done)"
if [[ -f "$HERE/backlog.py" ]]; then
    python3 "$HERE/backlog.py" ${SINCE:+--since "$SINCE"} "$REPO" 2>&1
else
    echo "skipped: no backlog.py beside this script"
fi

section "open pull requests idle for 30 days"
if ! git remote get-url origin >/dev/null 2>&1; then
    echo "skipped: the checkout has no origin"
elif ! command -v gh >/dev/null 2>&1; then
    echo "skipped: gh is not installed"
else
    gh pr list --limit 200 --json number,author,updatedAt,isDraft,title \
        --jq '[.[] | select(.updatedAt < (now - 30*86400 | todate))] | "\(length) idle", (.[] | "  \(.updatedAt[:10])  \(.number)  \(.author.login)  \(.title[:70])")' 2>/dev/null \
        || echo "could not list pull requests (network or login)"
fi
