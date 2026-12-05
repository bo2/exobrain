#!/usr/bin/env bash
# unit suite — deterministic tests of this instance's framework machinery.
#
#   run.sh --list                          # list harnesses + what each covers
#   run.sh                                 # every harness
#   run.sh --harnesses connect-agent       # selected harnesses (comma-separated)
#   run.sh --filter seed_scope             # pass a name filter through to each harness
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
# Exit: 0 all passed | 1 some failed | 2 harness error.
set -uo pipefail

# A caller's opt-out (persist.sh run with the review skipped) must not reach the
# harnesses that test the review gate itself.
unset EXOBRAIN_SKIP_AUTHORING_REVIEW

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
INSTANCE_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"   # repo root: unit→exobrain-tests→skills→root

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

# harness_covers <path> — the "# covers:" line among the harness's first five,
# else empty.
harness_covers() { awk 'NR <= 5 && sub(/^# covers: /, "") { print; exit }' "$1"; }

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

SEL=""; FILTER=""; LIST=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --harnesses)   SEL="$2"; shift 2 ;;
        --harnesses=*) SEL="${1#*=}"; shift ;;
        --filter)      FILTER="$2"; shift 2 ;;
        --filter=*)    FILTER="${1#*=}"; shift ;;
        --list)        LIST=1; shift ;;
        -h|--help)     grep '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *)             echo "unknown argument: $1" >&2; exit 2 ;;
    esac
done

if [[ $LIST -eq 1 ]]; then
    printf "${BOLD}unit harnesses${RESET}\n\n"
    while IFS='|' read -r name path covers; do
        [[ -n "$name" ]] || continue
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

ran=0; failed=0; FAILED_NAMES=()
while IFS='|' read -r name path covers; do
    [[ -n "$name" ]] || continue
    if [[ -n "$SEL" ]]; then
        [[ " ${SEL//,/ } " == *" $name "* ]] || continue
    fi
    printf "${DIM}── %s  (%s)${RESET}\n" "$covers" "${path#"$INSTANCE_DIR"/}"
    if bash "$path" ${FILTER:+"$FILTER"}; then :; else
        failed=$((failed + 1)); FAILED_NAMES+=("$name")
    fi
    ran=$((ran + 1)); echo ""
done <<< "$HARNESSES"

if [[ $ran -eq 0 ]]; then echo "no harnesses selected" >&2; exit 2; fi
plural=""; [[ $ran -ne 1 ]] && plural="es"
if [[ $failed -gt 0 ]]; then
    printf "${RED}${BOLD}%d/%d harness%s failed${RESET}: %s\n" "$failed" "$ran" "$plural" ${FAILED_NAMES[*]+"${FAILED_NAMES[*]}"}
    exit 1
fi
printf "${GREEN}${BOLD}All %d harness%s passed${RESET}\n" "$ran" "$plural"
exit 0
