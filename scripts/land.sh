#!/usr/bin/env bash
# land.sh — land a completed logical change from a worktree onto the default
# branch: timeline rows → commit → merge the default branch in → validate → authoring
# review → domain conflicts → push → PR → squash-merge → update the main checkout →
# remove the worktree and branch. The gates judge the branch as it will merge: when the
# default branch moves before the merge, the land takes it in and runs them again.
# The mechanical tail of the exobrain-land skill, in one idempotent command.
#
#   scripts/land.sh [-m <message>] [--timeline <summary>] [--title <PR title>]
#                      [--author <id>] [--context <file>] [--machinery-verified]
#                      [--untested <reason>]
#                      [--conflict-settled "<id>[,<id>…]: <reason>"]… [--dry-run]
#   scripts/land.sh --detach [same options]
#   scripts/land.sh --repo <worktree> [same options]
#   scripts/land.sh --sweep [--dry-run]
#
# Run it from inside the worktree holding the change, or name the worktree with
# --repo: a worktree of a mount's checkout (scripts/mounts.sh worktree), which
# carries no scripts of its own, lands through this instance's copy — the same
# steps, with this instance's validator run on it (validate-exobrain.sh --repo)
# and the timeline author taken from this instance's .exobrain.json. When this
# instance declares mounts, every land first passes the isolation gate
# (scripts/mount-isolation.py): a deterministic scan of what the land adds — the
# commit messages and the PR description (--context) included — against the charters, and
# the authoring review then runs with the gate's audience lens. A gate finding
# blocks attended and unattended alike; so does any authoring finding while a mount
# is declared, since on an unattended land it would otherwise merge as a PR comment
# and a mount's material would stay in history.
#
# Uncommitted work is committed with -m (required only when nothing is committed yet); a branch that
# already carries commits needs no message; the PR is titled after the branch's
# first commit unless --title says otherwise. Every step checks whether it has
# already happened, so re-running after an interruption — a killed process, a
# failed pull, a merged PR whose worktree was never removed — finishes the land
# instead of failing on it.
#
# Two kinds of change are verified before they land (exobrain-land skill, step 3),
# at any scope.
#   · What a session reads unprompted — AGENTS.md, a CLAUDE.md or CODEX.md sidecar, the
#     SKILL.md of an always-tier skill, and a changed index row (an optional skill's
#     summary, a tool doc's opening sentence, a domain README's summary) — lands only
#     when a passing behavioral run recorded under the worktree's tmp/test-runs covers
#     it: the run tested the file as it reads now (whitespace and link targets aside),
#     wired its scope, for a sidecar ran that sidecar's agent, and a passing case of it
#     covers the path (a case beside it, or one whose meta.json `covers` names it). The
#     PR body lists the runs. For an index row no case can exercise, --untested
#     <reason> stands in; the reason lands in the PR body. The rest of an optional or
#     unlisted skill's SKILL.md, a tool doc, or a domain README is read on demand and
#     lands on the authoring review alone.
#   · The rest of the shared machinery — root scripts, root skills' code, the
#     registries, OpenClaw sidecars — is gated on the author's word: the script runs the
#     deterministic unit suite itself (--affected, last before the push), and lands only when --machinery-verified asserts
#     the agent-judged half (the behavior suite, and exobrain-ab where the change alters
#     behavior).
#
# Every push the land makes carries the EXOBRAIN_LAND mark, which the pre-push hook
# connect-agent.sh installs reads: a push of any path either gate judges, made from
# anywhere else, is refused there and pointed at this script. Before any gate the land
# checks that a connected agent made it (exobrain-healthcheck.sh --connection). A land
# into this instance runs the authoring review --required, so a review that did not
# answer stops it, and once everything has passed marks the PR's head commit with the
# exobrain/land status, which trunk's protection can require of every merge,
# whoever pushed (knowledge/exobrain/landing.md § The land status). A land into a
# mount keeps the mount's rules (knowledge/exobrain/mounts.md).
#
# A land into this instance that adds or changes a page of a knowledge domain then
# passes the intake gate (scripts/domain-conflicts.py): a model reads the changed lines
# against every domain, and a line that leaves the pages saying a thing two ways stops
# the land, attended or not, with each conflict printed. The agent settles it in the
# pages and records it; the read's refusal names the flag that drops a finding which
# is no conflict, and each such reason lands in the PR body. A read that did not answer
# stops the land; a machine with no agent CLI the read can call lands without it, and
# the PR says so.
#
# --detach commits in the foreground, then hands the rest of the land to a
# process in its own session and returns at once, printing where that process
# logs (<main checkout>/.git/land-logs/<branch>.log). An OpenClaw channel turn
# uses it so the person's reply never waits on the forge; a land that fails is
# retried by --sweep. Claude Code and Codex sessions land in the foreground.
#
# Before each squash-merge the land waits for the PR's required checks: it polls
# the forge while the PR reports BLOCKED or UNKNOWN, for at most
# EXOBRAIN_LAND_CHECKS_WAIT_SECONDS (default 900), then asks for the merge. BLOCKED also
# means a required review is missing, so such a PR waits out the cap and the land
# fails, naming it; re-run once the review is in.
#
# A detached or swept land is unattended: nobody is there to act on an authoring
# finding, so the review's findings are posted as a comment review on the PR for
# the curator instead of blocking. The review's deterministic proof gate (exit 2) blocks either way,
# and so does the validator. A foreground land blocks on every finding.
#
# --context <file> is the PR description, written by the change's author; every land
# that opens a PR carries one (exobrain-land skill, step 4). The file opens with a
# TL;DR, before any `## ` heading and at most TLDR_MAX_WORDS words: what changed and
# why, in plain words. The PR body is the TL;DR under its own heading, the file's
# `## ` sections, then the Gates table the script writes — what each check ran and
# found — and the behavioral runs that cover the change. A repository path the body
# names in backticks becomes a link to the file as the PR has it; the forge lists the
# commits itself. A PR already open for the branch, one opened first for a review say,
# has its description replaced by this one before the merge, and keeps its title unless
# --title is given. Write the file under the worktree's gitignored tmp/. A land without
# one is refused (exit 2), detached or not; the claim records the file, so a land the
# sweep resumes keeps it. Two lands carry none: one in a checkout with no remote,
# which opens no PR, and a worktree the sweep finds unclaimed — nobody is left to
# write one, and its PR says so. --dry-run prints the body.
#
# --sweep runs against the repo this script lives in (any checkout of it) and
# lands every pending worktree: one a run of this script already claimed (its
# `land-requested` marker survives a kill), or one that is clean, ahead of the
# default branch, and quiet for at least EXOBRAIN_LAND_QUIET_MINUTES (default 60) — so
# a session still committing to its branch is left alone. A claim made by a foreground
# land waits out the same quiet period: its session is there to fix what stopped it. A
# dirty worktree is never touched, claimed or not, and neither is one the verification gate would refuse (a gated path
# no passing run covers and no claimed --untested reason stands in for, or a machinery
# diff whose claim carries no --machinery-verified): both wait for a person or an agent, so neither fails the
# sweep. One that has waited EXOBRAIN_LAND_STALE_DAYS (default 2) is reported
# as stale and does fail it, so a scheduled sweep's alert names it — finish and
# land it, or remove it.
#
# Exit: 0 landed (or nothing to land) · 1 a step failed or the sweep found a stale
# worktree (the branch keeps whatever progress was made; re-run to resume) ·
# 2 usage · 3 the verification gate (the message says how to clear it).
#
# Lands serialize on a lock in the main checkout's .git, so two of them — a
# background land and the sweep, say — never race on the main checkout's pull or worktree
# table. Environment: EXOBRAIN_SKIP_AUTHORING_REVIEW=1 makes the review exit 3 on a
# land into this instance (it runs --required there), so it stops that land; EXOBRAIN_LAND_QUIET_MINUTES sets the sweep's quiet period,
# EXOBRAIN_LAND_STALE_DAYS its stale threshold, and EXOBRAIN_LAND_CHECKS_WAIT_SECONDS the
# wait for required checks; EXOBRAIN_AUTHOR names the timeline
# author (else .exobrain.json's person, else git user.name).

set -uo pipefail

# A scheduled run starts with a minimal PATH.
PATH="$PATH:/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin"
# The pre-push hook connect-agent.sh installs lets a gated change through only from here.
# COMPAT 0001 (remove after 2027-03-13) — the mark keeps its old value, the only one a hook installed before the rename accepts. The hook reads `land` as well: send that once this date has passed.
export EXOBRAIN_LAND=persist

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTANCE_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
REPO_ARG=""
MACHINERY_FLAG="--machinery-verified"
MACHINERY_VERIFIED="${MACHINERY_VERIFIED:-0}"
UNTESTED_FLAG="--untested"
UNTESTED_REASON="${UNTESTED_REASON:-}"
CONFLICT_FLAG="--conflict-settled"
CONFLICT_SETTLED="${CONFLICT_SETTLED:-}"
UNIT_SUITE="skills/exobrain-tests/unit/run.sh"
# TLDR_MAX_WORDS caps the lead of the PR description; BODY_MAX_CHARS keeps the body
# under the forge's 65,536-character limit. FINDINGS_HEADING opens the review an
# unattended land posts, which is how findings-pending.sh finds it.
TLDR_MAX_WORDS=80
BODY_MAX_CHARS=65000
FINDINGS_HEADING="## Authoring review (unattended land, not blocking)"
LOCK_STALE_MINUTES=30
LOCK_WAIT_SECONDS="${EXOBRAIN_LAND_LOCK_WAIT_SECONDS:-600}"
# COMPAT 0001 (remove after 2027-03-13) — a knob set under its old PERSIST_* name is read under the new one.
for _knob in QUIET_MINUTES STALE_DAYS CHECKS_WAIT_SECONDS; do
    _old="PERSIST_$_knob"; _new="EXOBRAIN_LAND_$_knob"
    [[ -z "${!_new:-}" && -n "${!_old:-}" ]] && printf -v "$_new" '%s' "${!_old}"
done
CHECKS_WAIT_SECONDS="${EXOBRAIN_LAND_CHECKS_WAIT_SECONDS:-900}"
CHECKS_POLL_SECONDS=15
# The commit status trunk's protection can require (knowledge/exobrain/landing.md
# § The land status). Only this script posts it.
LAND_STATUS_CONTEXT="exobrain/land"
LAND_STATUS_DESCRIPTION="Landed through scripts/land.sh: connected agent, validator, authoring review, verification"

log()  { echo "land: $*"; }
warn() { echo "land: $*" >&2; }
die()  { echo "land: $1" >&2; exit "${2:-1}"; }

[[ -f "$SCRIPT_DIR/changed-paths.sh" ]] || die "missing $SCRIPT_DIR/changed-paths.sh — every path-scoped gate reads it"
[[ -f "$SCRIPT_DIR/skills-registry.sh" ]] || die "missing $SCRIPT_DIR/skills-registry.sh — the verification gate reads skill tiers and index rows through it"
# shellcheck source=skills-registry.sh
source "$SCRIPT_DIR/skills-registry.sh"

usage() { awk 'NR > 1 && !/^#/ { exit } NR > 1' "$0" | sed 's/^# \{0,1\}//'; }

# ---------------------------------------------------------------------------
# Repo geometry
# ---------------------------------------------------------------------------

# main_root <any path inside the repo> — the main checkout's working directory.
main_root() {
    local common
    common="$(git -C "$1" rev-parse --git-common-dir 2>/dev/null)" || return 1
    [[ "$common" = /* ]] || common="$(cd "$1" && cd "$common" && pwd)"
    (cd "$common/.." && pwd)
}

# default_branch <main root> — origin's default branch, else main/trunk/master.
default_branch() {
    local ref cand
    if ref="$(git -C "$1" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"; then
        echo "${ref#origin/}"; return 0
    fi
    for cand in main trunk master; do
        if git -C "$1" rev-parse --verify --quiet "refs/remotes/origin/$cand" >/dev/null \
           || git -C "$1" rev-parse --verify --quiet "refs/heads/$cand" >/dev/null; then
            echo "$cand"; return 0
        fi
    done
    return 1
}

has_remote() { git -C "$1" remote get-url origin >/dev/null 2>&1; }

# forge_slug <main root> — origin's <owner>/<repo>, from an https or ssh URL.
forge_slug() {
    local url; url="$(git -C "$1" remote get-url origin 2>/dev/null)" || return 1
    url="${url%.git}"; url="${url%/}"; url="${url//://}"
    printf '%s/%s\n' "$(basename "$(dirname "$url")")" "$(basename "$url")"
}

# post_land_status <worktree> <main root> — mark the branch's head commit with the
# LAND_STATUS_CONTEXT status: it says the change came through this script, every gate
# passed, from a connected agent. A commit pushed after it carries none, so the status
# always names what the gates saw.
post_land_status() {
    local sha slug
    sha="$(git -C "$1" rev-parse HEAD)" || die "cannot read the branch head"
    slug="$(forge_slug "$2")" || die "cannot read origin's owner and repository"
    log "marking $sha with the $LAND_STATUS_CONTEXT status"
    post_status "$1" "$slug" "$sha" "$LAND_STATUS_CONTEXT"
    # COMPAT 0001 (remove after 2027-03-13) — the status goes up under its old name too, which a branch protection set up before the rename still requires.
    post_status "$1" "$slug" "$sha" "exobrain/persist"
}
# post_status <worktree> <owner/repo> <sha> <context>
post_status() {
    (cd "$1" && gh api -X POST "repos/$2/statuses/$3" \
        -f state=success -f context="$4" -f description="$LAND_STATUS_DESCRIPTION" >/dev/null) \
        || die "posting the $4 status failed — re-run to retry"
}

# base_ref <main root> <default branch> — what the change is measured against:
# origin's default branch when there is a remote, the local one otherwise.
base_ref() {
    if has_remote "$1" && git -C "$1" rev-parse --verify --quiet "refs/remotes/origin/$2" >/dev/null; then
        echo "origin/$2"
    else
        echo "$2"
    fi
}

# ---------------------------------------------------------------------------
# Lock — one land at a time per repo
# ---------------------------------------------------------------------------

LOCK_DIR=""; OLD_LOCK_DIR=""
# lock_is_stale <dir> — nobody holds the lock: the process its owner file names is gone, or
# is something else that got the number since. A running land keeps its lock however long it
# takes. Without a readable owner, age decides.
lock_is_stale() {
    local pid=""
    read -r pid _ 2>/dev/null < "$1/owner"
    if [[ "$pid" =~ ^[0-9]+$ ]]; then
        [[ "$(ps -o command= -p "$pid" 2>/dev/null)" != *land.sh* ]]; return
    fi
    [[ -n "$(find "$1" -maxdepth 0 -mmin +$LOCK_STALE_MINUTES 2>/dev/null)" ]]
}
# hold_lock <dir> — wait for the lock directory, taking over one gone stale.
hold_lock() {
    local waited=0 judged gone="$1.stale.$$"
    while ! mkdir "$1" 2>/dev/null; do
        judged="$(cat "$1/owner" 2>/dev/null)"
        if lock_is_stale "$1"; then
            # Moved aside, then compared: another waiter may have taken it over meanwhile,
            # and its lock goes back.
            if mv "$1" "$gone" 2>/dev/null; then
                if [[ "$(cat "$gone/owner" 2>/dev/null)" == "$judged" ]]; then
                    warn "taking over a stale lock ($1)"; rm -rf "$gone"; continue
                fi
                mv "$gone" "$1" 2>/dev/null
            fi
        fi
        (( waited >= LOCK_WAIT_SECONDS )) && die "another land has held the lock for ${waited}s ($1)"
        sleep 5; waited=$((waited + 5))
    done
    echo "$$ $(date +%s)" > "$1/owner"
}
take_lock() {
    local common
    [[ -z "$LOCK_DIR" ]] || return 0   # a land that runs its gates again already holds it
    common="$(git -C "$1" rev-parse --git-common-dir)"
    [[ "$common" = /* ]] || common="$1/$common"
    trap 'release_lock' EXIT
    hold_lock "$common/exobrain-land.lock"; LOCK_DIR="$common/exobrain-land.lock"
    # COMPAT 0001 (remove after 2027-03-13) — a land run by the script as it was before the rename, from a worktree branched earlier, serializes on the old name: hold that as well.
    hold_lock "$common/exobrain-persist.lock"; OLD_LOCK_DIR="$common/exobrain-persist.lock"
}
# drop_lock <dir> — remove a lock this process owns, and no other.
drop_lock() {
    [[ -n "$1" && "$(cut -d' ' -f1 "$1/owner" 2>/dev/null)" == "$$" ]] && rm -rf "$1"
    return 0
}
release_lock() {
    drop_lock "$LOCK_DIR"; LOCK_DIR=""
    # COMPAT 0001 (remove after 2027-03-13) — the old-name lock taken above.
    drop_lock "$OLD_LOCK_DIR"; OLD_LOCK_DIR=""
}

# claim_file <git dir> — the claim a land left in a worktree's git dir, if any.
claim_file() {
    if [[ -f "$1/land-requested" ]]; then echo "$1/land-requested"
    # COMPAT 0001 (remove after 2027-03-13) — a claim written before the rename still counts.
    elif [[ -f "$1/persist-requested" ]]; then echo "$1/persist-requested"
    fi
}

# ---------------------------------------------------------------------------
# Land one worktree
# ---------------------------------------------------------------------------

DRY_RUN=0; PR_TITLE=""; UNATTENDED=0; REVIEW_NOTE=""; CONTEXT_FILE=""; CONTEXT_LEAD=""; CONTEXT_NOTE=""; VERIFY_NOTE=""
# GATES_NOTE collects one table row per check the land ran, for the PR body's Gates
# table; GATES_DETAILS the lists too long for a cell, folded under it. ORPHAN_LAND is
# set by the sweep for a worktree no land claimed: no description exists for it.
GATES_NOTE=""; GATES_DETAILS=""; ORPHAN_LAND=0
# gate_line <passed|findings|asserted|skipped> <gate> <result> — one row of the Gates table.
gate_line() {
    local mark
    case "$1" in passed) mark="✅" ;; findings) mark="⚠️" ;; asserted) mark="☑️" ;; *) mark="➖" ;; esac
    GATES_NOTE="${GATES_NOTE:+$GATES_NOTE$'\n'}| $mark | $2 | ${3//|/\\|} |"
}
# gate_details <summary> <items, one per line> — a folded list under the Gates table.
gate_details() {
    local items; items="$(sed '/^$/d; s/^/- `/; s/$/`/' <<< "$2")"
    GATES_DETAILS="${GATES_DETAILS:+$GATES_DETAILS$'\n\n'}<details><summary>$1</summary>"$'\n\n'"$items"$'\n\n'"</details>"
}

# forge_web <main root> — the origin's web address (https://host/owner/repo), from an
# https, ssh:// or scp-style remote; empty when there is none or it is a local path.
forge_web() {
    local url; url="$(git -C "$1" config --get remote.origin.url 2>/dev/null)" || return 0
    url="${url%.git}"
    case "$url" in
        https://*|http://*) url="${url#*://}"; url="https://${url#*@}" ;;
        ssh://*)            url="${url#ssh://}"; url="${url#*@}"; url="https://${url%%[:/]*}/${url#*/}" ;;
        /*|.*)              return 0 ;;
        *@*:*)              url="${url#*@}"; url="https://${url%%:*}/${url#*:}" ;;
        *)                  return 0 ;;
    esac
    echo "$url"
}

# link_paths <worktree> <web> <sha> — on stdin a PR body; on stdout the same body with
# every `path` naming a file or directory of the worktree turned into a permalink at
# <sha>. Fenced code, a path already a link's text, and anything not in the worktree
# are left as they are.
link_paths() { python3 -I -c "$(link_paths_prog)" "$1" "$2" "$3"; }
# The program is emitted by a function, not a heredoc inside $(): bash 3.2 miscounts
# apostrophes there.
link_paths_prog() {
    cat <<'LINKEOF'
import os, re, sys
wt, web, sha = sys.argv[1:]
pat = re.compile(r'(?<!\[)`([^`\s<>*]+)`(?!\])')
def link(m):
    tok = m.group(1).rstrip('/')
    if tok.startswith('./'):
        tok = tok[2:]
    if not tok or tok.startswith(('/', '-', '~')) or '..' in tok.split('/'):
        return m.group(0)
    full = os.path.join(wt, tok)
    if os.path.isfile(full):
        kind = 'blob'
    elif os.path.isdir(full):
        kind = 'tree'
    else:
        return m.group(0)
    return f"[{m.group(0)}]({web}/{kind}/{sha}/{tok})"
fenced = False
out = []
for line in sys.stdin.read().split('\n'):
    if line.lstrip().startswith('```'):
        fenced = not fenced
        out.append(line)
        continue
    out.append(line if fenced else pat.sub(link, line))
sys.stdout.write('\n'.join(out))
LINKEOF
}

# context_lead <file> — the TL;DR: the lines before the first `## ` heading, a leading
# `# ` title dropped; a "TL;DR" heading or label the author wrote is dropped too, since
# the body supplies its own. context_sections <file> — the first other `## ` heading on.
context_lead() {
    awk '/^#+[^A-Za-z]*TL;DR/ && !seen {seen=1; next}
         /^## /{exit} NR==1 && /^# /{next} {print}' "$1" \
        | sed -E -e 's/[[:space:]]*$//' -e '1,/./s/^(\*\*)?TL;DR:?(\*\*)?:?[[:space:]]*//' | cat -s | sed -e '/./,$!d'
}
context_sections() { awk 'f||(/^## / && !/^##[^A-Za-z]*TL;DR/){f=1; print}' "$1"; }

# context_refusal <file> — why the file cannot carry the PR, empty when it can.
context_refusal() {
    local f="$1" why="" words
    if [[ -z "$f" ]]; then why="no --context file was passed"
    elif [[ ! -s "$f" ]]; then why="the --context file is empty or missing: $f"
    elif [[ -z "$(context_lead "$f" | tr -d '[:space:]')" ]]; then why="the context file has no TL;DR before its first \`## \` heading: $f"
    elif words="$(context_lead "$f" | wc -w | tr -d ' ')"; (( words > TLDR_MAX_WORDS )); then why="the TL;DR runs $words words, over $TLDR_MAX_WORDS — keep it to two or three plain sentences and move the detail into a \`## \` section: $f"
    elif [[ -z "$(context_sections "$f")" ]]; then why="the context file has no \`## \` section after its TL;DR: $f"
    else return 0; fi
    echo "land: $why"
    echo "land: a land that opens a PR carries its description: write tmp/<name>.md in the worktree — a TL;DR of at most $TLDR_MAX_WORDS words first, then \`## \` sections holding what the exobrain-land skill's step 4 lists — and re-run with --context <that path>"
}
# needs_description <main root> — whether this land must carry one: it opens a PR, and
# somebody is there to write it.
needs_description() { (( ! ORPHAN_LAND )) && has_remote "$1"; }
run() { if (( DRY_RUN )); then log "would: $*"; else "$@"; fi; }

# author_id <main root> — who a timeline row is attributed to: EXOBRAIN_AUTHOR, else
# the person in this instance's .exobrain.json, else the landed repository's own
# (a mount has none), else git's user.name.
author_id() {
    if [[ -n "${EXOBRAIN_AUTHOR:-}" ]]; then echo "$EXOBRAIN_AUTHOR"; return; fi
    local from_cfg="" cfg
    for cfg in "$INSTANCE_ROOT/.exobrain.json" "$1/.exobrain.json"; do
        if [[ -f "$cfg" ]] && command -v jq >/dev/null 2>&1; then
            from_cfg="$(jq -r '.person // ""' "$cfg" 2>/dev/null)"
        fi
        if [[ -n "$from_cfg" ]]; then echo "$from_cfg"; return; fi
    done
    git -C "$1" config user.name 2>/dev/null || echo "unknown"
}

# ---------------------------------------------------------------------------
# Verification gate
# ---------------------------------------------------------------------------

# What a session reads unprompted, verified by a behavioral run that covers it. A
# "rule" auto-loads whole: every AGENTS.md and Claude or Codex sidecar (SPEC_RE), and
# the SKILL.md of a skill some skills.json gives the always tier. A "row" auto-loads
# only as its index row, so the file is gated when that row changed: an optional
# skill's SKILL.md (SKILL_RE), a scope's tool doc (TOOLDOC_RE), a domain README
# (DOMAIN_README_RE), each row as index_row (skills-registry.sh) renders it. The rest
# of those files is read on demand and lands on the authoring review alone.
SPEC_RE='(^|/)(AGENTS|CLAUDE|CODEX)(\.[^/]*)?\.md$'
SKILL_RE='(^|/)SKILL\.md$'
TOOLDOC_RE='(^|/)tools/[^/]+\.md$'
DOMAIN_README_RE='^knowledge/[^/]+/README\.md$'
# The rest of the machinery that shapes agents, verified on the author's word: root
# scripts, root skills' code, the registries at any scope (skills, scopes, mount
# charters, scheduled jobs), Claude's committed settings, and OpenClaw sidecars at any
# scope (no behavioral harness runs OpenClaw).
MACHINERY_RE='^(scripts/|skills/|scopes(\.schema)?\.json$|skills\.schema\.json$|mounts(\.schema)?\.json$|models(\.schema)?\.json$|\.claude/settings\.json$)|(^|/)(skills|crons|software)\.json$|(^|/)OPENCLAW(\.[^/]*)?\.md$'

# changed_paths <worktree> <base> [-- <pathspec>...] — paths changed on the branch,
# committed or not, one per line, read through the shared helper so a non-ASCII name
# arrives verbatim rather than quoted.
changed_paths() {
    local p
    while IFS= read -r -d '' p; do printf '%s\n' "$p"; done < <(bash "$SCRIPT_DIR/changed-paths.sh" "$@")
}

# proof_paths <worktree> <base> — the changed paths the verification gate judges. In
# a worktree of another repository (a mount), a path the land removes is left out: no
# run can cover a spec that is gone, and this instance never loaded it.
proof_paths() {
    local p
    if [[ "$(main_root "$1" 2>/dev/null)" == "$(main_root "$INSTANCE_ROOT" 2>/dev/null)" ]]; then
        changed_paths "$1" "$2"; return
    fi
    changed_paths "$1" "$2" | while IFS= read -r p; do
        if [[ -e "$1/$p" || -L "$1/$p" ]]; then echo "$p"; fi
    done
}

machinery_paths() { proof_paths "$1" "$2" | grep -E "$MACHINERY_RE" | grep -vE "$SPEC_RE|$SKILL_RE" || true; }

# gated_text <file> <kind> <path> — the text of <path> (read from <file>) the gate
# compares: all of it for a rule, its index row for a row. An absent file reads empty.
gated_text() {
    [[ -f "$1" ]] || return 0
    if [[ "$2" == rule ]]; then cat "$1"; return 0; fi
    case "$3" in
        *SKILL.md)   index_row skill "$1" ;;
        knowledge/*) index_row domain "$1" ;;
        *)           index_row tool "$1" ;;
    esac
}

# text_hash <worktree> <rev> <path> <kind> — rule_text_hash of the path's gated text at
# <rev> (a commit or tree), or in the worktree as it stands, uncommitted edits
# included, when <rev> is empty. Whitespace and link targets do not count.
text_hash() {
    local wt="$1" rev="$2" p="$3" kind="$4" f
    if [[ -z "$rev" ]]; then gated_text "$wt/$p" "$kind" "$p" | rule_text_hash; return; fi
    f="$(mktemp)"
    git -C "$wt" cat-file -p "$rev:$p" > "$f" 2>/dev/null || : > "$f"
    gated_text "$f" "$kind" "$p" | rule_text_hash
    rm -f "$f"
}

# gate_kind <worktree> <merge base> <path> — "rule", "row", or nothing for a path the
# gate leaves to the authoring review.
gate_kind() {
    local wt="$1" mb="$2" p="$3" tiers owner
    if [[ "$p" =~ $SPEC_RE ]]; then echo rule; return 0; fi
    if [[ "$p" =~ $SKILL_RE ]]; then
        # Without jq no tier can be read: judge the skill as auto-loaded.
        command -v jq >/dev/null || { echo rule; return 0; }
        tiers="$(skill_tiers "$wt" "$p")"
        if grep -qx always <<< "$tiers"; then echo rule; return 0; fi
        grep -qx optional <<< "$tiers" || return 0
    elif [[ "$p" =~ $TOOLDOC_RE ]]; then
        case "${p##*/}" in README.md|example-tool.md) return 0 ;; esac
        owner="${p%tools/*}"; owner="${owner%/}"
        [[ -z "$owner" || -f "$wt/$owner/AGENTS.md" ]] || return 0
    elif [[ ! "$p" =~ $DOMAIN_README_RE ]]; then
        return 0
    fi
    [[ "$(text_hash "$wt" "$mb" "$p" row)" == "$(text_hash "$wt" "" "$p" row)" ]] || echo row
}

# gated_paths <worktree> <base> — the changed paths a behavioral run must cover, one
# "<kind><TAB><path>" line each.
gated_paths() {
    local wt="$1" base="$2" mb p kind
    mb="$(git -C "$wt" merge-base "$base" HEAD 2>/dev/null)" || mb="$base"
    while IFS= read -r p; do
        [[ -n "$p" ]] || continue
        kind="$(gate_kind "$wt" "$mb" "$p")"
        [[ -z "$kind" ]] || printf '%s\t%s\n' "$kind" "$p"
    done < <(proof_paths "$wt" "$base")
}

# qualifying_runs <worktree> — the behavioral runs under the worktree's tmp/test-runs
# that can vouch for a path, one "<run dir>|<tree>|<agents>|<scopes>" line each
# (comma-separated lists): every case the run ran met its threshold with no harness
# error, and at least one passing case drove an agent and is not the smoke check.
qualifying_runs() {
    local wt="$1" s tested
    command -v jq >/dev/null || return 0
    for s in "$wt"/tmp/test-runs/*/summary.json; do
        [[ -f "$s" ]] || continue
        tested="$(jq -r 'select(.all_met == true and .harness_error == false
                    and any(.cases[]; .verdict == "PASS" and .profile != "static" and (.name | endswith("/smoke") | not)))
                  | .tree // empty' "$s" 2>/dev/null)"
        [[ -n "$tested" ]] || continue
        printf '%s|%s|%s|%s\n' "$(dirname "$s")" "$tested" "$(jq -r '.agents | join(",")' "$s")" "$(jq -r '.scopes | join(",")' "$s")"
    done
}

# run_covers <summary.json> <path> — a passing, agent-driven case of the run covers
# <path>: one of the case's `covers` globs matches it (the runner records the specs
# beside the case, plus what its meta.json `covers` names).
run_covers() {
    local g
    while IFS= read -r g; do
        [[ -n "$g" ]] || continue
        # shellcheck disable=SC2053
        [[ "$2" == $g ]] && return 0
    done < <(jq -r '.cases[] | select(.verdict == "PASS" and .profile != "static" and (.name | endswith("/smoke") | not)) | (.covers // [])[]' "$1" 2>/dev/null)
    return 1
}

# spec_scope <path> — the scope a gated path loads from: a SKILL.md's or a tool doc's
# is the directory holding its skills/ or tools/, any other spec's is its own
# directory; a domain README's is global; "" is the global scope.
spec_scope() {
    case "$1" in
        */skills/*/SKILL.md) echo "${1%%/skills/*}" ;;
        */tools/*.md)        echo "${1%/tools/*}" ;;
        skills/*/SKILL.md|tools/*.md|knowledge/*) echo "" ;;
        */*)                 echo "${1%/*}" ;;
        *)                   echo "" ;;
    esac
}

# spec_agent <spec> — the one agent that loads a sidecar; empty for a spec every agent loads.
spec_agent() {
    case "${1##*/}" in
        CLAUDE.md|CLAUDE.*.md) echo claude ;;
        CODEX.md|CODEX.*.md)   echo codex ;;
    esac
}

# covering_run <worktree> <kind> <path> <runs> — the first of <runs> (qualifying_runs
# lines) that covers <path>: it wired the path's scope (every run loads the global
# scope), for a sidecar ran the sidecar's agent, a passing case of it covers the path,
# and the path's gated text is the same in the tree it tested as in the worktree now.
covering_run() {
    local wt="$1" kind="$2" p="$3" runs="$4" scope need now dir tree agents scopes leaf wired
    scope="$(spec_scope "$p")"; need="$(spec_agent "$p")"
    now="$(text_hash "$wt" "" "$p" "$kind")"
    while IFS='|' read -r dir tree agents scopes; do
        [[ -n "$dir" ]] || continue
        [[ -z "$need" || ",$agents," == *",$need,"* ]] || continue
        if [[ -n "$scope" ]]; then
            wired=0
            for leaf in ${scopes//,/ }; do
                if [[ "$leaf" == "$scope" || "$leaf" == "$scope/"* ]]; then wired=1; break; fi
            done
            (( wired )) || continue
        fi
        run_covers "$dir/summary.json" "$p" || continue
        [[ "$(text_hash "$wt" "$tree" "$p" "$kind")" == "$now" ]] || continue
        echo "$dir"; return 0
    done <<< "$runs"
    return 1
}

# spec_gaps <worktree> <base> — the gated paths no qualifying run covers, one per line
# with what a covering run needs. --untested stands in for a row, never a rule.
spec_gaps() {
    local wt="$1" base="$2" gated runs kind p scope need
    gated="$(gated_paths "$wt" "$base")"
    [[ -n "$gated" ]] || return 0
    runs="$(qualifying_runs "$wt")"
    while IFS=$'\t' read -r kind p; do
        [[ -n "$p" ]] || continue
        if [[ "$kind" == row && -n "$UNTESTED_REASON" ]]; then continue; fi
        covering_run "$wt" "$kind" "$p" "$runs" >/dev/null && continue
        scope="$(spec_scope "$p")"; need="$(spec_agent "$p")"
        echo "$p$([[ "$kind" == row ]] && echo " (its index row)") — needs a passing run since its last edit${need:+ with $need}${scope:+, wired to $scope}, with a case that covers it"
    done <<< "$gated"
}

# verification_note <worktree> <base> — for the PR body, as table rows: each case of
# each run that covers a gated path, then each row --untested stands in for, with the
# reason.
verification_note() {
    local wt="$1" base="$2" gated runs kind p dir seen="|"
    gated="$(gated_paths "$wt" "$base")"
    [[ -n "$gated" ]] || return 0
    runs="$(qualifying_runs "$wt")"
    while IFS=$'\t' read -r kind p; do
        [[ -n "$p" ]] || continue
        if dir="$(covering_run "$wt" "$kind" "$p" "$runs")"; then
            [[ "$seen" != *"|$dir|"* ]] || continue
            seen="$seen$dir|"
            jq -r --arg run "${dir##*/}" '. as $r | .cases[] | "| " + (if .passes == .total then "✅" else "⚠️" end) + " | \($run) | \($r.agents | join(", ")) | \(if ($r.scopes | length) > 0 then ($r.scopes | join(", ")) else "global" end) | \(.name) | \(.passes)/\(.total) |"' "$dir/summary.json"
        elif [[ "$kind" == row && -n "$UNTESTED_REASON" ]]; then
            echo "| ➖ | not run | — | — | \`$p\`: ${UNTESTED_REASON//|/\\|} | — |"
        fi
    done <<< "$gated"
}

# gate_refusal <worktree> <base> — why the gate refuses this change, empty when it
# doesn't. What auto-loads needs covering runs; other machinery needs the author's flag
# (MACHINERY_VERIFIED).
gate_refusal() {
    local wt="$1" base="$2" gaps machinery=""
    gaps="$(spec_gaps "$wt" "$base")"
    [[ "${MACHINERY_VERIFIED:-0}" == "1" ]] || machinery="$(machinery_paths "$wt" "$base")"
    if [[ -n "$gaps" ]]; then
        echo "land: this change edits what a session reads unprompted, which lands only with a passing behavioral run that covers it (exobrain-land skill, step 3):"
        echo "$gaps" | sed 's/^/    /'
        echo "land: from this worktree run skills/exobrain-tests/behavior/run.sh --working-tree --cases <the cases this change could move> [--scope <scope>], then re-run the land. A run counts once every case it ran met its threshold, one of them agent-driven and not the smoke check, and a passing case covers the path: a case beside it (in the suite's cases/ for a root spec, in its scope's or skill's tests/behavior/ otherwise), or one whose meta.json covers names it. An edit since the run that touches only whitespace or a link target does not void it."
        if grep -q ' (its index row) — ' <<< "$gaps"; then
            echo "land: for an index row no case can exercise — never a spec or an always-tier SKILL.md — pass $UNTESTED_FLAG \"<reason>\"; the reason lands in the PR body."
        fi
    fi
    if [[ -n "$machinery" ]]; then
        echo "land: this change touches shared machinery, which must be verified before it lands (exobrain-land skill, step 3):"
        echo "$machinery" | sed 's/^/    /'
        echo "land: this script runs the unit suite ($UNIT_SUITE) itself; run the behavior suite (and exobrain-ab where the change alters behavior), then re-run with $MACHINERY_FLAG to assert that it happened"
    fi
}

# domain_conflicts <worktree> <base> <target label> — the intake gate of the knowledge
# domains (scripts/domain-conflicts.py): a conflict, or a read that did not answer,
# stops the land; what the author settled by word goes into the PR body.
domain_conflicts() {
    local wt="$1" base="$2" target="$3" script="" out rc=0 line
    local -a args=()
    if [[ "$target" != "this instance" ]]; then
        gate_line skipped "Domain conflicts" "not applicable — a land into a mount"
        return 0
    fi
    if [[ -x "$wt/scripts/domain-conflicts.py" ]]; then script="$wt/scripts/domain-conflicts.py"; fi
    if [[ -z "$script" ]] || ! command -v python3 >/dev/null; then
        gate_line skipped "Domain conflicts" "not run — this checkout has no \`scripts/domain-conflicts.py\`, or no python3"
        return 0
    fi
    if (( DRY_RUN )); then log "would: domain-conflicts.py $base"; return 0; fi
    while IFS= read -r line; do [[ -n "$line" ]] && args+=(--settled "$line"); done <<< "$CONFLICT_SETTLED"
    log "domain-conflicts.py"
    out="$("$script" "$base" --root "$wt" ${args[@]+"${args[@]}"} 2>&1)" || rc=$?
    case "$rc" in
        0)  if grep -q 'nothing to read' <<< "$out"; then
                gate_line skipped "Domain conflicts" "not required — no page of a knowledge domain changed"
            else
                gate_line passed "Domain conflicts" "\`scripts/domain-conflicts.py\`: ${out#domain-conflicts: }"
            fi ;;
        5)  warn "${out#domain-conflicts: } — the change lands without the conflict read"
            gate_line skipped "Domain conflicts" "not run — ${out#domain-conflicts: }" ;;
        1)  echo "$out"; die "the change conflicts with what the knowledge domains say — settle each conflict in the pages and record it in the domain's _meta/settled.md, amend or commit, then re-run" ;;
        3)  echo "$out"; die "the domain conflict read did not answer, and a land into $target that changes a domain's pages needs it to — re-run when it does" ;;
        *)  echo "$out"; die "the domain conflict read could not start (exit $rc) — see its message above" ;;
    esac
    [[ -z "$CONFLICT_SETTLED" ]] || gate_details "🤝 Findings of the conflict read the author settled by word ($(grep -c . <<< "$CONFLICT_SETTLED"))" "$CONFLICT_SETTLED"
}

# refuse_at_gate <worktree> <base> — exit 3 with the gate's refusal when it has one.
refuse_at_gate() {
    local refusal; refusal="$(gate_refusal "$1" "$2")"
    [[ -z "$refusal" ]] || { echo "$refusal" >&2; exit 3; }
}

# timeline_rows <worktree> <base> <summary> <author> — append one row per
# timeline-tracked workspace this change touches; a domain keeps none. Idempotent: a row
# with today's date and the same summary is not written twice. The summary is one table
# cell: its first line with text, a "|" in it escaped.
timeline_rows() {
    local wt="$1" base="$2" summary="$3" author="$4" today readme dir tl row
    summary="$(grep -m1 '[^[:space:]]' <<< "$summary" | tr -d '\r')"; summary="${summary//|/\\|}"
    today="$(date +%F)"
    row="| $today | $author | $summary |"
    while IFS= read -r readme; do
        [[ -n "$readme" ]] || continue
        dir="$(dirname "$readme")"
        local changed
        changed="$(changed_paths "$wt" "$base" -- "$dir" | grep -v "^$dir/TIMELINE.md$" | head -1)"
        [[ -n "$changed" ]] || continue
        tl="$wt/$dir/TIMELINE.md"
        if [[ -f "$tl" ]] && grep -qF -- "$row" "$tl"; then continue; fi
        log "timeline row → $dir/TIMELINE.md"
        (( DRY_RUN )) && continue
        if [[ ! -f "$tl" ]]; then
            printf '# Timeline\n\n| Date | Author | Summary |\n|------|--------|---------|\n' > "$tl"
        fi
        # Keep the table well-formed: a file whose last line isn't a newline-terminated row.
        [[ -z "$(tail -c1 "$tl")" ]] || echo >> "$tl"
        echo "$row" >> "$tl"
    done < <(cd "$wt" && grep -rl --include=README.md -E '^timeline:[[:space:]]*true' workspaces 2>/dev/null || true)
}

# pr_state <worktree> <branch> — "<number> <STATE>" for the PR carrying the branch's
# work, or empty: the branch's open PR, else the PR whose head is the branch's HEAD
# commit. A PR left by an earlier branch of the same name is neither.
pr_state() {
    local wt="$1" branch="$2" head number state oid match=""
    head="$(git -C "$wt" rev-parse HEAD 2>/dev/null)"
    while read -r number state oid; do
        [[ -n "$number" ]] || continue
        if [[ "$state" == "OPEN" ]]; then echo "$number $state"; return 0; fi
        [[ -z "$match" && -n "$head" && "$oid" == "$head" ]] && match="$number $state"
    done < <(cd "$wt" && gh pr list --head "$branch" --state all --json number,state,headRefOid --jq '.[] | "\(.number) \(.state) \(.headRefOid)"' 2>/dev/null || true)
    [[ -z "$match" ]] || echo "$match"
    return 0
}

# pr_body <worktree> <main root> — the PR description: the description file's TL;DR
# and sections, then what the script knows: the gates and the runs. The forge lists
# the commits itself.
pr_body() {
    local wt="$1" main="$2" body web
    if [[ -n "$CONTEXT_LEAD" ]]; then
        body="## 📌 TL;DR"$'\n\n'"$CONTEXT_LEAD"
        [[ -z "$CONTEXT_NOTE" ]] || body="$body"$'\n\n'"$CONTEXT_NOTE"
    else
        body="> ➖ No description: the sweep landed this worktree unclaimed, so its commits are all that describe it."
    fi
    if [[ -n "$GATES_NOTE" ]]; then
        body="$body"$'\n\n'"## 🚦 Gates"$'\n\n'"| | Gate | Result |"$'\n'"|---|---|---|"$'\n'"$GATES_NOTE"
        [[ -z "$GATES_DETAILS" ]] || body="$body"$'\n\n'"$GATES_DETAILS"
    fi
    if [[ -n "$VERIFY_NOTE" ]]; then
        body="$body"$'\n\n'"## 🧪 Behavioral verification"$'\n\n'"| | Run | Agents | Scopes | Case | Passed |"$'\n'"|---|---|---|---|---|---|"$'\n'"$VERIFY_NOTE"
    fi
    # Every repository path the body names in backticks links to the file as this
    # PR has it.
    web="$(forge_web "$main")"
    if [[ -n "$web" ]] && command -v python3 >/dev/null; then
        body="$(link_paths "$wt" "$web" "$(git -C "$wt" rev-parse HEAD)" <<< "$body")"
    fi
    if (( ${#body} > BODY_MAX_CHARS )); then
        warn "the PR body is ${#body} characters — cutting it to the forge's limit"
        body="${body:0:$((BODY_MAX_CHARS - 200))}"$'\n\n'"[cut to the forge's body limit]"
    fi
    printf '%s\n' "$body"
}

# update_pr <worktree> <main root> <number> <body> [title] — replace an open PR's
# description, and its title when one is given.
update_pr() {
    local slug fields=(-f body="$4")
    [[ -z "${5:-}" ]] || fields+=(-f title="$5")
    slug="$(forge_slug "$2")" || die "cannot read origin's owner and repository"
    (cd "$1" && gh api -X PATCH "repos/$slug/pulls/$3" "${fields[@]}" >/dev/null) \
        || die "updating the description of PR $3 failed — re-run to retry"
}

# wait_for_checks <worktree> <number> — a forge that requires status checks reports
# the PR BLOCKED until they pass, and refuses a merge asked for meanwhile. Poll while
# the state is BLOCKED or UNKNOWN (the forge has not computed it yet), for at most
# EXOBRAIN_LAND_CHECKS_WAIT_SECONDS; any other state, or a forge that reports none, goes
# straight to the merge, which speaks for itself. BLOCKED also covers a required
# review that is missing: that case waits out the cap. Returns 1 when it did.
wait_for_checks() {
    local wt="$1" number="$2" waited=0 state
    while :; do
        state="$(cd "$wt" && gh pr view "$number" --json mergeStateStatus --jq '.mergeStateStatus' 2>/dev/null)" || state=""
        case "$state" in
            BLOCKED|UNKNOWN) ;;
            *) return 0 ;;
        esac
        if (( waited >= CHECKS_WAIT_SECONDS )); then
            warn "PR $number is still $state after ${waited}s"
            return 1
        fi
        (( waited > 0 )) || log "waiting for PR $number's required checks (state: $state)"
        sleep "$CHECKS_POLL_SECONDS"; waited=$((waited + CHECKS_POLL_SECONDS))
    done
}

# post_findings_review <worktree> <number> — post REVIEW_NOTE's findings as a
# comment review on PR <number>, unless an earlier run of this land already did.
post_findings_review() {
    local posted findings
    posted="$(cd "$1" && gh pr view "$2" --json reviews --jq '.reviews[].body' 2>/dev/null)" || posted=""
    [[ "$posted" == *"$FINDINGS_HEADING"* ]] && return 0
    findings="$(sed -n '/flagged/,/^For a deeper/p' <<< "$REVIEW_NOTE" | sed -e '1d' -e '$d' | cat -s)"
    log "posting the authoring findings as a review on PR $2"
    (cd "$1" && gh pr review "$2" --comment --body "$FINDINGS_HEADING"$'\n\n'"$findings") \
        || die "posting the authoring review on PR $2 failed"
}

# sync_with_base merges the default branch into the worktree's branch before the gates
# run; base_moved says whether it has moved again since. A land that finds it moved runs
# again from the top, at most LAND_RESYNC_MAX times.
LAND_RESYNCS=0; LAND_RESYNC_MAX=3

# sync_with_base <worktree> <base> <default> <branch>. Hooks off for the merge: the
# post-merge hook relinks the agents, which is for a pull into the main checkout.
sync_with_base() {
    local wt="$1" base="$2" default="$3" branch="$4"
    git -C "$wt" merge-base --is-ancestor "$base" HEAD 2>/dev/null && return 0
    log "$default has moved: merging $base into $branch before the gates"
    (( DRY_RUN )) && return 0
    if ! git -C "$wt" -c core.hooksPath=/dev/null merge --quiet --no-edit "$base"; then
        git -C "$wt" merge --abort 2>/dev/null || true
        die "conflict with $default — merge $base into $branch in $wt, resolve it, then re-run"
    fi
}

# base_moved <worktree> <main> <base> <default> — fetch, and succeed when the default
# branch holds a commit the worktree's branch lacks.
base_moved() {
    has_remote "$2" || return 1
    git -C "$2" fetch --quiet origin "$4" 2>/dev/null || warn "fetch failed; measuring against the last known $3"
    ! git -C "$1" merge-base --is-ancestor "$3" HEAD 2>/dev/null
}

# land <worktree path> [message] [timeline summary] [author]
land() {
    local wt="$1" message="${2:-}" tl_summary="${3:-}" author="${4:-}"
    local main branch default base gitdir marker

    wt="$(cd "$wt" && git rev-parse --show-toplevel)" || die "not a git checkout: $1"
    main="$(main_root "$wt")" || die "cannot resolve the main checkout for $wt"
    branch="$(git -C "$wt" rev-parse --abbrev-ref HEAD)"
    default="$(default_branch "$main")" || die "cannot resolve the default branch"
    [[ "$branch" != "HEAD" ]] || die "$wt is on a detached HEAD"
    [[ "$branch" != "$default" ]] || die "$wt is on the default branch ($default) — a land runs from a worktree on its own branch (AGENTS.md § Git workflow)"
    [[ "$wt" != "$main" ]] || die "$wt is the main checkout — move the work to a worktree first (scripts/create-worktree.sh)"
    base="$(base_ref "$main" "$default")"
    [[ -n "$author" ]] || author="$(author_id "$main")"

    gitdir="$(git -C "$wt" rev-parse --git-dir)"; [[ "$gitdir" = /* ]] || gitdir="$wt/$gitdir"
    marker="$gitdir/land-requested"

    # The PR description: the file this run names, else the one its claim recorded.
    # Resolved against the worktree, it is what the PR body and the isolation gate
    # read; a land that needs one and has none stops here, before anything is claimed.
    local prior_claim; prior_claim="$(claim_file "$gitdir")"
    [[ -n "$CONTEXT_FILE" || -z "$prior_claim" ]] || CONTEXT_FILE="$(sed -n 's/^context: //p' "$prior_claim" 2>/dev/null | head -1)"
    [[ -z "$CONTEXT_FILE" || "$CONTEXT_FILE" = /* ]] || CONTEXT_FILE="$wt/$CONTEXT_FILE"
    if needs_description "$main"; then
        local ctx_refusal; ctx_refusal="$(context_refusal "$CONTEXT_FILE")"
        [[ -z "$ctx_refusal" ]] || { echo "$ctx_refusal" >&2; exit 2; }
    fi
    if [[ -s "$CONTEXT_FILE" ]]; then
        CONTEXT_LEAD="$(context_lead "$CONTEXT_FILE")"
        CONTEXT_NOTE="$(context_sections "$CONTEXT_FILE")"
    fi

    log "landing $branch from $wt onto $default"
    take_lock "$main"
    GATES_NOTE=""; GATES_DETAILS=""; REVIEW_NOTE=""; VERIFY_NOTE=""
    # Run again from the top: the default branch moved while this land ran.
    regate() {
        (( LAND_RESYNCS < LAND_RESYNC_MAX )) || die "$default kept moving while this land ran (gated again $LAND_RESYNCS times) — re-run when it is quiet"
        LAND_RESYNCS=$((LAND_RESYNCS + 1))
        log "$default moved while this land ran: reading the change again as it will merge"
        land "$wt" "$message" "$tl_summary" "$author"
    }
    # The claim carries the description's path, the machinery assertion, the
    # --untested reason and the conflict findings settled by word, so a run that dies
    # after giving them is swept without any being repeated.
    local claim _l; claim="$(claim_file "$gitdir")"
    if [[ -n "$claim" ]] && grep -qx 'machinery-verified' "$claim" 2>/dev/null; then MACHINERY_VERIFIED=1; fi
    if [[ -z "$UNTESTED_REASON" && -n "$claim" ]]; then UNTESTED_REASON="$(sed -n 's/^untested: //p' "$claim" | head -1)"; fi
    if [[ -z "$CONFLICT_SETTLED" && -n "$claim" ]]; then CONFLICT_SETTLED="$(sed -n 's/^conflict-settled: //p' "$claim")"; fi
    if (( ! DRY_RUN )); then
        {
            if (( ! UNATTENDED )); then echo attended; fi
            if [[ -n "$CONTEXT_FILE" ]]; then echo "context: $CONTEXT_FILE"; fi
            if [[ "$MACHINERY_VERIFIED" == "1" ]]; then echo machinery-verified; fi
            if [[ -n "$UNTESTED_REASON" ]]; then echo "untested: $UNTESTED_REASON"; fi
            while IFS= read -r _l; do if [[ -n "$_l" ]]; then echo "conflict-settled: $_l"; fi; done <<< "$CONFLICT_SETTLED"
        } > "$marker"
        # COMPAT 0001 (remove after 2027-03-13) — the claim above replaces one written under the old name.
        rm -f "$gitdir/persist-requested"
    fi

    # Refresh the base so "ahead of" and the gate's diff mean current trunk.
    if has_remote "$main"; then
        git -C "$main" fetch --quiet origin "$default" 2>/dev/null || warn "fetch failed; measuring against the last known $base"
    fi

    # Every path-scoped gate below reads this list in a subshell, where a failure to
    # read it would pass for a change that touches nothing.
    bash "$SCRIPT_DIR/changed-paths.sh" "$wt" "$base" >/dev/null || die "cannot read what $branch changes — nothing was checked"

    # ---- verification gate -------------------------------------------------
    local refusal
    refusal="$(gate_refusal "$wt" "$base")"
    if [[ -n "$refusal" ]]; then
        rm -f "$marker"
        echo "$refusal" >&2
        exit 3
    fi
    VERIFY_NOTE="$(verification_note "$wt" "$base")"

    # ---- commit ----------------------------------------------------------
    local dirty ahead
    dirty="$(git -C "$wt" status --porcelain --untracked-files=all)"
    ahead="$(git -C "$wt" rev-list --count "$base"..HEAD 2>/dev/null || echo 0)"
    if [[ -z "$dirty" && "$ahead" == "0" ]]; then
        rm -f "$marker"; log "nothing to land: $branch has no changes against $base"; return 0
    fi
    [[ -n "$message" || "$ahead" != "0" ]] || die "uncommitted changes and no commit yet — pass -m <message>" 2
    # The newest non-merge commit names the change: a merge of trunk into the branch
    # (a conflict resolved before the land) is not what the timeline records.
    [[ -n "$tl_summary" ]] || tl_summary="${message:-$(git -C "$wt" log -1 --no-merges --format=%s "$base"..HEAD 2>/dev/null)}"
    [[ -n "$tl_summary" ]] || tl_summary="$(git -C "$wt" log -1 --format=%s)"

    # A land whose pull request is merged already only has its last steps left: a row written
    # now, dated today, would be a new change.
    if [[ -n "$dirty" ]] || ! has_remote "$wt" || [[ "$(pr_state "$wt" "$branch")" != *" MERGED" ]]; then
        timeline_rows "$wt" "$base" "$tl_summary" "$author"
    fi

    dirty="$(git -C "$wt" status --porcelain --untracked-files=all)"
    if [[ -n "$dirty" ]]; then
        log "committing:"; echo "$dirty" | sed 's/^/    /'
        if [[ "$ahead" != "0" ]] && [[ -z "$message" || "$message" == "$(git -C "$wt" log -1 --format=%s)" ]] && ! git -C "$wt" merge-base --is-ancestor HEAD "refs/remotes/origin/$branch" 2>/dev/null; then
            # Only timeline rows on top of an unpushed commit (one --detach just
            # made with this message, say): fold them in.
            run git -C "$wt" add -A && run git -C "$wt" commit --quiet --amend --no-edit || die "commit failed"
        else
            [[ -n "$message" ]] || message="Land $branch"
            run git -C "$wt" add -A && run git -C "$wt" commit --quiet -m "$message" || die "commit failed"
        fi
    fi

    # ---- sync with the default branch --------------------------------------
    # A land killed after its merge resumes at "already merged" below: its change is on
    # the default branch, so there is nothing to sync, and nothing to gate again.
    local already_merged=0 synced_from
    if has_remote "$main" && [[ "$(pr_state "$wt" "$branch")" == *" MERGED" ]]; then already_merged=1; fi
    if (( ! already_merged )); then
        synced_from="$(git -C "$wt" rev-parse HEAD)"
        sync_with_base "$wt" "$base" "$default" "$branch"
        if [[ "$(git -C "$wt" rev-parse HEAD)" != "$synced_from" ]]; then
            # The verification gate judges text as it reads after the merge: a spec both
            # sides changed is not the one a run tested.
            refusal="$(gate_refusal "$wt" "$base")"
            [[ -z "$refusal" ]] || { rm -f "$marker"; echo "$refusal" >&2; exit 3; }
            VERIFY_NOTE="$(verification_note "$wt" "$base")"
        fi
    fi

    # ---- gates -----------------------------------------------------------
    # What the gates judge, and so all that may land.
    local gated_head; gated_head="$(git -C "$wt" rev-parse HEAD)"
    # The land status says a connected agent made the change: one whose context
    # carries the rules (AGENTS.md, the skills) the gates below cannot check.
    [[ -x "$SCRIPT_DIR/exobrain-healthcheck.sh" ]] || die "scripts/exobrain-healthcheck.sh is missing — cannot check the agent connection"
    log "exobrain-healthcheck.sh --connection"
    local conn_out
    conn_out="$("$SCRIPT_DIR/exobrain-healthcheck.sh" --connection 2>&1)" \
        || { echo "$conn_out" >&2; die "no soundly connected agent in this checkout — fix the connection as named above, then re-run"; }
    gate_line passed "Agent connection" "\`scripts/exobrain-healthcheck.sh\` --connection"

    local lens_file="" target_label="this instance" has_mounts=0
    # A charter that cannot be read, or a gate that cannot run, is not "no mount declared".
    if [[ -n "$(mounts_files "$INSTANCE_ROOT")" ]]; then
        command -v jq >/dev/null || die "a mount charter is present and jq is not, so the isolation gate cannot be decided — install jq, then re-run"
        mounts_merged_json "$INSTANCE_ROOT" >/dev/null 2>&1 || die "a mount charter (mounts.json or local/mounts.json) does not parse, so the isolation gate cannot be decided — fix it, then re-run"
        local unusable; unusable="$(mounts_unusable_entry "$INSTANCE_ROOT")"
        [[ -z "$unusable" ]] || die "$unusable has a mount entry that is no object with a kebab-case name, so the isolation gate cannot be decided — fix it, then re-run"
        mounts_declared "$INSTANCE_ROOT" && has_mounts=1
    fi
    if (( has_mounts )); then
        [[ -f "$SCRIPT_DIR/mount-isolation.py" ]] || die "a mount is declared and scripts/mount-isolation.py is missing — the land waits for its isolation gate"
        command -v python3 >/dev/null || die "a mount is declared and python3, which its isolation gate runs on, is not installed"
        local -a gate_args=(--worktree "$wt" --base "$base")
        # The same file the PR body reads, so what the gate scans is what lands.
        [[ -s "$CONTEXT_FILE" ]] && gate_args+=(--text "$CONTEXT_FILE")
        [[ -n "$PR_TITLE" ]] && gate_args+=(--title "$PR_TITLE")
        log "mount-isolation.py"
        local gate_out gate_rc=0
        gate_out="$(python3 "$SCRIPT_DIR/mount-isolation.py" ${gate_args[@]+"${gate_args[@]}"} 2>&1)" || gate_rc=$?
        case "$gate_rc" in
            0) echo "$gate_out" | sed 's/^/    /'
               gate_line passed "Mount isolation" "\`scripts/mount-isolation.py\`, the commit messages and the description included"
               lens_file="$(mktemp)"
               python3 "$SCRIPT_DIR/mount-isolation.py" --worktree "$wt" --lens > "$lens_file" 2>/dev/null || { rm -f "$lens_file"; lens_file=""; }
               target_label="$(sed -n 's/^Audience lens: this diff lands in \(.*\), readable by.*$/\1/p' "$lens_file" 2>/dev/null | head -1)"
               target_label="${target_label:-this instance}" ;;
            3) warn "$wt is neither this instance nor one of its mounts — the isolation gate does not apply"
               gate_line skipped "Mount isolation" "not applicable — the worktree is neither this instance nor a mount" ;;
            *) echo "$gate_out" >&2
               (( DRY_RUN )) || die "the isolation gate blocked this land — move or cut the material, amend, then re-run" ;;
        esac
    fi
    (( has_mounts )) || gate_line skipped "Mount isolation" "not run — no mount declared"
    if [[ -x "$wt/scripts/validate-exobrain.sh" ]]; then
        log "validate-exobrain.sh"
        (( DRY_RUN )) || (cd "$wt" && scripts/validate-exobrain.sh) || die "validation failed — fix, then re-run"
        gate_line passed "Validator" "\`scripts/validate-exobrain.sh\`"
    elif [[ -x "$SCRIPT_DIR/validate-exobrain.sh" ]]; then
        # A mount's worktree carries no scripts: this instance's validator runs on it.
        log "validate-exobrain.sh --repo $wt"
        (( DRY_RUN )) || "$SCRIPT_DIR/validate-exobrain.sh" --repo "$wt" || die "validation failed — fix, then re-run"
        gate_line passed "Validator" "this instance's validator, run on the worktree (--repo)"
    fi
    local review_script=""
    if [[ -x "$wt/scripts/authoring-review.sh" ]]; then review_script="$wt/scripts/authoring-review.sh"
    elif [[ -x "$SCRIPT_DIR/authoring-review.sh" && "$target_label" != "this instance" ]]; then review_script="$SCRIPT_DIR/authoring-review.sh"
    fi
    if [[ -n "$review_script" ]] && (( ! DRY_RUN )); then
        local -a review_args=("$base")
        # A land into this instance carries the land status, which says the review
        # answered; a land into a mount keeps its own rule (mounts.md).
        [[ "$target_label" == "this instance" ]] && review_args+=(--required)
        [[ "$review_script" == "$wt/scripts/authoring-review.sh" ]] || review_args+=(--repo "$wt")
        [[ -n "$lens_file" ]] && review_args+=(--lens "$lens_file")
        log "authoring-review.sh${lens_file:+ (with the audience lens)}"
        local review_out review_rc=0
        review_out="$(cd "$wt" && "$review_script" ${review_args[@]+"${review_args[@]}"} 2>&1)" || review_rc=$?
        if (( review_rc != 0 )); then
            echo "$review_out"
            if (( review_rc == 1 && UNATTENDED && has_mounts )) && [[ "$target_label" == "this instance" ]]; then
                # Any finding may be a mount's material, whatever its wording, and a PR
                # comment comes after the merge put it in history. Stopped before the push,
                # the land stays claimed and the sweep retries it.
                rm -f "$lens_file"
                die "the authoring review has findings and a mount is declared, so this unattended land stops before the push — fix, amend, then re-run"
            elif (( review_rc == 1 && UNATTENDED )) && [[ "$target_label" == "this instance" ]]; then
                log "unattended land: the findings go into a review on the PR instead of blocking"
                REVIEW_NOTE="$review_out"
                gate_line findings "Authoring review" "findings — an unattended land, so they are posted as a review on this PR"
            elif (( review_rc == 3 )); then
                rm -f "$lens_file"
                die "the authoring review did not run (no engine, an error, a timeout, or EXOBRAIN_SKIP_AUTHORING_REVIEW=1), and a land into $target_label needs it to have answered — re-run when the engine answers"
            else
                rm -f "$lens_file"
                die "authoring review flagged violations — fix, amend, then re-run"
            fi
        elif grep -q 'nothing to review' <<< "$review_out"; then
            gate_line skipped "Authoring review" "nothing in scope to review"
        else
            gate_line passed "Authoring review" "\`scripts/authoring-review.sh\`${lens_file:+, with the audience lens}"
        fi
    elif [[ -z "$review_script" ]]; then
        gate_line skipped "Authoring review" "not run — this repository has no authoring review"
    fi
    rm -f "$lens_file"

    # ---- domain conflicts ------------------------------------------------------
    # After the authoring review, which may still reword a page.
    domain_conflicts "$wt" "$base" "$target_label"

    # ---- the verification gate's rows ------------------------------------------
    if [[ -n "$(gated_paths "$wt" "$base")" ]]; then gate_line passed "Behavioral run" "the runs that cover the change are below"
    else gate_line skipped "Behavioral run" "not required — nothing a session reads unprompted changed"; fi
    local mpaths; mpaths="$(machinery_paths "$wt" "$base")"
    if [[ -n "$mpaths" ]]; then
        gate_line asserted "Shared machinery" "the author asserts the behavior suite ran where the change alters what agents do (\`$MACHINERY_FLAG\`)"
        gate_details "🔧 Shared machinery changed ($(grep -c . <<< "$mpaths"))" "$mpaths"
    fi

    # ---- unit suite ------------------------------------------------------------
    # The deterministic half of the machinery gate, last before the push: every cheaper
    # check above has passed, so a finding there never costs a suite run. The runner
    # picks the harnesses the change can reach, or all of them when it cannot tell.
    if [[ -n "$mpaths" && -x "$wt/$UNIT_SUITE" ]]; then
        log "machinery changed — running $UNIT_SUITE --affected $base"
        if (( ! DRY_RUN )); then
            local unit_log; unit_log="$(mktemp)"
            (cd "$wt" && "$UNIT_SUITE" --affected "$base") 2>&1 | tee "$unit_log"
            (( PIPESTATUS[0] == 0 )) || { rm -f "$unit_log"; die "unit suite failed — fix, amend, then re-run"; }
            # The runner's summary and the harnesses it chose, colour codes stripped.
            local unit_sum unit_names
            unit_sum="$(sed -e $'s/\x1b\\[[0-9;]*m//g' "$unit_log" | grep -E '^All [0-9]+ harness' | tail -1)"
            unit_names="$(sed -e $'s/\x1b\\[[0-9;]*m//g' "$unit_log" | sed -n 's/^── .*(\(.*\))$/\1/p')"
            gate_line passed "Unit suite" "\`$UNIT_SUITE\` --affected: ${unit_sum:-passed}"
            [[ -z "$unit_names" ]] || gate_details "🧩 Unit harnesses run ($(grep -c . <<< "$unit_names"))" "$unit_names"
            rm -f "$unit_log"
        fi
    else
        gate_line skipped "Unit suite" "not run — no shared machinery changed"
    fi

    if (( ! DRY_RUN )) && [[ "$(git -C "$wt" rev-parse HEAD)" != "$gated_head" ]]; then
        die "$branch was committed to while its gates ran, and they did not read the new commit — re-run"
    fi

    # ---- no remote: fast-forward the local default branch -----------------
    if ! has_remote "$main"; then
        log "no remote: fast-forwarding $default to $branch"
        run git -C "$main" merge --ff-only --quiet "$branch" || die "fast-forward of $default failed"
        cleanup_worktree "$main" "$wt" "$branch" 0 "$gated_head"
        rm -f "$marker"
        log "landed $branch onto $default (local)"
        return 0
    fi

    # ---- push · PR · merge ---------------------------------------------------
    if (( ! DRY_RUN && ! already_merged )) && base_moved "$wt" "$main" "$base" "$default"; then regate; return $?; fi
    local pr number state
    pr="$(pr_state "$wt" "$branch")"; number="${pr%% *}"; state="${pr#* }"
    if [[ "$state" != "MERGED" ]]; then
        log "pushing $branch"
        run git -C "$wt" push --quiet -u origin "$branch" || die "push failed"
        local title body
        if [[ -z "$pr" ]]; then
            # The branch's first commit names the change; later ones refine it, and a
            # merge of trunk into the branch names nothing.
            title="${PR_TITLE:-$(git -C "$wt" log --reverse --no-merges --format=%s "$base"..HEAD | head -1)}"
            body="$(pr_body "$wt" "$main")"
            log "opening PR: $title"
            if (( DRY_RUN )); then printf '%s\n' "$body" | sed 's/^/    | /'; else
                (cd "$wt" && gh pr create --base "$default" --head "$branch" --title "$title" --body "$body") || die "gh pr create failed"
            fi
            pr="$(pr_state "$wt" "$branch")"; number="${pr%% *}"; state="${pr#* }"
        elif [[ "$state" == "OPEN" && -n "$CONTEXT_LEAD" ]]; then
            # A PR opened before this run, by hand or by an earlier land, gets the
            # description and gates of this one. Its title stands unless --title says
            # otherwise; a swept worktree with no description file leaves it as written.
            body="$(pr_body "$wt" "$main")"
            log "updating the description of PR $number"
            if (( DRY_RUN )); then printf '%s\n' "$body" | sed 's/^/    | /'; else
                update_pr "$wt" "$main" "$number" "$body" "$PR_TITLE"
            fi
        fi
        if (( ! DRY_RUN )); then
            [[ -n "$number" ]] || die "no PR found for $branch after creating one"
            [[ -z "$REVIEW_NOTE" ]] || post_findings_review "$wt" "$number"
            [[ "$target_label" != "this instance" ]] || post_land_status "$wt" "$main"
            local checks_waited_out=0
            wait_for_checks "$wt" "$number" || checks_waited_out=1
            if base_moved "$wt" "$main" "$base" "$default"; then regate; return $?; fi
            log "squash-merging PR $number"
            if ! (cd "$wt" && gh pr merge "$number" --squash 2>&1 | sed 's/^/    /'; exit "${PIPESTATUS[0]}"); then
                # Still blocked when the wait ran out: a check or a review is
                # outstanding, which syncing the branch cannot fix.
                (( ! checks_waited_out )) || die "PR $number is blocked on a required check or review — re-run once it clears"
                # The default branch moved since the gates read the branch: sync and gate
                # again. Otherwise the forge was not ready: try once more.
                if base_moved "$wt" "$main" "$base" "$default"; then regate; return $?; fi
                log "merge refused; retrying"
                wait_for_checks "$wt" "$number" || true
                (cd "$wt" && gh pr merge "$number" --squash) || die "gh pr merge failed after retry"
            fi
            pr="$(pr_state "$wt" "$branch")"; state="${pr#* }"
            [[ "$state" == "MERGED" ]] || die "PR $number is $state after merging; check it on the forge"
        fi
    else
        log "PR $number already merged"
    fi

    # ---- update main · clean up --------------------------------------------
    log "updating the main checkout"
    run git -C "$main" pull --ff-only --quiet || die "the main checkout did not fast-forward ($main); fix it, then re-run to finish cleanup"
    cleanup_worktree "$main" "$wt" "$branch" 1 "$gated_head"
    rm -f "$marker" 2>/dev/null || true
    log "landed $branch as PR $number"
}

# commit_age_days <worktree> — days since the branch's last commit.
commit_age_days() {
    local t; t="$(git -C "$1" log -1 --format=%ct 2>/dev/null || echo 0)"
    (( t > 0 )) || { echo 0; return; }
    echo $(( ( $(date +%s) - t ) / 86400 ))
}

# dirty_age_days <worktree> — days since the newest uncommitted file changed.
dirty_age_days() {
    local wt="$1" f newest=0 m
    while IFS= read -r f; do
        [[ -n "$f" && -e "$wt/$f" ]] || continue
        m="$(stat -c %Y "$wt/$f" 2>/dev/null || stat -f %m "$wt/$f" 2>/dev/null || echo 0)"
        (( m > newest )) && newest=$m
    done < <(changed_paths "$wt")
    (( newest > 0 )) || { echo 0; return; }
    echo $(( ( $(date +%s) - newest ) / 86400 ))
}

# cleanup_worktree <main> <worktree> <branch> <delete remote 0|1> <landed commit>
# A worktree that gained edits or commits while its land ran is kept: they are in no
# commit that landed, and nowhere else.
cleanup_worktree() {
    local main="$1" wt="$2" branch="$3" remote="$4" landed="$5"
    if (( ! DRY_RUN )) && { [[ "$(git -C "$wt" rev-parse HEAD)" != "$landed" ]] \
            || [[ -n "$(git -C "$wt" status --porcelain --untracked-files=all)" ]]; }; then
        warn "$wt changed while its land ran, so it stays: the land is complete, and what came after it is only there — move that to a new worktree, then remove this one"
        return 0
    fi
    log "removing worktree $wt and branch $branch"
    (( DRY_RUN )) && return 0
    cd "$main" || die "cannot cd to $main"
    git -C "$main" worktree remove --force "$wt" || warn "worktree remove failed for $wt"
    git -C "$main" branch -D "$branch" >/dev/null 2>&1 || true
    if (( remote )); then
        git -C "$main" push --quiet origin --delete "$branch" 2>/dev/null || true
    fi
}

# ---------------------------------------------------------------------------
# Sweep — land every pending worktree
# ---------------------------------------------------------------------------

sweep() {
    local main default base quiet="${EXOBRAIN_LAND_QUIET_MINUTES:-60}" stale_days="${EXOBRAIN_LAND_STALE_DAYS:-2}"
    main="$(main_root "$SCRIPT_DIR")" || die "$SCRIPT_DIR is not inside a git repo"
    default="$(default_branch "$main")" || die "cannot resolve the default branch"
    has_remote "$main" && git -C "$main" fetch --quiet origin "$default" 2>/dev/null
    base="$(base_ref "$main" "$default")"
    # Vouching for machinery or standing in for a run is an author's act, never the
    # sweep's: only a claim that carried the flag counts (see land).
    MACHINERY_VERIFIED=0; UNTESTED_REASON=""; CONFLICT_SETTLED=""

    local failed=0 landed=0 skipped=0 stale=0 waiting=0 path branch gitdir reason age claimed untested claim
    while IFS='|' read -r path branch; do
        [[ -n "$path" && "$path" != "$main" ]] || continue
        [[ -d "$path" ]] || { warn "worktree missing on disk: $path (git worktree prune)"; continue; }
        [[ -n "$branch" && "$branch" != "$default" ]] || continue
        gitdir="$(git -C "$path" rev-parse --git-dir)"; [[ "$gitdir" = /* ]] || gitdir="$path/$gitdir"
        reason=""
        claim="$(claim_file "$gitdir")"
        if [[ -n "$(git -C "$path" status --porcelain --untracked-files=all)" ]]; then
            age="$(dirty_age_days "$path")"
            if (( age >= stale_days )); then
                warn "stale: $branch has uncommitted changes untouched for ${age}d ($path) — commit and land them, or remove the worktree"
                stale=$((stale + 1))
            else
                log "skip $branch: uncommitted changes (someone may be working there)"; skipped=$((skipped + 1))
            fi
            continue
        elif [[ -n "$claim" ]] && ! grep -qx attended "$claim" 2>/dev/null; then
            reason="claimed by an earlier land"
        elif [[ "$(git -C "$path" rev-list --count "$base"..HEAD 2>/dev/null || echo 0)" == "0" ]]; then
            continue
        elif (( ( $(date +%s) - $(git -C "$path" log -1 --format=%ct) ) / 60 < quiet )); then
            log "skip $branch: committed less than ${quiet}m ago"; skipped=$((skipped + 1)); continue
        else
            reason="clean, ahead of $default, quiet for ${quiet}m"
        fi
        # A diff the verification gate refuses needs verification the sweep can't
        # do (see the gate in land); a claim that carried the flag vouches for
        # machinery, and its --untested reason stands in for a run. Without that the worktree waits — not a sweep failure until it
        # has waited long enough to be rotting.
        claimed=0; untested=""
        if [[ -n "$claim" ]]; then
            grep -qx 'machinery-verified' "$claim" 2>/dev/null && claimed=1
            untested="$(sed -n 's/^untested: //p' "$claim" 2>/dev/null | head -1)"
        fi
        if [[ -n "$(MACHINERY_VERIFIED=$claimed UNTESTED_REASON=$untested gate_refusal "$path" "$base")" ]]; then
            age="$(commit_age_days "$path")"
            if (( age >= stale_days )); then
                warn "stale: $branch has waited ${age}d for the behavioral verification its diff needs ($path) — verify and land it, or remove the worktree"
                stale=$((stale + 1))
            else
                log "skip $branch: touches shared machinery or what a session reads unprompted — needs an agent's behavioral verification"
                waiting=$((waiting + 1))
            fi
            continue
        fi
        log "── $branch ($reason)"
        # A claim records its description; a worktree nobody claimed has none to carry.
        local orphan=1; [[ -n "$claim" ]] && grep -q '^context: ' "$claim" 2>/dev/null && orphan=0
        if (ORPHAN_LAND=$orphan; land "$path") </dev/null; then landed=$((landed + 1)); else failed=$((failed + 1)); fi
    done < <(git -C "$main" worktree list --porcelain | awk '
        /^worktree /{p=substr($0,10)} /^branch /{b=substr($0,8); sub("refs/heads/","",b)} /^$/{if(p){print p"|"b}; p="";b=""}
        END{if(p)print p"|"b}')
    log "sweep: $landed landed, $skipped skipped, $waiting awaiting verification, $stale stale, $failed failed"
    (( failed == 0 && stale == 0 ))
}

# ---------------------------------------------------------------------------

# detach <worktree> <log> <args…> — re-run this script in a new session with stdio
# on the log, so the exec that started it can return and its caller end.
detach() {
    local wt="$1" logf="$2"; shift 2
    mkdir -p "$(dirname "$logf")"
    python3 - "$wt" "$logf" "$SCRIPT_DIR/land.sh" "$@" <<'PYEOF'
import os, subprocess, sys
wt, logf, script, *args = sys.argv[1:]
with open(logf, "ab") as log:
    subprocess.Popen([script, *args], cwd=wt, stdin=subprocess.DEVNULL, stdout=log, stderr=log,
                     start_new_session=True, env={**os.environ, "EXOBRAIN_LAND_DETACHED": "1"})
PYEOF
}

main() {
    local mode=land message="" tl_summary="" author="" do_detach=0 a
    # Everything but --detach is handed on to the detached run verbatim.
    local -a passthrough=()
    for a in "$@"; do
        if [[ "$a" == --detach ]]; then do_detach=1; else passthrough+=("$a"); fi
    done
    set -- ${passthrough[@]+"${passthrough[@]}"}
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -m|--message|--timeline|--author|--title|--context|--repo|"$UNTESTED_FLAG"|"$CONFLICT_FLAG")
                [[ $# -ge 2 && -n "$2" ]] || die "$1 needs a value" 2 ;;
        esac
        case "$1" in
            -m|--message)   message="$2"; shift 2 ;;
            --timeline)     tl_summary="$2"; shift 2 ;;
            --author)       author="$2"; shift 2 ;;
            --title)        PR_TITLE="$2"; shift 2 ;;
            --context)      CONTEXT_FILE="$2"; shift 2 ;;
            --repo)         [[ -d "$2" ]] || die "--repo needs a directory: $2" 2
                            REPO_ARG="$(cd "$2" && pwd)"; shift 2 ;;
            --sweep)        mode=sweep; shift ;;
            --dry-run)      DRY_RUN=1; shift ;;
            "$MACHINERY_FLAG") MACHINERY_VERIFIED=1; shift ;;
            "$UNTESTED_FLAG")  UNTESTED_REASON="$2"; shift 2 ;;
            "$CONFLICT_FLAG")  CONFLICT_SETTLED="${CONFLICT_SETTLED:+$CONFLICT_SETTLED$'\n'}$2"; shift 2 ;;
            -h|--help)      usage; exit 0 ;;
            *)              echo "land: unknown argument: $1" >&2; usage >&2; exit 2 ;;
        esac
    done
    command -v git >/dev/null || die "git not found"
    [[ "${EXOBRAIN_LAND_DETACHED:-}" == "1" || "$mode" == sweep ]] && UNATTENDED=1
    if (( do_detach )) && [[ "$mode" == land && "${EXOBRAIN_LAND_DETACHED:-}" != "1" ]] && (( ! DRY_RUN )); then
        local wt main branch default logf
        command -v python3 >/dev/null || die "--detach needs python3"
        wt="$(cd "${REPO_ARG:-.}" && git rev-parse --show-toplevel 2>/dev/null)" || die "not a git checkout"
        main="$(main_root "$wt")" || die "cannot resolve the main checkout"
        branch="$(git -C "$wt" rev-parse --abbrev-ref HEAD)"
        default="$(default_branch "$main")" || die "cannot resolve the default branch"
        [[ "$branch" != "$default" && "$wt" != "$main" ]] || die "$wt is on the default branch or is the main checkout — a land runs from a worktree on its own branch"
        # Commit here so the caller can confirm the change is durable before returning.
        if [[ -n "$(git -C "$wt" status --porcelain --untracked-files=all)" ]]; then
            [[ -n "$message" ]] || die "uncommitted changes and no commit yet — pass -m <message>" 2
            git -C "$wt" add -A && git -C "$wt" commit --quiet -m "$message" || die "commit failed"
            log "committed on $branch"
        fi
        # Refuse at the gates here, where the caller still sees it.
        if needs_description "$main"; then
            local ctx="$CONTEXT_FILE" ctx_refusal; [[ -z "$ctx" || "$ctx" = /* ]] || ctx="$wt/$ctx"
            ctx_refusal="$(context_refusal "$ctx")"
            [[ -z "$ctx_refusal" ]] || { echo "$ctx_refusal" >&2; exit 2; }
        fi
        refuse_at_gate "$wt" "$(base_ref "$main" "$default")"
        logf="$main/.git/land-logs/$branch.log"
        if [[ -n "$REPO_ARG" ]]; then
            # The detached process starts in the worktree, so it needs no --repo — and
            # a relative one would resolve against the wrong directory there. The
            # sweep covers this repository's worktrees only, never a mount's.
            local -a kept=(); local skip=0
            for a in ${passthrough[@]+"${passthrough[@]}"}; do
                if (( skip )); then skip=0; continue; fi
                if [[ "$a" == --repo ]]; then skip=1; continue; fi
                kept+=("$a")
            done
            detach "$wt" "$logf" ${kept[@]+"${kept[@]}"}
            log "land of $branch started in the background (log: $logf); the sweep does not retry a land into another repository — check the log"
            exit 0
        fi
        detach "$wt" "$logf" ${passthrough[@]+"${passthrough[@]}"}
        log "land of $branch started in the background (log: $logf); a failure is retried by the sweep"
        exit 0
    fi
    case "$mode" in
        land)  land "${REPO_ARG:-$PWD}" "$message" "$tl_summary" "$author" ;;
        sweep) sweep ;;
    esac
}

main "$@"
