#!/usr/bin/env bash
# covers: skills/exobrain-tests/unit/run.sh (which harnesses it discovers and where, the covers line it lists, --harnesses, --filter, and its exit codes)
# test-unit-runner.sh — the unit suite's own runner: it holds no list of harnesses
# but discovers every test-<name>.sh in its own unit/ and in each tests/unit/ of the
# root, a scope, or a skill, and never one in a clone, scratch, a content tree, or a
# tests/ directory of another kind.
#
#   skills/exobrain-tests/unit/test-unit-runner.sh            # run all
#   skills/exobrain-tests/unit/test-unit-runner.sh <pattern>  # filter by name
#
# Each test copies run.sh into a fake instance whose harnesses only echo their name
# and filter, so nothing here runs a real harness. No agent, no network, no usage.

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"            # .../exobrain-tests/unit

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
assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in:"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' unexpectedly present"; return 1; }; }

# harness <path> [exit code] — a harness that prints its name and filter, then exits.
harness() {
    local n="${1##*/test-}"; n="${n%.sh}"
    mkdir -p "$(dirname "$INST/$1")"
    printf '#!/usr/bin/env bash\n# covers: what %s tests\necho "ran %s filter=${1:-}"\nexit %s\n' \
        "$n" "$n" "${2:-0}" > "$INST/$1"
}

# make_instance — run.sh in a fake instance with harnesses in every place it looks
# and in places it must not.
make_instance() {
    INST="$TEST_DIR/inst"
    mkdir -p "$INST/skills/exobrain-tests/unit" "$INST/people/p/skills/s"
    cp "$SCRIPT_DIR/run.sh" "$INST/skills/exobrain-tests/unit/run.sh"
    printf '# p\n' > "$INST/people/p/AGENTS.md"
    harness skills/exobrain-tests/unit/test-suite.sh
    harness skills/k/tests/unit/test-skill.sh
    harness tests/unit/test-root.sh
    harness people/p/tests/unit/test-scope.sh
    harness people/p/skills/s/tests/unit/test-scope-skill.sh
    harness knowledge/d/tests/unit/test-in-content.sh
    harness people/nope/tests/unit/test-no-scope.sh
    harness src/clone/skills/c/tests/unit/test-in-clone.sh
    harness tmp/copy/skills/c/tests/unit/test-in-tmp.sh
    harness skills/k/tests/test-not-unit.sh
}

runner() { "$INST/skills/exobrain-tests/unit/run.sh" "$@"; }
names()  { runner --list | sed 's/\x1b\[[0-9;]*m//g' | awk '/^  [a-z]/ { print $1 }' | sort | tr '\n' ' '; }

# ---------------------------------------------------------------------------

test_discovers_harnesses_where_they_live() {
    make_instance
    assert_eq "root scope scope-skill skill suite " "$(names)"
}

test_list_prints_the_covers_line_and_path() {
    make_instance
    local out; out="$(runner --list)" || return 1
    assert_contains "$out" "what scope-skill tests" || return 1
    assert_contains "$out" "people/p/skills/s/tests/unit/test-scope-skill.sh"
}

test_a_harness_without_covers_lists_its_path() {
    make_instance
    printf '#!/usr/bin/env bash\nexit 0\n' > "$INST/tests/unit/test-root.sh"
    assert_contains "$(runner --list)" "tests/unit/test-root.sh"
}

test_runs_every_harness_and_passes() {
    make_instance
    local out; out="$(runner 2>&1)"; local rc=$?
    assert_eq 0 "$rc" "exit code" || { echo "$out"; return 1; }
    local n; for n in suite skill root scope scope-skill; do
        assert_contains "$out" "ran $n filter=" || return 1
    done
    assert_contains "$out" "All 5 harnesses passed"
}

test_a_failing_harness_fails_the_run() {
    make_instance
    harness skills/k/tests/unit/test-skill.sh 1
    local out; out="$(runner 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "1/5 harnesses failed"
}

test_selection_and_filter() {
    make_instance
    local out; out="$(runner --harnesses scope-skill,root --filter abc 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "ran scope-skill filter=abc" || return 1
    assert_contains "$out" "ran root filter=abc" || return 1
    assert_not_contains "$out" "ran suite" || return 1
    assert_not_contains "$out" "ran scope filter" "a name inside a selected name is not selected"
}

test_an_unknown_selection_is_a_harness_error() {
    make_instance
    runner --harnesses no-such >/dev/null 2>&1; local rc=$?
    assert_eq 2 "$rc" "exit code"
}

# ---------------------------------------------------------------------------

echo
printf "${BOLD}unit runner${RESET}\n"
run_test "discovers harnesses where they live"           test_discovers_harnesses_where_they_live
run_test "--list prints the covers line and path"        test_list_prints_the_covers_line_and_path
run_test "no covers line lists the path"                 test_a_harness_without_covers_lists_its_path
run_test "runs every harness"                            test_runs_every_harness_and_passes
run_test "a failing harness fails the run"               test_a_failing_harness_fails_the_run
run_test "--harnesses and --filter"                      test_selection_and_filter
run_test "an unknown selection is a harness error"       test_an_unknown_selection_is_a_harness_error

echo
if [[ $TESTS_FAILED -gt 0 ]]; then
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" ${FAILURES[*]+"${FAILURES[*]}"}
    exit 1
fi
printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
