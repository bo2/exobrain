#!/usr/bin/env bash
# unit suite — deterministic tests of this instance's framework machinery.
#
#   run.sh --list                          # list harnesses + what each covers
#   run.sh                                 # every harness
#   run.sh --harnesses connect-agent       # selected harnesses (comma-separated)
#   run.sh --affected main                 # the harnesses a change against <base> can reach
#   run.sh --list --affected main          # which those are, without running them
#   run.sh --filter seed_scope             # pass a name filter through to each harness
#   run.sh --jobs 1                        # one harness at a time (default: half the cores, 8 at most)
#   run.sh -h|--help
#
# A harness is a test-<name>.sh beside what it tests, and the runner discovers it:
# this suite's own unit/ for the framework scripts, <skill>/tests/unit/ for a skill's
# own code, <scope>/tests/unit/ for a scope's (the root's included). Its "# covers:"
# line, among its first five, says what it tests and is what --list prints.
#
# Hermetic and free: each harness builds fake exobrains in temp dirs and calls the
# scripts under test directly. No agent CLI, no network, no credentials,
# no usage — so unlike the behavior/ and onboarding/ suites this one is safe to run
# on every change to the machinery it covers.
#
# Harnesses run side by side, each in temp dirs of its own, and print in discovery order,
# each one whole. A harness that ends without reporting an exit code counts as failed.
# A long harness with a "# shards: <n>" line among its first five is started n times at
# once with UNIT_SHARD=<k>/<n>, and its run_test runs every n-th test from the k-th; the
# parts together run each test once and count as one harness.
#
# --affected <base> runs the harnesses a change can reach: of what the branch changes
# (its commits since <base> and the working tree, scripts/changed-paths.sh), each
# harness it edits and each harness naming a changed file (or importing a changed
# Python module). A harness copies or calls what it tests by name; a script reached
# only through another is not followed, since every script mentions others in text.
# Markdown and workspaces/ name no harness's code. It runs every harness when it
# cannot tell: a change to a non-harness file in a harness directory (this runner
# included), nothing changed outside Markdown and workspaces/, or no harness reached.
# Exit: 0 all passed | 1 some failed | 2 harness error.
set -uo pipefail

# A caller's opt-out (land.sh run with the review skipped) must not reach the
# harnesses that test the review gate itself.
unset EXOBRAIN_SKIP_AUTHORING_REVIEW
# Nor may the mark of a background land: a harness that starts a land of its own would
# have it run in the foreground.
unset EXOBRAIN_LAND_DETACHED
# Set per part below; one inherited from an outer run would drop tests silently.
unset UNIT_SHARD
# A harness that runs the real exobrain-healthcheck.sh resolves the main checkout from a
# worktree, and the healthcheck deletes its stale tmp/ scratch: no harness deletes it.
export EXOBRAIN_SCRATCH_PRUNE=0
# Harnesses point HOME at temp dirs. A `git` on PATH that is a wrapper finding the real
# binary under $HOME then fails every git call, so git's own binary goes first on PATH.
GIT_SHIM_DIR=""
if real_git="$(git --exec-path 2>/dev/null)/git" && [ -x "$real_git" ]; then
    GIT_SHIM_DIR="$(mktemp -d)"
    ln -s "$real_git" "$GIT_SHIM_DIR/git"
    export PATH="$GIT_SHIM_DIR:$PATH"
fi
RUN_DIR=""; POOL=""
cleanup() {
    [[ -z "$POOL" ]] || kill "$POOL" 2>/dev/null
    rm -rf ${GIT_SHIM_DIR:+"$GIT_SHIM_DIR"} ${RUN_DIR:+"$RUN_DIR"}
}
trap cleanup EXIT
trap 'exit 130' INT TERM

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTANCE_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"   # repo root: unit→exobrain-tests→skills→root

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

# harness_covers <path> — the "# covers:" line among the harness's first five,
# else empty.
harness_covers() { awk 'NR <= 5 && sub(/^# covers: /, "") { print; exit }' "$1"; }

# harness_shards <path> — the number on its "# shards:" line, else 1.
harness_shards() { awk 'NR <= 5 && /^# shards: [1-9][0-9]*$/ { print $3; f = 1; exit } END { if (!f) print 1 }' "$1"; }

# harness_dirs — every directory holding harnesses: this suite's own, then each
# tests/unit/ of the root, of a scope (a directory holding an AGENTS.md), or of a
# skill (a directory under a skills/). The walk never enters cloned repositories,
# scratch, or generated agent surfaces.
harness_dirs() {
    printf '%s\n' "$SCRIPT_DIR"
    find "$INSTANCE_DIR" \( -name .git -o -name src -o -name .src -o -name tmp -o -name _cache \
            -o -name node_modules -o -name .claude -o -name .agents -o -name .codex \) -prune \
        -o -type d -path '*/tests/unit' -print 2>/dev/null \
    | while IFS= read -r d; do
        owner="$(dirname "$(dirname "$d")")"
        if [[ "$owner" == "$INSTANCE_DIR" || -f "$owner/AGENTS.md" || "$(basename "$(dirname "$owner")")" == skills ]]; then
            printf '%s\n' "$d"
        fi
    done | sort
}

# HARNESSES — "name|path|covers", one row per test-<name>.sh found.
HARNESSES=""
while IFS= read -r d; do
    for f in "$d"/test-*.sh; do
        [[ -f "$f" ]] || continue
        name="${f##*/test-}"; name="${name%.sh}"
        covers="$(harness_covers "$f")"
        HARNESSES+="$name|$f|${covers:-${f#"$INSTANCE_DIR"/}}"$'\n'
    done
done < <(harness_dirs)

# default_jobs — half the cores, between 1 and 8: a harness forks constantly, and the
# machine is somebody's while the suite runs.
default_jobs() {
    local n; n="$(getconf _NPROCESSORS_ONLN 2>/dev/null)"
    [[ "$n" =~ ^[0-9]+$ ]] || n=2
    n=$(( n / 2 )); (( n >= 1 )) || n=1; (( n <= 8 )) || n=8
    echo "$n"
}

SEL=""; FILTER=""; LIST=0; AFFECTED=""; JOBS="$(default_jobs)"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --harnesses)   SEL="$2"; shift 2 ;;
        --harnesses=*) SEL="${1#*=}"; shift ;;
        --filter)      FILTER="$2"; shift 2 ;;
        --filter=*)    FILTER="${1#*=}"; shift ;;
        --list)        LIST=1; shift ;;
        --jobs)        JOBS="${2:-}"; shift; shift ;;
        --jobs=*)      JOBS="${1#*=}"; shift ;;
        --affected)    AFFECTED="${2:-}"; [[ -n "$AFFECTED" ]] || { echo "--affected needs a base ref" >&2; exit 2; }; shift 2 ;;
        --affected=*)  AFFECTED="${1#*=}"; shift ;;
        -h|--help)     grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)             echo "unknown argument: $1" >&2; exit 2 ;;
    esac
done

[[ "$JOBS" =~ ^[1-9][0-9]*$ ]] || { echo "--jobs needs a whole number, 1 or more" >&2; exit 2; }

# affected_harnesses <base> — the comma-separated harness names the change against
# <base> can reach, or nothing (and the reason on stderr) when every harness should run.
affected_harnesses() {
    local base="$1" p harness_paths harness_dirs_rel stem d
    harness_paths="$(cut -d'|' -f2 <<< "$HARNESSES" | sed "s#^$INSTANCE_DIR/##")"
    harness_dirs_rel="$(harness_dirs | sed "s#^$INSTANCE_DIR/##")"
    local names_f mods_f; names_f="$(mktemp)"; mods_f="$(mktemp)"
    local -a changed=()
    while IFS= read -r -d '' p; do changed+=("$p"); done \
        < <(bash "$INSTANCE_DIR/scripts/changed-paths.sh" "$INSTANCE_DIR" "$base" 2>/dev/null)
    for p in ${changed[@]+"${changed[@]}"}; do
        d="${p%/*}"; [[ "$d" == "$p" ]] && d="."
        if grep -qxF "$d" <<< "$harness_dirs_rel" && ! grep -qxF "$p" <<< "$harness_paths"; then
            echo "$p is shared by the harnesses" >&2; rm -f "$names_f" "$mods_f"; return 0
        fi
        [[ "$p" == *.md || "$p" == workspaces/* ]] && continue
        printf '%s\n' "${p##*/}" >> "$names_f"
        if [[ "$p" == *.py ]]; then stem="${p##*/}"; printf '(import|from)[[:space:]]+%s([^[:alnum:]_]|$)\n' "${stem%.py}" >> "$mods_f"; fi
    done
    [[ -s "$names_f" ]] || { echo "no changed path but Markdown or a workspace" >&2; rm -f "$names_f" "$mods_f"; return 0; }
    # A harness the change edits, or one that names a changed file (or imports a changed module).
    local names="" name path covers rel
    while IFS='|' read -r name path covers; do
        [[ -n "$name" ]] || continue
        rel="${path#"$INSTANCE_DIR"/}"
        if printf '%s\n' ${changed[@]+"${changed[@]}"} | grep -qxF "$rel" \
            || grep -qF -f "$names_f" "$path" 2>/dev/null \
            || { [[ -s "$mods_f" ]] && grep -qE -f "$mods_f" "$path" 2>/dev/null; }; then
            names+="${names:+,}$name"
        fi
    done <<< "$HARNESSES"
    rm -f "$names_f" "$mods_f"
    [[ -n "$names" ]] || { echo "no harness names a changed file" >&2; return 0; }
    printf '%s\n' "$names"
}

if [[ -n "$AFFECTED" && -z "$SEL" ]]; then
    total="$(grep -c '|' <<< "$HARNESSES")"
    why="$(mktemp)"; SEL="$(affected_harnesses "$AFFECTED" 2>"$why")"
    if [[ -n "$SEL" ]]; then
        printf "${DIM}--affected %s: %d of %d harnesses${RESET}\n" "$AFFECTED" "$(tr ',' '\n' <<< "$SEL" | grep -c .)" "$total"
    else
        printf "${DIM}--affected %s: all %d harnesses (%s)${RESET}\n" "$AFFECTED" "$total" "$(cat "$why")"
    fi
    rm -f "$why"
fi

if [[ $LIST -eq 1 ]]; then
    printf "${BOLD}unit harnesses${RESET}\n\n"
    while IFS='|' read -r name path covers; do
        [[ -n "$name" ]] || continue
        [[ -z "$SEL" || " ${SEL//,/ } " == *" $name "* ]] || continue
        printf "  %-18s %s\n" "$name" "$covers"
        printf "  %-18s ${DIM}%s${RESET}\n" "" "${path#"$INSTANCE_DIR"/}"
    done <<< "$HARNESSES"
    exit 0
fi

# A selection naming something that doesn't exist is a harness error, not a pass:
# a typo'd --harnesses must never look like a clean run.
if [[ -n "$SEL" ]]; then
    for want in ${SEL//,/ }; do
        grep -q "^$want|" <<< "$HARNESSES" || { echo "unknown harness: $want" >&2; exit 2; }
    done
fi

printf "${BOLD}exobrain-tests / unit${RESET}  ${DIM}%s${RESET}\n\n" "$INSTANCE_DIR"

ran=0; failed=0; FAILED_NAMES=(); NAMES=(); PATHS=(); COVERS=()
while IFS='|' read -r name path covers; do
    [[ -n "$name" ]] || continue
    if [[ -n "$SEL" ]]; then
        [[ " ${SEL//,/ } " == *" $name "* ]] || continue
    fi
    NAMES+=("$name"); PATHS+=("$path"); COVERS+=("$covers")
done <<< "$HARNESSES"
if [[ ${#NAMES[@]} -eq 0 ]]; then echo "no harnesses selected" >&2; exit 2; fi

# The pool: xargs keeps JOBS parts going, the harnesses that split themselves first since
# they are the long ones. Each part writes <n>.<k>.log and, once it has ended, <n>.<k>.rc.
# The loop below prints the harnesses in order, waiting for the one that is next.
RUN_DIR="$(mktemp -d)" || exit 2
SHARDS=(); : > "$RUN_DIR/long"; : > "$RUN_DIR/short"
for (( i = 0; i < ${#NAMES[@]}; i++ )); do
    n="$(harness_shards "${PATHS[$i]}")"; SHARDS+=("$n")
    q=short; (( n > 1 )) && q=long
    for (( k = 1; k <= n; k++ )); do printf '%s\0%s\0%s\0' "$i.$k" "${PATHS[$i]}" "$k/$n"; done >> "$RUN_DIR/$q"
done
cat "$RUN_DIR/long" "$RUN_DIR/short" > "$RUN_DIR/queue"
RUN_DIR="$RUN_DIR" FILTER="$FILTER" xargs -0 -n 3 -P "$JOBS" bash -c '
    [[ "$3" == 1/1 ]] || export UNIT_SHARD="$3"
    bash "$2" ${FILTER:+"$FILTER"} > "$RUN_DIR/$1.log" 2>&1 < /dev/null
    echo $? > "$RUN_DIR/$1.part"; mv "$RUN_DIR/$1.part" "$RUN_DIR/$1.rc"
' harness < "$RUN_DIR/queue" &
POOL=$!

for (( i = 0; i < ${#NAMES[@]}; i++ )); do
    printf "${DIM}── %s  (%s)${RESET}\n" "${COVERS[$i]}" "${PATHS[$i]#"$INSTANCE_DIR"/}"
    ok=1
    for (( k = 1; k <= SHARDS[i]; k++ )); do
        part="$RUN_DIR/$i.$k"
        while [[ ! -f "$part.rc" ]] && kill -0 "$POOL" 2>/dev/null; do sleep 0.1; done
        [[ ! -f "$part.log" ]] || cat "$part.log"
        rc="$(cat "$part.rc" 2>/dev/null)"
        [[ -n "$rc" ]] || echo "the harness ended without an exit code"
        [[ "$rc" == 0 ]] || ok=0
    done
    if (( ! ok )); then failed=$((failed + 1)); FAILED_NAMES+=("${NAMES[$i]}"); fi
    ran=$((ran + 1)); echo ""
done
wait "$POOL" 2>/dev/null; POOL=""

plural=""; [[ $ran -ne 1 ]] && plural="es"
if [[ $failed -gt 0 ]]; then
    printf "${RED}${BOLD}%d/%d harness%s failed${RESET}: %s\n" "$failed" "$ran" "$plural" ${FAILED_NAMES[*]+"${FAILED_NAMES[*]}"}
    exit 1
fi
printf "${GREEN}${BOLD}All %d harness%s passed${RESET}\n" "$ran" "$plural"
exit 0
