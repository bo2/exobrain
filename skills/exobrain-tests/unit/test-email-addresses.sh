#!/usr/bin/env bash
# covers: the email-address gate in validate-exobrain.sh (more distinct addresses added to one file than the limit)
# test-email-addresses.sh — the email-address gate in validate-exobrain.sh
# (knowledge/exobrain/entities.md § Synthesized, not raw: a list of people is raw
# data): a branch adding more than EXOBRAIN_OUTSIDE_ADDRESS_MAX distinct addresses
# to one file is refused, counted on added lines only and case-insensitively; the
# domains reserved for examples and tests, role mailboxes, file-name look-alikes,
# and the domains in EXOBRAIN_OWN_MAIL_DOMAINS are not counted; no tree is exempt.
#
#   skills/exobrain-tests/unit/test-email-addresses.sh            # run all
#   skills/exobrain-tests/unit/test-email-addresses.sh <pattern>  # filter by name
#
# The gate is diff-scoped, so each test builds a real git repo with a base commit
# and a default-branch ref to diff against.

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

make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts knowledge/health/_raw workspaces/2026/09/01-x
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" scripts/
    printf '# Exobrain\n' > AGENTS.md
    printf '{"scopes":[]}\n' > scopes.json
    printf '{"skills":[]}\n' > skills.json
    printf -- '---\nstatus: active\ncreated: 2026-09-01\nowner: t\n---\n\n# X\n' > workspaces/2026/09/01-x/README.md
    git add -A && git commit -qm base
    git update-ref refs/remotes/origin/main HEAD
}

commit_all() { git add -A && git commit -qm change; }
check() { bash scripts/validate-exobrain.sh 2>&1; }

# Built from parts, so this file holds no address-shaped string of its own.
AT='@'
# people <n> [domain] — n distinct addresses at one domain, one per line.
people() { local i; for ((i = 1; i <= $1; i++)); do printf 'Member %d wrote from person%d%s%s about the dues.\n' "$i" "$i" "$AT" "${2:-mailbox.org}"; done; }

test_six_added_addresses_are_refused() {
    make_repo || return 1
    people 6 > workspaces/2026/09/01-x/club-thread.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "6 email addresses added to one file (more than 5)" || return 1
    assert_contains "$out" "entities.md § Synthesized, not raw" "points at the rule" || return 1
    assert_contains "$out" "workspaces/2026/09/01-x/club-thread.md" "the file is named"
}

test_raw_capture_is_not_exempt() {
    make_repo || return 1
    people 8 > knowledge/health/_raw/thread.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/_raw/thread.md"
}

test_five_pass_and_repeats_count_once() {
    make_repo || return 1
    people 5 > workspaces/2026/09/01-x/case.md
    { people 5; people 5; } | tr 'a-z' 'A-Z' >> workspaces/2026/09/01-x/case.md
    commit_all
    local out; out="$(check)" || { echo "should pass: $out"; return 1; }
    assert_not_contains "$out" "email addresses added"
}

test_reserved_role_and_look_alike_addresses_are_not_counted() {
    make_repo || return 1
    {
        people 9 example.com; people 9 example.org; people 9 fixtures.test; people 9 mail.invalid
        people 9 host.example; people 9 localhost.localhost; people 3 mailbox.org
        printf 'noreply%sshop.io postmaster%sshop.io no-reply%sshop.io support%sshop.io icon%s2x.png\n' "$AT" "$AT" "$AT" "$AT" "$AT"
    } > workspaces/2026/09/01-x/roster.md
    commit_all
    local out; out="$(check)" || { echo "should pass: $out"; return 1; }
    assert_not_contains "$out" "email addresses added"
}

test_own_domains_count_only_when_listed() {
    make_repo || return 1
    people 9 acme.co > workspaces/2026/09/01-x/staff.md
    people 9 eu.acme.co >> workspaces/2026/09/01-x/staff.md
    commit_all
    local out; out="$(check)" && { echo "an own domain is counted until listed: $out"; return 1; }
    assert_contains "$out" "18 email addresses added" || return 1
    out="$(EXOBRAIN_OWN_MAIL_DOMAINS=' ACME.co  family.test ' check)" || { echo "listed, the domain and its subdomains pass: $out"; return 1; }
    assert_not_contains "$out" "email addresses added"
}

test_tracked_and_removed_lines_are_not_counted() {
    make_repo || return 1
    people 9 > workspaces/2026/09/01-x/old.md
    git add -A && git commit -qm base2 && git update-ref refs/remotes/origin/main HEAD
    printf 'A note added later.\n' >> workspaces/2026/09/01-x/old.md
    commit_all
    local out; out="$(check)" || { echo "an edit to a grandfathered file should pass: $out"; return 1; }
    people 2 > workspaces/2026/09/01-x/old.md
    commit_all
    out="$(check)" || { echo "a removal should pass: $out"; return 1; }
    assert_not_contains "$out" "email addresses added"
}

test_the_limit_is_a_setting() {
    make_repo || return 1
    people 3 > workspaces/2026/09/01-x/case.md
    commit_all
    local out; out="$(EXOBRAIN_OUTSIDE_ADDRESS_MAX=2 check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "3 email addresses added to one file (more than 2)" || return 1
    out="$(EXOBRAIN_OUTSIDE_ADDRESS_MAX=lots check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "EXOBRAIN_OUTSIDE_ADDRESS_MAX is 'lots', not a whole number"
}

run_test "six added addresses are refused"              test_six_added_addresses_are_refused
run_test "a raw capture is not exempt"                  test_raw_capture_is_not_exempt
run_test "five pass, repeats count once"                test_five_pass_and_repeats_count_once
run_test "reserved, role and look-alikes not counted"   test_reserved_role_and_look_alike_addresses_are_not_counted
run_test "own domains count only when listed"           test_own_domains_count_only_when_listed
run_test "tracked and removed lines not counted"        test_tracked_and_removed_lines_are_not_counted
run_test "the limit is a setting"                       test_the_limit_is_a_setting

echo ""
printf "Ran %d  ${GREEN}passed %d${RESET}  ${RED}failed %d${RESET}\n" "$TESTS_RUN" "$TESTS_PASSED" "$TESTS_FAILED"
if [[ $TESTS_FAILED -gt 0 ]]; then printf 'Failures: %s\n' ${FAILURES[*]+"${FAILURES[*]}"}; exit 1; fi
exit 0
