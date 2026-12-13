#!/usr/bin/env bash
# covers: skills/exobrain-audit/scripts/auto-close-workspaces.py (an active workspace with no work for 90 days is listed and, with --write, set to auto-closed; a sweep is not work; paused, resolved and unreadable ones are left alone)
# test-auto-close-workspaces.sh — the audit's auto-close on a throwaway repository: it
# lists an active workspace whose last work is old, leaves a recent one, does not take a
# commit across many workspaces for work on any of them, never closes a paused or
# resolved workspace or one it cannot read a status from, keeps to one owner when asked,
# and with --write changes the status line and nothing else.
#
#   skills/exobrain-audit/tests/unit/test-auto-close-workspaces.sh            # run all
#   skills/exobrain-audit/tests/unit/test-auto-close-workspaces.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CLOSE="$(cd "$SCRIPT_DIR/../../scripts" && pwd)/auto-close-workspaces.py"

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

readme() { printf -- '---\nstatus: %s\ncreated: 2026-01-01\nowner: %s\n---\n\n# Effort\n\nstatus: active is what the body says.\n' "$1" "${2:-ann}"; }
commit_at() { git add -A; GIT_AUTHOR_DATE="$1T12:00:00" GIT_COMMITTER_DATE="$1T12:00:00" git commit -qm "$2"; }
close() { python3 "$CLOSE" "$TEST_DIR" --today 2026-12-01 "$@"; }

# make_repo — six workspaces first committed on 1 January 2026: two active (ann's and
# bob's), one paused, one resolved, one with a README that has no frontmatter, one with
# no README. Then ann's second active workspace, worked on in November.
make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    local w=workspaces/2026/01
    mkdir -p $w/01-old $w/02-bobs $w/03-paused $w/04-done $w/05-bare $w/06-nothing
    readme active > $w/01-old/README.md
    readme active bob > $w/02-bobs/README.md
    readme paused > $w/03-paused/README.md
    readme resolved > $w/04-done/README.md
    printf '# Bare\n' > $w/05-bare/README.md
    printf 'select 1;\n' > $w/06-nothing/query.sql
    commit_at 2026-01-01 base
    mkdir -p workspaces/2026/11/10-recent
    readme active > workspaces/2026/11/10-recent/README.md
    commit_at 2026-11-10 recent
}

test_old_active_workspace_is_listed_and_recent_is_not() {
    make_repo || return 1
    local out; out="$(close)" || { echo "$out"; return 1; }
    assert_contains "$out" "2026-01-01  ann  workspaces/2026/01/01-old" || return 1
    assert_contains "$out" "2026-01-01  bob  workspaces/2026/01/02-bobs" || return 1
    assert_not_contains "$out" "10-recent" || return 1
    assert_contains "$out" "2 to close"
}

test_paused_resolved_and_unreadable_are_left_alone() {
    make_repo || return 1
    local out; out="$(close --write)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "03-paused" || return 1
    assert_not_contains "$out" "04-done" || return 1
    assert_contains "$out" "1 paused" || return 1
    assert_contains "$out" "1 resolved" || return 1
    assert_contains "$out" "1 no status" || return 1
    assert_contains "$out" "1 no README.md" || return 1
    grep -q '^status: paused$' workspaces/2026/01/03-paused/README.md || { echo "the paused workspace changed"; return 1; }
    [[ "$(cat workspaces/2026/01/05-bare/README.md)" == "# Bare" ]] || { echo "the bare README changed"; return 1; }
}

test_without_write_nothing_changes() {
    make_repo || return 1
    close >/dev/null || return 1
    [[ -z "$(git status --porcelain)" ]] || { echo "a file changed without --write"; git status --porcelain; return 1; }
}

test_write_changes_the_status_line_only() {
    make_repo || return 1
    local out; out="$(close --write)" || { echo "$out"; return 1; }
    assert_contains "$out" "2 set to auto-closed" || return 1
    [[ "$(git diff --numstat -- workspaces/2026/01/01-old/README.md | cut -f1,2)" == "1	1" ]] || { echo "more than the status line changed"; git diff; return 1; }
    grep -q '^status: auto-closed$' workspaces/2026/01/01-old/README.md || { echo "status not set"; return 1; }
    grep -q '^status: active is what the body says\.$' workspaces/2026/01/01-old/README.md || { echo "the body's own line changed"; return 1; }
    grep -q '^status: active$' workspaces/2026/11/10-recent/README.md || { echo "the recent workspace was closed"; return 1; }
}

test_a_sweep_is_not_work() {
    make_repo || return 1
    local d
    for d in workspaces/2026/01/0[1-6]-*; do printf 'swept\n' >> "$d/notes.md"; done
    commit_at 2026-11-20 "sweep over six workspaces"
    local out; out="$(close)" || { echo "$out"; return 1; }
    assert_contains "$out" "2026-01-01  ann  workspaces/2026/01/01-old" "a sweep must not count as work" || return 1
    out="$(close --sweep 10)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "01-old" "below the sweep size the commit is work"
}

test_a_commit_in_one_workspace_is_work() {
    make_repo || return 1
    printf 'more\n' >> workspaces/2026/01/01-old/notes.md
    commit_at 2026-11-20 "work on one"
    local out; out="$(close)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "01-old" || return 1
    assert_contains "$out" "02-bobs"
}

test_owner_keeps_one_owners_workspaces() {
    make_repo || return 1
    local out; out="$(close --owner bob --write)" || { echo "$out"; return 1; }
    assert_contains "$out" "02-bobs" || return 1
    assert_not_contains "$out" "01-old" || return 1
    grep -q '^status: active$' workspaces/2026/01/01-old/README.md || { echo "another owner's workspace was closed"; return 1; }
}

test_days_sets_the_threshold() {
    make_repo || return 1
    local out; out="$(close --days 10)" || { echo "$out"; return 1; }
    assert_contains "$out" "10-recent"
}

run_test "old active workspace is listed, recent is not"        test_old_active_workspace_is_listed_and_recent_is_not
run_test "paused, resolved and unreadable are left alone"       test_paused_resolved_and_unreadable_are_left_alone
run_test "without --write nothing changes"                      test_without_write_nothing_changes
run_test "--write changes the status line only"                 test_write_changes_the_status_line_only
run_test "a sweep is not work"                                  test_a_sweep_is_not_work
run_test "a commit in one workspace is work"                    test_a_commit_in_one_workspace_is_work
run_test "--owner keeps one owner's workspaces"                 test_owner_keeps_one_owners_workspaces
run_test "--days sets the threshold"                            test_days_sets_the_threshold

echo ""
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
