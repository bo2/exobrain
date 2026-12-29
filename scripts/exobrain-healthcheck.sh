#!/usr/bin/env bash
# exobrain-healthcheck.sh — check that this checkout is wired and current for the
# running agent. It detects these issues and SUGGESTS the fix; its own writes are
# deleting stale tmp/ scratch and an update the person turned on (both below), and it
# never runs connect-agent.sh or pulls:
#
#   - not connected  → suggest: scripts/connect-agent.sh <agent>
#   - links stale    → suggest: scripts/connect-agent.sh <agent> --relink
#     (Claude's or Codex's links in a worktree: scripts/link-worktree.sh, run inside it)
#   - a worktree without the main checkout's .env or .exobrain.json
#     → suggest: scripts/link-worktree.sh, run inside it
#   - trunk behind   → suggest: git pull --ff-only (in the main checkout)
#   - mount missing, behind, dirty, off its default branch, or unreachable
#     → suggest: scripts/mounts.sh enable|sync <name>, or name what sync won't touch
#   - compat shim past its removal date → name it; the fix is a change, not a command
#     (the ledger: knowledge/exobrain/compat.md)
#   - security findings needing a person → list them (scripts/security-findings.py)
#   - a program older than software.json lists → name the command, or, where the person
#     turned automatic updates on, start the update in the background (scripts/software.py)
#   - scratch (tmp/ entries, _cache/ dirs) untouched for 30 days → delete a tmp/ entry
#     (EXOBRAIN_SCRATCH_PRUNE=0 keeps it) and name it; name a _cache/ dir — a working
#     copy is deleted with the work that needed it
#   - an agent's auto-loaded context past its word budget (budgets.context_words in
#     this machine's .exobrain.json, else in scopes.json) → name its size
#
# On every run, first, it prints one line with the machine's local date, time, and
# zone and the UTC time beside it. Output that reports anything closes with one line
# telling the agent what to do with it.
#
# Connection markers and trunk freshness come from the main checkout. Claude's and
# Codex's surfaces and skills are checked in the active checkout, a worktree included,
# since that is where a session started there reads them.
#
# Usage:
#   scripts/exobrain-healthcheck.sh [claude|codex|openclaw] [-v] [--session-start]
#
#   scripts/exobrain-healthcheck.sh --connection [claude|codex|openclaw]
#
# --session-start is the SessionStart hook's call. In a scripted session (`claude -p`,
# the SDK) it prints the clock line alone, since no one is there to read a notice;
# scratch cleanup and opted-in updates still run. In an interactive session each note
# prints once per local day, while a connection problem and trunk behind print every
# time. Without it, every report prints.
#
# With no agent argument it checks every connected agent (or reports none).
# Always exits 0 — advisory, safe to wire into a session-start hook where a
# non-zero exit could block the session — except under --connection, which
# land.sh runs before a land: only the setup and connection checks (steps 1–3),
# their problems printed, exit 1 when exobrain is not set up, no agent is
# connected, or an agent's links are stale.

set -uo pipefail

VERBOSE=false
AGENT=""
CONNECTION_ONLY=0
SESSION_START=0
for a in "$@"; do
    case "$a" in
        -v|--verbose)          VERBOSE=true ;;
        --connection)          CONNECTION_ONLY=1 ;;
        --session-start)       SESSION_START=1 ;;
        claude|codex|openclaw)  AGENT="$a" ;;
    esac
done

here="$(cd "$(dirname "$0")/.." && pwd)"
# Resolve the MAIN checkout: parent of the shared git dir. From the main
# checkout that's itself; from a worktree it's the original checkout, where
# connect-agent.sh writes the generated links.
common="$(git -C "$here" rev-parse --git-common-dir 2>/dev/null || echo "$here/.git")"
case "$common" in /*) ;; *) common="$here/$common" ;; esac
MAIN="$(cd "$(dirname "$common")" 2>/dev/null && pwd || echo "$here")"

# Generated proof that connect-agent.sh connected each agent — distinct from the
# committed .claude/settings.json, which is present in every checkout.
connected() {
    case "$1" in
        claude)   [[ -f "$MAIN/.claude/CLAUDE.md" ]] ;;
        codex)    [[ -e "$MAIN/.codex" ]] ;;
        openclaw) [[ -e "$MAIN/.openclaw" ]] ;;
    esac
}

# Where each agent reads its linked skills and, for Claude, its generated context: the
# active checkout, except OpenClaw's, which is its own workspace.
target_dir() {
    case "$1" in
        claude)   printf '%s' "$here/.claude" ;;
        codex)    printf '%s' "$here/.agents" ;;
        openclaw) printf '%s' "${OPENCLAW_WORKSPACE:-$HOME/.openclaw/workspace}" ;;
    esac
}

# Where connect-agent.sh links skills.
skills_dir() { printf '%s' "$(target_dir "$1")/skills"; }

# Compatibility shims past their removal date (knowledge/exobrain/compat.md § Ledger).
# Reads this checkout, not $MAIN: the ledger is tracked content, which a worktree
# carries, unlike the generated links. Advisory like the rest of this script — it
# names the shim and its date; removing it is a change the agent proposes and the
# human lands.
compat_due_report() {
    local ledger="$here/knowledge/exobrain/compat.md" today id heals remove d
    local due=()
    [[ -f "$ledger" ]] || return 0
    today="$(date +%F)"
    while IFS='|' read -r _lead id heals _files _added remove _rest; do
        id="${id// /}"; remove="${remove// /}"
        [[ "$remove" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || continue
        [[ "$today" > "$remove" ]] || continue
        heals="$(sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//' <<<"$heals")"
        due+=("COMPAT $id (due $remove) — $heals")
    done < <(grep -E '^\|[[:space:]]*[0-9]{4}[[:space:]]*\|' "$ledger" 2>/dev/null)
    [[ ${#due[@]} -eq 0 ]] && return 0
    echo "⚠ ${#due[@]} compatibility shim(s) past the removal date:"
    for d in ${due[@]+"${due[@]}"}; do echo "  - $d"; done
    echo "  Remove the marked code, the tests covering it, and the ledger row (knowledge/exobrain/compat.md)."
}

# Security findings that need a person (scripts/security-findings.py summary: a high
# finding left open, an accepted risk past its review date, a review overdue). The
# script reads the main checkout's gitignored local/security.json. Silent when nothing
# needs anyone, when the ledger is absent, and when the summary itself cannot run.
security_report() {
    local script="$here/scripts/security-findings.py" out rc=0
    [[ -x "$script" ]] && command -v python3 >/dev/null || return 0
    out="$("$script" summary 2>/dev/null)" || rc=$?
    [[ $rc -eq 2 && -n "$out" ]] || return 0
    echo "⚠ $(head -1 <<<"$out") — needs attention:"
    sed '1d; s/^  /  - /' <<<"$out"
    echo "  Details: scripts/security-findings.py list"
}

# Programs older than software.json lists (scripts/software.py). Silent when all are
# current; it starts an install only where software.auto_update is on.
software_report() {
    [[ -x "$here/scripts/software.py" ]] && command -v python3 >/dev/null || return 0
    "$here/scripts/software.py" session-start 2>/dev/null
    return 0
}

# Scratch past its session (knowledge/exobrain/entities.md § Synthesized, not raw: a
# working copy — a database dump, an identity document — is deleted with the work
# that needed it).
# Reads the MAIN checkout's gitignored tmp/ entries and every _cache/ under
# knowledge/ and workspaces/, finding each with no file touched in
# EXOBRAIN_SCRATCH_DAYS days (30). Touched means written here or arrived here: a copy that
# keeps its dates and an unpacked archive carry old modification times, so the later of
# a file's modification and change times counts. A stale tmp/ entry is deleted and named;
# EXOBRAIN_SCRATCH_PRUNE=0, or a window that is not a whole number of days ≥ 1, keeps
# it and names it instead. A stale _cache/ dir belongs to its domain or workspace, so
# it is only named. A symlink is never followed.
scratch_report() {
    local days="${EXOBRAIN_SCRATCH_DAYS:-30}" entry rel newest age size kb
    local prune=1
    [[ "${EXOBRAIN_SCRATCH_PRUNE:-1}" == 0 || ! "$days" =~ ^[1-9][0-9]*$ ]] && prune=0
    # BSD stat on macOS, GNU stat elsewhere.
    local STAT_TIMES; if stat -f %m / >/dev/null 2>&1; then STAT_TIMES=(stat -f '%m %c'); else STAT_TIMES=(stat -c '%Y %Z'); fi
    local stale=() deleted=() deleted_kb=0
    while IFS= read -r entry; do
        [[ -n "$entry" && -e "$entry" ]] || continue
        # Anything written inside the window clears the entry; the walk stops at the first.
        [[ -z "$(find "$entry" -type f -mtime "-$days" -print -quit 2>/dev/null)" ]] || continue
        newest="$(find "$entry" -type f -print0 2>/dev/null | xargs -0 "${STAT_TIMES[@]}" 2>/dev/null | tr ' ' '\n' | sort -n | tail -1)"
        [[ -n "$newest" ]] || continue   # no files at all: an empty directory holds nothing
        age=$(( ( $(date +%s) - newest ) / 86400 ))
        (( age >= days )) || continue
        size="$(du -sh "$entry" 2>/dev/null | cut -f1)"
        rel="${entry#"$MAIN"/}"
        if (( prune )) && [[ "$entry" == "$MAIN/tmp/"* && ! -L "$entry" ]]; then
            kb="$(du -sk "$entry" 2>/dev/null | cut -f1)"
            if rm -rf -- "$entry" 2>/dev/null && [[ ! -e "$entry" ]]; then
                deleted+=("$rel — ${age}d untouched, ${size:-?}")
                deleted_kb=$(( deleted_kb + ${kb:-0} ))
                continue
            fi
        fi
        stale+=("$rel — ${age}d untouched, ${size:-?}")
    done < <(
        [[ -d "$MAIN/tmp" ]] && find "$MAIN/tmp" -mindepth 1 -maxdepth 1 2>/dev/null
        find "$MAIN/knowledge" "$MAIN/workspaces" -type d -name _cache -not -path '*/src/*' 2>/dev/null
    )
    local shown
    if [[ ${#deleted[@]} -gt 0 ]]; then
        echo "🗑 deleted ${#deleted[@]} tmp/ entr$([[ ${#deleted[@]} -eq 1 ]] && echo y || echo ies) untouched for $days+ days ($(awk -v k="$deleted_kb" 'BEGIN { if (k >= 1048576) printf "%.1fG", k/1048576; else if (k >= 1024) printf "%.1fM", k/1024; else printf "%dK", k }')); EXOBRAIN_SCRATCH_PRUNE=0 keeps them:"
        shown=0
        for entry in ${deleted[@]+"${deleted[@]}"}; do
            (( shown < 10 )) || { echo "  … and $(( ${#deleted[@]} - shown )) more"; break; }
            echo "  - $entry"; shown=$((shown + 1))
        done
    fi
    [[ ${#stale[@]} -eq 0 ]] && return 0
    echo "⚠ ${#stale[@]} scratch entr$([[ ${#stale[@]} -eq 1 ]] && echo y || echo ies) untouched for $days+ days:"
    shown=0
    for entry in ${stale[@]+"${stale[@]}"}; do
        (( shown < 10 )) || { echo "  … and $(( ${#stale[@]} - shown )) more"; break; }
        echo "  - $entry"; shown=$((shown + 1))
    done
    echo "  Delete what its work no longer needs; what must stay goes to its own system or the file store a connected scope names (knowledge/exobrain/entities.md § Synthesized, not raw)."
}

# Auto-loaded context (knowledge/exobrain/writing.md § Specs): the
# words a connected agent loads into every session before its first turn — for
# Claude every file the root CLAUDE.md and the generated .claude/CLAUDE.md reach by
# @-import, each counted once; for Codex the generated AGENTS.override.md. Named
# when past the budget: budgets.context_words in this machine's .exobrain.json, else
# in scopes.json, else the default below (knowledge/exobrain/scopes.md § Budgets).
# The total depends on the scopes a machine connects, so a machine may set its own.
# The validator holds each spec file to its own budget at push.
CONTEXT_WORDS_DEFAULT=4000
_ctx_seen=$'\n'; _ctx_total=0
# ctx_walk <file> — add the file's words, then every file its @-import lines reach.
ctx_walk() {
    local f="$1" dir line target
    [[ -f "$f" ]] || return 0
    dir="$(cd "$(dirname "$f")" 2>/dev/null && pwd -P)" || return 0
    f="$dir/$(basename "$f")"
    case "$_ctx_seen" in *$'\n'"$f"$'\n'*) return 0 ;; esac
    _ctx_seen="$_ctx_seen$f"$'\n'
    _ctx_total=$(( _ctx_total + $(wc -w < "$f") ))
    while IFS= read -r line || [[ -n "$line" ]]; do
        [[ "$line" =~ ^@([^[:space:]]+)[[:space:]]*$ ]] || continue
        target="${BASH_REMATCH[1]}"
        case "$target" in "~/"*) target="$HOME/${target#"~/"}" ;; /*) ;; *) target="$dir/$target" ;; esac
        ctx_walk "$target"
    done < "$f"
}
context_report() {
    local budget="" where a config="$here/.exobrain.json"
    [[ -f "$config" ]] || config="$MAIN/.exobrain.json"
    if jq -e '.budgets.context_words != null' "$config" >/dev/null 2>&1; then
        budget="$(jq -r '.budgets.context_words | numbers | select(. >= 1 and . == floor)' "$config" 2>/dev/null)"
        if [[ -n "$budget" ]]; then where="budgets.context_words in this machine's .exobrain.json"
        else echo "⚠ context: budgets.context_words in this machine's .exobrain.json is not a positive whole number — ignored"; fi
    fi
    if [[ -z "$budget" ]]; then
        budget="$(jq -r '.budgets.context_words // empty | numbers' "$MAIN/scopes.json" 2>/dev/null)"
        if [[ -n "$budget" ]]; then where="budgets.context_words in scopes.json"
        else budget=$CONTEXT_WORDS_DEFAULT; where="the default; budgets.context_words in scopes.json, or in this machine's .exobrain.json, sets another"; fi
    fi
    for a in ${agents[@]+"${agents[@]}"}; do
        _ctx_seen=$'\n'; _ctx_total=0
        case "$a" in
            claude) [[ -f "$MAIN/.claude/CLAUDE.md" ]] || continue
                    ctx_walk "$MAIN/CLAUDE.md"; ctx_walk "$MAIN/.claude/CLAUDE.md" ;;
            codex)  [[ -f "$here/AGENTS.override.md" ]] || continue
                    ctx_walk "$here/AGENTS.override.md" ;;
            *)      continue ;;
        esac
        (( _ctx_total > ${budget%.*} )) || continue
        echo "⚠ context: $a auto-loads $_ctx_total words (~$(( _ctx_total * 13 / 10 )) tokens) every session, past the budget of $budget ($where) — trim the specs or the index rows (knowledge/exobrain/writing.md § Specs)"
    done
}

problems=()

# links_fix <agent> — the command that repairs the agent's links: the connector, or
# the worktree linker in a worktree, whose links are its own.
links_fix() {
    if [[ "$1" != openclaw && "$here" != "$MAIN" ]]; then
        printf '%s' "run: cd \"$here\" && scripts/link-worktree.sh"
    else
        printf '%s' "run: scripts/connect-agent.sh $1 --relink"
    fi
}

# check_surface <claude|codex> — what the agent loads from the active checkout: its
# generated context (for Claude, .claude/CLAUDE.md and every file it imports) and a
# real skills directory holding every always-tier skill. A worktree made without
# link-worktree.sh has none of it. One line per agent names all that is missing.
check_surface() {
    local agent="$1" config="$here/.exobrain.json" files f missing="" dir parent
    local leaves_text leaf resolved row name scope owner tier suffix
    local leaves=()
    [[ -f "$config" ]] || config="$MAIN/.exobrain.json"
    case "$agent" in
        claude) files=".claude/CLAUDE.md $(sed -n 's/^@\([^/~[:space:]][^[:space:]]*\)[[:space:]]*$/.claude\/\1/p' "$MAIN/.claude/CLAUDE.md" 2>/dev/null | tr '\n' ' ')" ;;
        codex)  files="AGENTS.override.md" ;;
    esac
    dir="$(skills_dir "$agent")"; parent="$(dirname "$dir")"
    for f in $files; do [[ -s "$here/$f" ]] || missing+=", $f"; done
    [[ -d "$dir" ]] || missing+=", ${dir#"$here"/}/"
    if [[ -L "$parent" || -L "$dir" ]]; then
        problems+=("$agent: skills parent must be a real directory in $here; link individual skill folders")
    fi
    if ! command -v jq >/dev/null 2>&1; then
        problems+=("$agent: cannot verify expected skills without jq")
    elif ! leaves_text="$(jq -r '(.connected_scopes // [])[]' "$config" 2>/dev/null)"; then
        problems+=("$agent: cannot read connected scopes from $config")
    else
        while IFS= read -r leaf; do
            [[ -z "$leaf" ]] || leaves+=("$leaf")
        done <<< "$leaves_text"
        source "$here/scripts/skills-registry.sh"
        if ! resolved="$(skills_resolve "$here" "$agent" ${leaves[@]+"${leaves[@]}"})"; then
            problems+=("$agent: cannot resolve expected skills in $here")
            resolved=""
        fi
        while IFS= read -r row; do
            [[ -n "$row" ]] || continue
            name="${row%%$'\t'*}"; row="${row#*$'\t'}"
            scope="${row%%$'\t'*}"; row="${row#*$'\t'}"
            owner="${row%%$'\t'*}"; row="${row#*$'\t'}"
            tier="${row%%$'\t'*}"
            # A fetched skill may be missing for want of network, which a connect
            # tolerates too.
            [[ "$tier" == always && "$scope" != external ]] || continue
            suffix="$(skills_link_suffix "$scope" "$owner")"
            [[ -s "$dir/${name}${suffix:+.$suffix}/SKILL.md" ]] || missing+=", skill $name"
        done <<< "$resolved"
    fi
    [[ -z "$missing" ]] || problems+=("$agent: missing in $here: ${missing#, } — $(links_fix "$agent")")
}

# 0. The person's clock. An agent's context carries the date but not the time or the
# zone, so this line is what it reads them from when a reply gives a date or a time.
clock_line() {
    local off sign label
    off="$(date +%z)"; sign="${off:0:1}"
    label="UTC$sign$((10#${off:1:2}))"
    [[ "${off:3:2}" != "00" ]] && label+=":${off:3:2}"
    echo "Local time: $(date '+%a %-d %b %Y %H:%M %Z'), $label ($(date -u '+%a %-d %b %H:%M') UTC)"
}
(( CONNECTION_ONLY )) || clock_line

# A scripted session's hook ends here: housekeeping without its report.
if (( SESSION_START && ! CONNECTION_ONLY )) && [[ "${CLAUDE_CODE_ENTRYPOINT:-}" == sdk* ]]; then
    scratch_report >/dev/null
    software_report >/dev/null
    exit 0
fi

# once_a_day <note> [key] — print the note, unless a session start already printed it
# today. Shown notes are kept by checksum (of the key, where the text varies within a
# day) in the main checkout's tmp/, under the day they were shown; a file that cannot
# be written leaves the note printing every time. Without --session-start, always prints.
once_a_day() {
    local note="$1" sum today file="$MAIN/tmp/healthcheck-notes.${AGENT:-all}"
    [[ -n "$note" ]] || return 0
    if (( SESSION_START )); then
        today="$(date +%F)"; sum="$(cksum <<<"${2:-$note}")"
        if [[ "$(head -1 "$file" 2>/dev/null)" == "$today" ]]; then
            grep -qxF -- "$sum" "$file" && return 0
        else
            { mkdir -p "$MAIN/tmp" && echo "$today" > "$file"; } 2>/dev/null
        fi
        { echo "$sum" >> "$file"; } 2>/dev/null
    fi
    printf '%s\n' "$note"
}

# What the agent does with whatever this run reported: the closing line of any output.
AGENT_LINE="  Agent: tell the person what this reports, then carry on with the task — connect-agent.sh and mounts.sh enable are theirs to run, git pull --ff-only in the main checkout is yours, and anything else is fixed only when asked."

# 1. Configured at all?
if [[ ! -f "$MAIN/.exobrain.json" ]]; then
    if (( CONNECTION_ONLY )); then
        echo "exobrain isn't set up in $MAIN (no .exobrain.json) — run: scripts/connect-agent.sh <claude|codex|openclaw>"
        exit 1
    fi
    echo "⚠ exobrain isn't set up in this checkout (no .exobrain.json)."
    echo "  Run: scripts/connect-agent.sh <claude|codex|openclaw>"
    once_a_day "$(compat_due_report)"
    once_a_day "$(security_report)"
    once_a_day "$(scratch_report)"
    echo "$AGENT_LINE"
    exit 0
fi

# A config that is there and cannot be read leaves every reader of it without the
# connected scopes, their validator hooks included.
if command -v jq >/dev/null 2>&1 && [[ -f "$MAIN/scripts/skills-registry.sh" ]] \
   && ( source "$MAIN/scripts/skills-registry.sh"; declare -F config_unreadable >/dev/null && config_unreadable "$MAIN/.exobrain.json" ); then
    echo "⚠ $MAIN/.exobrain.json cannot be read, so this machine's scopes are not connected — fix the file, then run: scripts/connect-agent.sh --relink"
    (( CONNECTION_ONLY )) && exit 1
fi

# 2. Which agents to check — the named one, else every connected agent.
agents=()
if [[ -n "$AGENT" ]]; then
    agents=("$AGENT")
else
    for a in claude codex openclaw; do
        connected "$a" && agents+=("$a")
    done
fi

if [[ ${#agents[@]} -eq 0 ]]; then
    if (( CONNECTION_ONLY )); then
        echo "no agent is connected in $MAIN — run: scripts/connect-agent.sh <claude|codex|openclaw>"
        exit 1
    fi
    echo "⚠ exobrain is configured but no agent is connected here."
    echo "  Run: scripts/connect-agent.sh <claude|codex|openclaw>"
    once_a_day "$(compat_due_report)"
    once_a_day "$(security_report)"
    once_a_day "$(scratch_report)"
    echo "$AGENT_LINE"
    exit 0
fi

# 3. Per agent: connected? then check its links for staleness.
for a in ${agents[@]+"${agents[@]}"}; do
    if ! connected "$a"; then
        problems+=("$a: not connected — run: scripts/connect-agent.sh $a")
        continue
    fi
    td="$(target_dir "$a")"
    [[ "$a" == openclaw ]] || check_surface "$a"
    # Dangling symlinks among the linked skills/sidecars = stale links (a
    # skills.json change without a relink, a moved source, a partial relink).
    broken="$(find -L "$(skills_dir "$a")" "$td" -maxdepth 1 -type l 2>/dev/null | wc -l | tr -d ' ')"
    if [[ "${broken:-0}" -gt 0 ]]; then
        problems+=("$a: $broken stale link(s) under $td — $(links_fix "$a")")
    fi
done

# The main checkout's credentials and configuration, which the worktree linker brings.
# Not a connection problem, so it holds up no land.
if (( ! CONNECTION_ONLY )) && [[ "$here" != "$MAIN" ]]; then
    unlinked=""
    for f in .env .exobrain.json; do
        [[ -e "$MAIN/$f" && ! -e "$here/$f" ]] && unlinked+=", $f"
    done
    [[ -z "$unlinked" ]] || problems+=("worktree: missing in $here: ${unlinked#, } — run: cd \"$here\" && scripts/link-worktree.sh")
fi

if (( CONNECTION_ONLY )); then
    (( ${#problems[@]} == 0 )) && exit 0
    printf '%s\n' ${problems[@]+"${problems[@]}"}
    exit 1
fi

# fetch_age_s <git-common-dir> — seconds since origin was last fetched into that
# repository (FETCH_HEAD's mtime); a very large number when it never was.
fetch_age_s() {
    local now last=0
    now="$(date +%s)"; [[ "$now" =~ ^[0-9]+$ ]] || now=0
    if [[ -f "$1/FETCH_HEAD" ]]; then
        last="$(stat -c %Y "$1/FETCH_HEAD" 2>/dev/null || stat -f %m "$1/FETCH_HEAD" 2>/dev/null || echo 0)"
    fi
    [[ "$last" =~ ^[0-9]+$ ]] || last=0
    echo $(( now - last ))
}

# bounded_fetch <checkout> <git-common-dir> — fetch origin, throttled (skipped if
# it was fetched in the last 5 min) and bounded by a watchdog that kills it after
# 6s, so a slow or absent network degrades to silence instead of blocking startup.
# Returns 0 when fresh or fetched, 1 when the fetch failed or timed out.
bounded_fetch() {
    local dir="$1" gd="$2" fpid wpid status
    (( $(fetch_age_s "$gd") > 300 )) || return 0
    git -C "$dir" fetch --quiet origin >/dev/null 2>&1 &
    fpid=$!
    { sleep 6; kill "$fpid"; } >/dev/null 2>&1 &
    wpid=$!
    wait "$fpid" 2>/dev/null && status=0 || status=1
    kill "$wpid" 2>/dev/null || true
    wait "$wpid" 2>/dev/null || true
    return $status
}

# 4. Trunk freshness (advisory): is the MAIN checkout behind its upstream?
# Inform only — never pull.
fresh=""
branch="$(git -C "$MAIN" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
upstream="$(git -C "$MAIN" rev-parse --abbrev-ref --symbolic-full-name '@{upstream}' 2>/dev/null || true)"
if [[ -n "$branch" && -n "$upstream" ]]; then
    bounded_fetch "$MAIN" "$common" || true
    behind="$(git -C "$MAIN" rev-list --count "HEAD..$upstream" 2>/dev/null || echo 0)"
    [[ "$behind" =~ ^[0-9]+$ ]] || behind=0
    (( behind > 0 )) && fresh="$branch is $behind commit(s) behind $upstream — run: git pull --ff-only (in the main checkout)"
fi

# 5. Mounts (advisory): is each mount this machine enabled present, on its
# default branch, clean, and current with its origin? The same bounded fetch
# refreshes what "current" means; nothing is pulled or reset — sync is
# scripts/mounts.sh, and anything it would not touch is only reported. A mount
# whose last successful fetch is over a day old is reported as possibly stale.
# The checkout is also read against the mount's charter: a domain outside the
# charter's holds, a held domain it lacks, framework files (a mount is a
# content-only repository), and a never.policy file it lacks are each named. The
# charters are mounts.json read with the main checkout's local/mounts.json.
mount_notes=()
if [[ -f "$here/scripts/skills-registry.sh" ]] && command -v jq >/dev/null 2>&1 \
   && ( source "$here/scripts/skills-registry.sh" && mounts_declared "$here" ); then
    source "$here/scripts/skills-registry.sh"
    while IFS=$'\x1f' read -r m_name _ _ _ m_holds; do
        [[ -n "$m_name" ]] && mount_name_ok "$m_name" || continue
        mount_enabled "$here" "$m_name" || continue
        m_dir="$(mount_dir "$here" "$m_name")"
        if ! git -C "$m_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
            mount_notes+=("$m_name: enabled, but no checkout at $m_dir — run: scripts/mounts.sh enable $m_name")
            continue
        fi
        while IFS=' ' read -r d_kind d_name; do
            [[ -n "$d_kind" ]] || continue
            case "$d_kind" in
                unheld)  mount_notes+=("$m_name: knowledge/$d_name in the checkout is outside the charter's holds — not indexed") ;;
                missing) mount_notes+=("$m_name: held domain '$d_name' has no README in the checkout") ;;
            esac
        done < <(mount_charter_drift "$m_dir" "$m_holds")
        if mount_has_framework "$m_dir"; then
            mount_notes+=("$m_name: the checkout carries framework files (AGENTS.md, scripts/, skills/, people/, tools/) — a mount is a content-only repository")
        fi
        m_pol="$(mount_never_policy "$here" "$m_name")"
        if [[ -n "$m_pol" && ! -s "$m_dir/$m_pol" ]]; then
            mount_notes+=("$m_name: the charter's never.policy, $m_pol, is not in the checkout — the authoring review judges by the never-topics alone")
        fi
        m_gd="$(git -C "$m_dir" rev-parse --absolute-git-dir 2>/dev/null)"
        bounded_fetch "$m_dir" "$m_gd" && m_fetched=true || m_fetched=false
        m_age="$(mount_fetched_age "$m_dir")"
        if [[ -z "$m_age" ]] && ! $m_fetched; then
            mount_notes+=("$m_name: origin unreachable and never fetched — its knowledge may be stale")
        elif [[ -n "$m_age" ]] && (( m_age > 86400 )); then
            mount_notes+=("$m_name: last fetched from origin $(( m_age / 86400 )) day(s) ago — its knowledge may be stale; run: scripts/mounts.sh sync $m_name")
        fi
        m_def="$(git -C "$m_dir" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
        m_def="${m_def#origin/}"
        if [[ -z "$m_def" ]]; then
            for c in main trunk master; do
                if git -C "$m_dir" rev-parse --verify --quiet "refs/remotes/origin/$c" >/dev/null; then m_def="$c"; break; fi
            done
        fi
        [[ -n "$m_def" ]] || { mount_notes+=("$m_name: origin's default branch unknown — run: scripts/mounts.sh sync $m_name"); continue; }
        m_br="$(git -C "$m_dir" symbolic-ref --quiet --short HEAD 2>/dev/null || echo "detached HEAD")"
        if [[ "$m_br" != "$m_def" ]]; then
            mount_notes+=("$m_name: $m_dir is on $m_br, not $m_def — sync leaves it as is")
            continue
        fi
        if [[ -n "$(git -C "$m_dir" status --porcelain --untracked-files=no 2>/dev/null)" ]]; then
            mount_notes+=("$m_name: uncommitted changes in $m_dir — change a mount through its own worktree and land")
            continue
        fi
        read -r m_ahead m_behind < <(git -C "$m_dir" rev-list --left-right --count "HEAD...origin/$m_def" 2>/dev/null || echo "0 0")
        if (( m_ahead > 0 )); then
            mount_notes+=("$m_name: $m_ahead local commit(s) on $m_def not on origin — sync leaves it as is")
        elif (( m_behind > 0 )); then
            mount_notes+=("$m_name: $m_behind commit(s) behind origin/$m_def — run: scripts/mounts.sh sync $m_name")
        fi
    done < <(mounts_list "$here")
fi

# Output — connection problems, the freshness advisory, mount notes, due compat shims,
# security findings, programs behind, stale scratch and an oversized context are
# independent; print whichever fired, else (verbose) the all-clear.
compat="$(once_a_day "$(compat_due_report)")"
security="$(once_a_day "$(security_report)")"
software="$(once_a_day "$(software_report)")"
scratch="$(once_a_day "$(scratch_report)")"
context="$(once_a_day "$(context_report)" context)"
mount_due=()
for p in ${mount_notes[@]+"${mount_notes[@]}"}; do
    [[ -z "$(once_a_day "$p")" ]] || mount_due+=("$p")
done

if [[ ${#problems[@]} -gt 0 ]]; then
    echo "⚠ exobrain connection needs attention:"
    for p in ${problems[@]+"${problems[@]}"}; do echo "  - $p"; done
    echo "  Suggestions only — connect-agent.sh is run by you, the human, not the agent."
fi

[[ -n "$fresh" ]] && echo "⚠ $fresh"
if [[ ${#mount_due[@]} -gt 0 ]]; then
    echo "⚠ mount(s) need attention:"
    for p in ${mount_due[@]+"${mount_due[@]}"}; do echo "  - $p"; done
fi
[[ -n "$compat" ]] && echo "$compat"
[[ -n "$security" ]] && echo "$security"
[[ -n "$software" ]] && echo "$software"
[[ -n "$scratch" ]] && echo "$scratch"
[[ -n "$context" ]] && echo "$context"

if [[ ${#problems[@]} -eq 0 && -z "$fresh" && ${#mount_due[@]} -eq 0 && -z "$compat" && -z "$security" && -z "$software" && -z "$scratch" && -z "$context" ]]; then
    $VERBOSE && echo "✓ exobrain: ${agents[*]} connected and linked ($here), trunk current ($MAIN)."
else
    echo "$AGENT_LINE"
fi
exit 0
