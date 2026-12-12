#!/usr/bin/env bash
# covers: the names-left-behind check in validate-exobrain.sh and scripts/dangling-names.py (a mention of what a branch deletes or renames)
# test-dangling-names.sh — the check that a branch which deletes or renames a path
# leaves nothing in the tree still naming it (scripts/dangling-names.py): the path
# itself, an emptied directory, a removed skill's name in backticks, a file name no
# other file shares. A mention in a workspace, a _raw/ capture, a timeline or a
# history file passes, and so does a line that says the thing is gone; a branch that
# removes nothing is not checked.
#
#   skills/exobrain-tests/unit/test-dangling-names.sh            # run all
#   skills/exobrain-tests/unit/test-dangling-names.sh <pattern>  # filter by name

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

# make_repo — a minimal exobrain with a skill, a script and a domain page on the base
# commit, each named from elsewhere, and origin/main pointing at it.
make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts knowledge/health knowledge/billing groups/g/skills/audit-it groups/g/skills/keep-it \
             workspaces/2026/09/audit tests/unit
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$SCRIPTS_DIR/dangling-names.py" scripts/
    printf '# Exobrain\n' > AGENTS.md
    printf '{"scopes":[]}\n' > scopes.json
    printf '{"skills":[]}\n' > skills.json
    printf '# Workspaces\n' > workspaces/README.md
    printf '# Health\n' > knowledge/health/README.md
    printf '# Runbook\n' > knowledge/health/runbook.md
    printf '# Billing\n' > knowledge/billing/README.md
    printf '# Ledger\n' > knowledge/billing/ledger.md
    printf '# Audit it\n' > groups/g/skills/audit-it/SKILL.md
    printf '# Keep it\n' > groups/g/skills/keep-it/SKILL.md
    printf '#!/usr/bin/env bash\necho sync\n' > scripts/sync-all.sh
    git add -A && git commit -qm base
    git update-ref refs/remotes/origin/main HEAD
}

commit_all() { git add -A && git commit -qm change; }
check() { bash scripts/validate-exobrain.sh 2>&1; }

test_branch_that_removes_nothing_passes() {
    make_repo || return 1
    printf '# Health\n\nRun `scripts/sync-all.sh`; see `runbook.md`.\n' > knowledge/health/README.md
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "still names"
}

test_deleted_path_named_in_prose_is_refused() {
    make_repo || return 1
    printf '# Keep it\n\nRun `scripts/sync-all.sh` first.\n' > groups/g/skills/keep-it/SKILL.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -q scripts/sync-all.sh
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "still names what this branch deletes" || return 1
    assert_contains "$out" "groups/g/skills/keep-it/SKILL.md:3 -> scripts/sync-all.sh"
}

test_renamed_path_old_name_is_refused_new_name_passes() {
    make_repo || return 1
    printf '# Health\n\nSteps are in `knowledge/health/runbook.md`.\n' > knowledge/health/README.md
    printf '# Billing\n\nSee knowledge/health/runbook.md and knowledge/health/operations.md.\n' > knowledge/billing/README.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git mv knowledge/health/runbook.md knowledge/health/operations.md
    printf '# Health\n\nSteps are in `knowledge/health/operations.md`.\n' > knowledge/health/README.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/billing/README.md:3 -> knowledge/health/runbook.md" || return 1
    assert_not_contains "$out" "knowledge/health/README.md" "the page that names the new path is clean"
}

test_removed_skill_named_in_backticks_is_refused() {
    make_repo || return 1
    printf '# Keep it\n\nRun this one, not `audit-it`. An audit-it of the plain kind is fine.\n' > groups/g/skills/keep-it/SKILL.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -qr groups/g/skills/audit-it
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "groups/g/skills/keep-it/SKILL.md:3 -> audit-it"
}

test_emptied_directory_is_looked_for() {
    make_repo || return 1
    printf '{"skills":[{"name":"x","path":"groups/g/skills/audit-it/"}]}\n' > skills.json
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -qr groups/g/skills/audit-it
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "skills.json:1 -> groups/g/skills/audit-it/"
}

test_unique_file_name_in_backticks_is_refused_shared_one_is_not() {
    make_repo || return 1
    printf '# Health\n\nThe steps were in `ledger.md`, and each domain has a `README.md`.\n' > knowledge/health/README.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -q knowledge/billing/ledger.md knowledge/billing/README.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/README.md:3 -> ledger.md" || return 1
    assert_not_contains "$out" "-> README.md" "a name other files share is not looked for"
}

test_longer_live_path_is_not_a_mention() {
    make_repo || return 1
    printf '#!/usr/bin/env bash\n' > scripts/sync-all.sh.example
    printf '# Health\n\nCopy scripts/sync-all.sh.example and edit it.\n' > knowledge/health/README.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -q scripts/sync-all.sh
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "still names"
}

test_line_that_says_it_is_gone_passes() {
    make_repo || return 1
    printf '# Health\n\n`scripts/sync-all.sh` was removed in June; the sync runs from the scheduler.\n' > knowledge/health/README.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -q scripts/sync-all.sh
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "still names"
}

test_records_of_the_past_are_not_read() {
    make_repo || return 1
    mkdir -p knowledge/health/_raw
    printf -- '---\nstatus: active\ncreated: 2026-09-01\nowner: t\n---\n\n# Audit\n\nRan `scripts/sync-all.sh`.\n' > workspaces/2026/09/audit/README.md
    printf 'Ran scripts/sync-all.sh\n' > knowledge/health/_raw/capture.md
    printf '| 2026-09-01 | t | added scripts/sync-all.sh |\n' > knowledge/health/TIMELINE.md
    printf 'It began as scripts/sync-all.sh.\n' > knowledge/health/history-technical.md
    printf '# Feed\n\nscripts/sync-all.sh\n' > adopted-feed.md
    mkdir -p seed/feed; printf '# 0001\n\nAdds scripts/sync-all.sh.\n' > seed/feed/0001-sync.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -q scripts/sync-all.sh
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "still names"
}

test_a_test_that_names_the_path_is_refused() {
    make_repo || return 1
    printf '#!/usr/bin/env bash\nbash scripts/sync-all.sh\n' > tests/unit/test-sync.sh
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -q scripts/sync-all.sh
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "tests/unit/test-sync.sh:2 -> scripts/sync-all.sh"
}

test_deleted_workspace_file_named_from_a_domain_is_refused() {
    make_repo || return 1
    printf 'a,b\n' > workspaces/2026/09/audit/data.csv
    printf '# Health\n\nFigures: workspaces/2026/09/audit/data.csv (September audit).\n' > knowledge/health/README.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    git rm -q workspaces/2026/09/audit/data.csv
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/README.md:3 -> workspaces/2026/09/audit/data.csv"
}

test_missing_helper_skips_the_check() {
    make_repo || return 1
    printf '# Health\n\nRun scripts/sync-all.sh.\n' > knowledge/health/README.md
    commit_all; git update-ref refs/remotes/origin/main HEAD
    rm scripts/dangling-names.py
    git rm -q scripts/sync-all.sh
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "still names"
}

run_test "branch that removes nothing passes"                   test_branch_that_removes_nothing_passes
run_test "deleted path named in prose is refused"               test_deleted_path_named_in_prose_is_refused
run_test "renamed path: old name refused, new name passes"      test_renamed_path_old_name_is_refused_new_name_passes
run_test "removed skill named in backticks is refused"          test_removed_skill_named_in_backticks_is_refused
run_test "emptied directory is looked for"                      test_emptied_directory_is_looked_for
run_test "unique file name refused, shared one is not"          test_unique_file_name_in_backticks_is_refused_shared_one_is_not
run_test "longer live path is not a mention"                    test_longer_live_path_is_not_a_mention
run_test "line that says it is gone passes"                     test_line_that_says_it_is_gone_passes
run_test "records of the past are not read"                     test_records_of_the_past_are_not_read
run_test "a test that names the path is refused"                test_a_test_that_names_the_path_is_refused
run_test "deleted workspace file named from a domain is refused" test_deleted_workspace_file_named_from_a_domain_is_refused
run_test "missing helper skips the check"                       test_missing_helper_skips_the_check

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
