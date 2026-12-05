#!/usr/bin/env bash
# covers: the clock line in exobrain-healthcheck.sh (local date, time, zone, and offset with the UTC time beside it, on every run)
# test-healthcheck-clock.sh — the clock line exobrain-healthcheck.sh prints first on
# every run: the machine's local date, time, and zone, its UTC offset, and the UTC
# time beside it — whole-hour, half-hour, negative, and zero offsets, and on the
# early exits (no .exobrain.json) as well as a full run.
#
#   skills/exobrain-tests/unit/test-healthcheck-clock.sh            # run all
#   skills/exobrain-tests/unit/test-healthcheck-clock.sh <pattern>  # filter by name
#
# Each test builds a fake exobrain in a system temp dir (outside any git repository,
# so the healthcheck's MAIN resolves to the fixture) and pins TZ to a zone without
# daylight saving time, so the expected offset never moves.

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
SCRIPTS_DIR="$REPO_DIR/scripts"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-52s${RESET} " "$name"
    TEST_DIR="$(mktemp -d)"
    trap 'rm -rf "$TEST_DIR"' RETURN
    local output
    if output=$("$@" 2>&1); then
        TESTS_PASSED=$((TESTS_PASSED + 1)); printf "${GREEN}PASS${RESET}\n"
    else
        TESTS_FAILED=$((TESTS_FAILED + 1)); FAILURES+=("$name"); printf "${RED}FAIL${RESET}\n"
        echo "$output" | sed 's/^/    /'
    fi
}

assert_eq()           { [[ "$1" == "$2" ]] || { echo "ASSERT_EQ${3:+ ($3)}: expected '$1', got '$2'"; return 1; }; }
assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in output"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' present in output"; echo "$1"; return 1; }; }
assert_match()        { [[ "$1" =~ $2 ]] || { echo "ASSERT_MATCH${3:+ ($3)}: '$2' does not match"; echo "$1"; return 1; }; }

setup_repo() {
    local repo="$TEST_DIR/exobrain"
    mkdir -p "$repo/scripts"
    cp "$SCRIPTS_DIR/exobrain-healthcheck.sh" "$repo/scripts/"
    chmod +x "$repo/scripts/exobrain-healthcheck.sh"
    printf '# Exobrain\n' > "$repo/AGENTS.md"
    echo "$repo"
}

# first_line <repo> <TZ> — the healthcheck's first output line under that zone.
first_line() { (cd "$1" && TZ="$2" bash scripts/exobrain-healthcheck.sh 2>&1 | head -1); }

DAY='(Mon|Tue|Wed|Thu|Fri|Sat|Sun)'
MON='(Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)'

test_line_shape_and_utc_beside_it() {
    local r o rc; r="$(setup_repo)"
    o="$(first_line "$r" Asia/Tokyo)"
    assert_match "$o" "^Local time: $DAY [0-9]{1,2} $MON [0-9]{4} [0-2][0-9]:[0-5][0-9] [^ ]+, UTC\+9 \($DAY [0-9]{1,2} $MON [0-2][0-9]:[0-5][0-9] UTC\)$" \
        "date, time, zone, offset, then the UTC time in brackets" || return 1
    (cd "$r" && bash scripts/exobrain-healthcheck.sh >/dev/null 2>&1) && rc=0 || rc=$?
    assert_eq 0 "$rc" "advisory: exit 0" || return 1
}

test_local_and_utc_times_differ_by_the_offset() {
    local r o local_hm utc_hm lmin umin diff; r="$(setup_repo)"
    o="$(first_line "$r" Asia/Kolkata)"
    local_hm="$(sed -E 's/^Local time: [^ ]+ [^ ]+ [^ ]+ [^ ]+ ([0-9:]+) .*/\1/' <<<"$o")"
    utc_hm="$(sed -E 's/.*\([^ ]+ [^ ]+ [^ ]+ ([0-9:]+) UTC\)$/\1/' <<<"$o")"
    lmin=$((10#${local_hm%:*} * 60 + 10#${local_hm#*:}))
    umin=$((10#${utc_hm%:*} * 60 + 10#${utc_hm#*:}))
    diff=$(( (lmin - umin + 1440) % 1440 ))
    # 330 minutes, or 331 when the minute turned between the two reads.
    [[ $diff -eq 330 || $diff -eq 331 ]] || { echo "local $local_hm vs UTC $utc_hm: $diff minutes apart, want 330"; return 1; }
}

test_offsets_half_hour_negative_and_zero() {
    local r; r="$(setup_repo)"
    assert_contains "$(first_line "$r" Asia/Kolkata)"   ", UTC+5:30 (" "a half-hour offset keeps its minutes" || return 1
    assert_contains "$(first_line "$r" America/Bogota)" ", UTC-5 ("    "a negative whole-hour offset" || return 1
    assert_contains "$(first_line "$r" UTC)"            ", UTC+0 ("    "UTC itself" || return 1
}

test_printed_on_an_early_exit_too() {
    local r o; r="$(setup_repo)"
    o="$(cd "$r" && TZ=UTC bash scripts/exobrain-healthcheck.sh 2>&1)"
    assert_contains "$o" "isn't set up in this checkout" "the fixture takes the not-set-up exit" || return 1
    assert_match "$(head -1 <<<"$o")" "^Local time: " "the clock line comes first" || return 1
}

echo -e "\n${BOLD}session clock — exobrain-healthcheck.sh${RESET}\n"
run_test "line shape; UTC beside the local time"         test_line_shape_and_utc_beside_it
run_test "local and UTC times differ by the offset"      test_local_and_utc_times_differ_by_the_offset
run_test "half-hour, negative, and zero offsets"         test_offsets_half_hour_negative_and_zero
run_test "printed on an early exit too"                  test_printed_on_an_early_exit_too

echo
if (( TESTS_FAILED > 0 )); then
    echo -e "${RED}${TESTS_FAILED} failed${RESET}, ${TESTS_PASSED} passed of ${TESTS_RUN}"
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  - $f"; done
    exit 1
fi
echo -e "${GREEN}all ${TESTS_PASSED} passed${RESET}"
