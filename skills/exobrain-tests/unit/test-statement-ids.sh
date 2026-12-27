#!/usr/bin/env bash
# covers: scripts/statement-ids.py and its check in validate-exobrain.sh — an ID that two statements carry, a pointer to an ID that none carries, what is not read (captures, the settled ledger, a timeline, a fenced block, the docs' example), the refs and new commands
# test-statement-ids.sh — tests for scripts/statement-ids.py. Each test builds a small
# made-up tree (a garden, a workshop) in a temp dir and runs the script on it: no real
# page, no agent, no network.
#
#   skills/exobrain-tests/unit/test-statement-ids.sh            # run all
#   skills/exobrain-tests/unit/test-statement-ids.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
IDS="$REPO_DIR/scripts/statement-ids.py"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-58s${RESET} " "$name"
    TEST_DIR="$(cd "$(mktemp -d)" && pwd -P)"
    ( set -e; "$@" ) >"$TEST_DIR/.out" 2>&1
    local rc=$?
    if [[ $rc -eq 0 ]]; then
        TESTS_PASSED=$((TESTS_PASSED + 1)); printf "${GREEN}ok${RESET}\n"
    else
        TESTS_FAILED=$((TESTS_FAILED + 1)); FAILURES+=("$name"); printf "${RED}FAILED${RESET}\n"
        sed 's/^/    /' "$TEST_DIR/.out" | tail -25
    fi
    rm -rf "$TEST_DIR"
}

die() { echo "assert: $*"; exit 1; }
has()  { grep -qF -- "$2" "$1" || { cat "$1"; die "$1 lacks: $2"; }; }
lacks() { ! grep -qF -- "$2" "$1" || { cat "$1"; die "$1 has: $2"; }; }
eq() { [[ "$1" == "$2" ]] || die "${3:-value}: got '$1', expected '$2'"; }

# A sound tree: two statements with an ID, one after its bracket's other entry, and a page
# that points to one of them.
make_tree() {
    local r="$TEST_DIR/repo"
    mkdir -p "$r/knowledge/garden/_meta" "$r/knowledge/garden/_raw" "$r/knowledge/workshop"
    printf '# Hours\n\nThe gate closes at 18:00 on weekdays (`#hq7ma`).\n' >"$r/knowledge/garden/hours.md"
    printf '# Staffing\n\nThe evening shift ends half an hour after closing (see `#hq7ma`).\n' >"$r/knowledge/garden/staffing.md"
    printf '# Lathe\n\nThe lathe is serviced each March (Source: the invoice · `#bq3xw`).\n' >"$r/knowledge/workshop/lathe.md"
    echo "$r"
}

test_a_sound_tree_has_nothing_to_report() {
    local r; r="$(make_tree)"
    eq "$(python3 "$IDS" check "$r")" "" "output"
}

test_an_id_two_statements_carry_is_reported() {
    local r; r="$(make_tree)"
    printf '# Beds\n\nThe north bed holds brassicas (`#hq7ma`).\n' >"$r/knowledge/garden/beds.md"
    python3 "$IDS" check "$r" >"$TEST_DIR/o"
    has "$TEST_DIR/o" '`#hq7ma` is carried by two statements (also knowledge/garden/beds.md:3)'
    eq "$(wc -l <"$TEST_DIR/o" | tr -d ' ')" 1 "lines"
}

test_a_pointer_to_no_statement_is_reported() {
    local r; r="$(make_tree)"
    printf '# Hours\n\nThe gate closes at dusk.\n' >"$r/knowledge/garden/hours.md"
    python3 "$IDS" check "$r" >"$TEST_DIR/o"
    has "$TEST_DIR/o" 'knowledge/garden/staffing.md:3: points to `#hq7ma`, which no statement carries'
}

test_an_id_outside_a_bracket_points_too() {
    local r; r="$(make_tree)"
    printf '# Notes\n\nThe closing time is statement `#zz9zz`.\n' >"$r/knowledge/garden/notes.md"
    python3 "$IDS" check "$r" >"$TEST_DIR/o"
    has "$TEST_DIR/o" 'knowledge/garden/notes.md:3: points to `#zz9zz`'
}

test_every_id_after_a_see_points() {
    local r; r="$(make_tree)"
    printf '# Staffing\n\nThe shift follows the gate and the lathe (see `#hq7ma` and `#bq3xw`).\n' >"$r/knowledge/garden/staffing.md"
    eq "$(python3 "$IDS" check "$r")" "" "output"
}

test_what_is_not_read() {
    local r; r="$(make_tree)"
    printf '# Capture\n\nAn old line (`#hq7ma`), and a pointer (see `#qq2qq`).\n' >"$r/knowledge/garden/_raw/capture.md"
    printf '# Settled conflicts\n\n- **2026-12-01, the gate.** Kept: 18:00. Removed: "17:00 (`#rr3rr`)" (`hours.md`). Why: the notice. By: agent.\n' >"$r/knowledge/garden/_meta/settled.md"
    printf '# Timeline\n\n| 2026-12-01 | ana | Dropped (see `#tt4tt`) |\n' >"$r/knowledge/garden/TIMELINE.md"
    printf '# Format\n\n```markdown\nA line (see `#uu5uu`).\n```\n\nThe example is `#k3f9q`, pointed to as (see `#k3f9q`).\n' >"$r/knowledge/garden/format.md"
    eq "$(python3 "$IDS" check "$r")" "" "output"
}

test_a_channel_name_is_no_id() {
    local r; r="$(make_tree)"
    printf '# Channels\n\nAsk in `#opers` or `#plots` (the letters o and l are in no ID).\n' >"$r/knowledge/garden/channels.md"
    eq "$(python3 "$IDS" check "$r")" "" "output"
}

test_refs_lists_the_statement_and_what_points_to_it() {
    local r; r="$(make_tree)"
    python3 "$IDS" refs hq7ma "$r" >"$TEST_DIR/o"; eq "$?" 0 "exit"
    has "$TEST_DIR/o" "carried by knowledge/garden/hours.md:3"
    has "$TEST_DIR/o" "pointed to from knowledge/garden/staffing.md:3"
    python3 "$IDS" refs '#zz9zz' "$r" >"$TEST_DIR/o" 2>&1 && die "exit 0 for an ID nothing carries"
    has "$TEST_DIR/o" 'no statement carries `#zz9zz`'
}

test_new_gives_an_unused_id_of_the_right_shape() {
    local r; r="$(make_tree)"
    local i; i="$(python3 "$IDS" new "$r")"
    [[ "$i" =~ ^\`#[abcdefghjkmnpqrstuvwxyz][abcdefghjkmnpqrstuvwxyz23456789]{4}\`$ ]] || die "shape: $i"
    [[ "$i" != '`#hq7ma`' && "$i" != '`#bq3xw`' && "$i" != '`#k3f9q`' ]] || die "an ID in use: $i"
}

test_the_validator_records_what_the_check_finds() {
    local r; r="$(make_tree)"
    mkdir -p "$r/scripts"
    cp "$REPO_DIR/scripts/validate-exobrain.sh" "$REPO_DIR/scripts/statement-ids.py" "$REPO_DIR/scripts/changed-paths.sh" "$r/scripts/"
    printf '# Hours\n\nThe gate closes at dusk.\n' >"$r/knowledge/garden/hours.md"
    ( cd "$r" && git init -q -b main && git -c user.email=t@example.test -c user.name=test add -A && git -c user.email=t@example.test -c user.name=test commit -qm init )
    ( cd "$r" && bash scripts/validate-exobrain.sh ) >"$TEST_DIR/o" 2>&1 || true
    has "$TEST_DIR/o" 'statement ID — knowledge/garden/staffing.md:3: points to `#hq7ma`, which no statement carries'
}

run_test "a sound tree has nothing to report"                  test_a_sound_tree_has_nothing_to_report
run_test "an ID two statements carry is reported"              test_an_id_two_statements_carry_is_reported
run_test "a pointer to no statement is reported"               test_a_pointer_to_no_statement_is_reported
run_test "an ID outside a bracket points too"                  test_an_id_outside_a_bracket_points_too
run_test "every ID after a see points"                         test_every_id_after_a_see_points
run_test "what is not read"                                    test_what_is_not_read
run_test "a channel name is no ID"                             test_a_channel_name_is_no_id
run_test "refs lists the statement and what points to it"      test_refs_lists_the_statement_and_what_points_to_it
run_test "new gives an unused ID of the right shape"           test_new_gives_an_unused_id_of_the_right_shape
run_test "the validator records what the check finds"          test_the_validator_records_what_the_check_finds

echo
if [[ $TESTS_FAILED -eq 0 ]]; then
    printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
else
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" "${FAILURES[*]+"${FAILURES[*]}"}"
    exit 1
fi
