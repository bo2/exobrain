#!/usr/bin/env bash
# covers: the open-questions check in validate-exobrain.sh (a line a branch adds to an open-questions.md outside workspaces/)
# test-open-questions-frozen.sh — the open-questions check in validate-exobrain.sh
# (authoring.md § Gaps and conflicts): a branch that adds a line to an
# open-questions.md outside workspaces/, or creates one, is refused; deleting an
# item, adding a blank line, an unchanged file, a file of that name inside a
# workspace, and a change to any other page pass.
#
#   skills/exobrain-tests/unit/test-open-questions-frozen.sh            # run all
#   skills/exobrain-tests/unit/test-open-questions-frozen.sh <pattern>  # filter by name
#
# The check is diff-scoped, so each test builds a real git repo with a base
# commit and a default-branch ref to diff against.

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"   # unit→exobrain-tests→skills→root
SCRIPTS_DIR="$REPO_DIR/scripts"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'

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

assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in output"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' present in output"; echo "$1"; return 1; }; }

REFUSAL="added to an open-questions file"

# make_repo — a minimal exobrain whose base commit holds a domain with two open
# questions, one at its root and one under _meta/, and origin/main pointing at it.
make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts knowledge/health/_meta knowledge/soil workspaces/2026/09/audit
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" scripts/
    printf '# Exobrain\n' > AGENTS.md
    printf '{"scopes":[]}\n' > scopes.json
    printf '{"skills":[]}\n' > skills.json
    printf '# Workspaces\n' > workspaces/README.md
    printf -- '---\nstatus: active\ncreated: 2026-09-01\nowner: t\n---\n\n# Audit\n' > workspaces/2026/09/audit/README.md
    printf '# Health\n' > knowledge/health/README.md
    printf '# Open questions\n\n- (2026-09-01) Does the pump run at night?\n- (2026-09-02) Who owns the valve?\n' > knowledge/health/_meta/open-questions.md
    printf '# Soil\n' > knowledge/soil/README.md
    printf '# Open questions\n\n- (2026-09-03) How deep is the clay?\n' > knowledge/soil/open-questions.md
    git add -A && git commit -qm base
    git update-ref refs/remotes/origin/main HEAD
}

commit_all() { git add -A && git commit -qm change; }
check() { bash scripts/validate-exobrain.sh 2>&1; }

test_added_item_is_refused() {
    make_repo || return 1
    printf -- '- (2026-09-09) Is the filter rated for frost?\n' >> knowledge/health/_meta/open-questions.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "1 line(s) $REFUSAL" || return 1
    assert_contains "$out" "knowledge/health/_meta/open-questions.md"
}

test_root_file_and_reworded_item_are_refused() {
    make_repo || return 1
    printf '# Open questions\n\n- (2026-09-03) How deep is the clay under the north bed?\n' > knowledge/soil/open-questions.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "$REFUSAL" || return 1
    assert_contains "$out" "knowledge/soil/open-questions.md"
}

test_new_file_is_refused() {
    make_repo || return 1
    mkdir -p knowledge/soil/_meta
    printf '# Open questions\n\n- (2026-09-09) Is the bed limed?\n' > knowledge/soil/_meta/open-questions.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/soil/_meta/open-questions.md"
}

test_deleting_an_item_passes() {
    make_repo || return 1
    printf '# Open questions\n\n- (2026-09-02) Who owns the valve?\n' > knowledge/health/_meta/open-questions.md
    commit_all
    local out; out="$(check)" || { echo "should pass: $out"; return 1; }
    assert_not_contains "$out" "$REFUSAL"
}

test_deleting_the_file_passes() {
    make_repo || return 1
    git rm -q knowledge/soil/open-questions.md
    commit_all
    local out; out="$(check)" || { echo "should pass: $out"; return 1; }
    assert_not_contains "$out" "$REFUSAL"
}

test_blank_line_and_other_pages_pass() {
    make_repo || return 1
    printf '\n' >> knowledge/health/_meta/open-questions.md
    printf '# Health\n\nThe pump runs at night.\n' > knowledge/health/README.md
    commit_all
    local out; out="$(check)" || { echo "should pass: $out"; return 1; }
    assert_not_contains "$out" "$REFUSAL"
}

test_workspace_file_passes() {
    make_repo || return 1
    printf '# Open questions\n\n- Is the survey repeated in spring?\n' > workspaces/2026/09/audit/open-questions.md
    commit_all
    local out; out="$(check)" || { echo "should pass: $out"; return 1; }
    assert_not_contains "$out" "$REFUSAL"
}

run_test "an added item is refused"                       test_added_item_is_refused
run_test "a root file and a reworded item are refused"    test_root_file_and_reworded_item_are_refused
run_test "a new file is refused"                          test_new_file_is_refused
run_test "deleting an item passes"                        test_deleting_an_item_passes
run_test "deleting the file passes"                       test_deleting_the_file_passes
run_test "a blank line and other pages pass"              test_blank_line_and_other_pages_pass
run_test "a file of that name in a workspace passes"      test_workspace_file_passes

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
