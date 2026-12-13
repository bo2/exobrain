#!/usr/bin/env bash
# covers: the workspace checks in validate-exobrain.sh (a status in a new or edited workspace README; a large data file the README does not name)
# test-workspace-checks.sh — the two workspace checks in validate-exobrain.sh
# (workspaces/README.md § Lifecycle and § Synthesized, not raw): a workspace
# a branch creates, or whose README.md it edits, needs frontmatter naming one of the
# statuses; a data file a branch adds above the size knob is refused unless the
# workspace's README.md names it. A workspace already on the default branch whose
# README.md the branch leaves alone is not checked.
#
#   skills/exobrain-tests/unit/test-workspace-checks.sh            # run all
#   skills/exobrain-tests/unit/test-workspace-checks.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
SCRIPTS_DIR="$REPO_DIR/scripts"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-58s${RESET} " "$name"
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

# make_repo — a minimal exobrain with one old workspace that has no frontmatter, on
# the base commit, and origin/main pointing at it.
make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts workspaces/2026/04/03-old
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" scripts/
    printf '# Exobrain\n' > AGENTS.md
    printf '{"scopes":[]}\n' > scopes.json
    printf '{"skills":[]}\n' > skills.json
    printf '# Workspaces\n' > workspaces/README.md
    printf '# Old effort\n\nNo frontmatter here.\n' > workspaces/2026/04/03-old/README.md
    git add -A && git commit -qm base
    git update-ref refs/remotes/origin/main HEAD
}

readme() { printf -- '---\nstatus: %s\ncreated: 2026-12-01\nowner: t\n---\n\n# Effort\n\n%s\n' "$1" "${2:-Summary.}"; }
big()    { head -c "$(( $1 * 1024 ))" /dev/zero | tr '\0' 'a'; }
commit_all() { git add -A && git commit -qm change; }
check() { bash scripts/validate-exobrain.sh 2>&1; }

test_new_workspace_with_a_valid_status_passes() {
    make_repo || return 1
    mkdir -p workspaces/2026/12/01-new
    readme active > workspaces/2026/12/01-new/README.md
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "workspace"
}

test_new_workspace_without_a_readme_is_refused() {
    make_repo || return 1
    mkdir -p workspaces/2026/12/01-new
    printf 'select 1;\n' > workspaces/2026/12/01-new/query.sql
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "workspace without a README.md" || return 1
    assert_contains "$out" "workspaces/2026/12/01-new"
}

test_new_workspace_without_frontmatter_is_refused() {
    make_repo || return 1
    mkdir -p workspaces/2026/12/01-new
    printf '# Effort\n\nstatus: active\n' > workspaces/2026/12/01-new/README.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "names no status" || return 1
    assert_contains "$out" "workspaces/2026/12/01-new/README.md"
}

test_status_outside_the_list_is_refused() {
    make_repo || return 1
    mkdir -p workspaces/2026/12/01-new
    readme completed > workspaces/2026/12/01-new/README.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "is not one of active, paused, resolved, auto-closed, archived" || return 1
    assert_contains "$out" "says 'completed'"
}

test_each_listed_status_passes() {
    make_repo || return 1
    local s
    for s in active paused resolved auto-closed archived; do
        mkdir -p "workspaces/2026/12/0-$s"
        readme "$s" > "workspaces/2026/12/0-$s/README.md"
    done
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "workspace"
}

test_old_workspace_left_alone_is_not_checked() {
    make_repo || return 1
    printf 'select 1;\n' > workspaces/2026/04/03-old/query.sql
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "workspace" "a file added beside an untouched README is not a reason to check it"
}

test_old_workspace_whose_readme_is_edited_is_checked() {
    make_repo || return 1
    printf '# Old effort\n\nNo frontmatter here. One more line.\n' > workspaces/2026/04/03-old/README.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "workspaces/2026/04/03-old/README.md" || return 1
    readme resolved > workspaces/2026/04/03-old/README.md
    commit_all
    out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "workspace"
}

test_large_data_file_is_refused_small_one_passes() {
    make_repo || return 1
    mkdir -p workspaces/2026/12/01-new/data
    readme active > workspaces/2026/12/01-new/README.md
    big 300 > workspaces/2026/12/01-new/data/rows.csv
    big 20  > workspaces/2026/12/01-new/data/sample.csv
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "large data file added to a workspace" || return 1
    assert_contains "$out" "workspaces/2026/12/01-new/data/rows.csv" || return 1
    assert_not_contains "$out" "sample.csv"
}

test_large_data_file_the_readme_names_passes() {
    make_repo || return 1
    mkdir -p workspaces/2026/12/01-new/data
    readme active 'The table in `data/rows.csv` is the evidence for the finding.' > workspaces/2026/12/01-new/README.md
    big 300 > workspaces/2026/12/01-new/data/rows.csv
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "large data file"
}

test_large_file_that_is_not_data_passes() {
    make_repo || return 1
    mkdir -p workspaces/2026/12/01-new
    readme active > workspaces/2026/12/01-new/README.md
    big 300 > workspaces/2026/12/01-new/analysis.md
    big 300 > workspaces/2026/12/01-new/build.py
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "large data file"
}

test_size_knob_moves_the_limit() {
    make_repo || return 1
    mkdir -p workspaces/2026/12/01-new
    readme active > workspaces/2026/12/01-new/README.md
    big 300 > workspaces/2026/12/01-new/rows.json
    commit_all
    local out; out="$(EXOBRAIN_WORKSPACE_DATA_MAX_KB=500 bash scripts/validate-exobrain.sh 2>&1)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "large data file" || return 1
    out="$(EXOBRAIN_WORKSPACE_DATA_MAX_KB=100 bash scripts/validate-exobrain.sh 2>&1)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "rows.json"
}

test_data_file_already_on_the_default_branch_is_left_alone() {
    make_repo || return 1
    big 300 > workspaces/2026/04/03-old/rows.tsv
    commit_all; git update-ref refs/remotes/origin/main HEAD
    printf 'x\n' >> workspaces/2026/04/03-old/rows.tsv
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "large data file" "an edit to a file already tracked is not an addition"
}

run_test "new workspace with a valid status passes"             test_new_workspace_with_a_valid_status_passes
run_test "new workspace without a README is refused"            test_new_workspace_without_a_readme_is_refused
run_test "new workspace without frontmatter is refused"         test_new_workspace_without_frontmatter_is_refused
run_test "status outside the list is refused"                   test_status_outside_the_list_is_refused
run_test "each listed status passes"                            test_each_listed_status_passes
run_test "old workspace left alone is not checked"              test_old_workspace_left_alone_is_not_checked
run_test "old workspace whose README is edited is checked"      test_old_workspace_whose_readme_is_edited_is_checked
run_test "large data file is refused, small one passes"         test_large_data_file_is_refused_small_one_passes
run_test "large data file the README names passes"              test_large_data_file_the_readme_names_passes
run_test "large file that is not data passes"                   test_large_file_that_is_not_data_passes
run_test "size knob moves the limit"                            test_size_knob_moves_the_limit
run_test "data file already on the default branch is left alone" test_data_file_already_on_the_default_branch_is_left_alone

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
