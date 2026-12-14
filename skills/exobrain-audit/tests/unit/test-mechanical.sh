#!/usr/bin/env bash
# covers: skills/exobrain-audit/scripts/mechanical.sh (the audit's mechanical pass: checks run or named as absent, the backlog listing called, workspaces counted, pull requests listed or skipped)
# test-mechanical.sh — the audit's mechanical pass on a throwaway exobrain: it finds
# the checkout it sits in, runs the checks the instance has and says which it lacks,
# counts workspaces by status, lists an open one with no commit for a month and not
# a recent one, ranks them by size, and lists idle pull requests through `gh`, or says
# why it did not.
#
#   skills/exobrain-audit/tests/unit/test-mechanical.sh            # run all
#   skills/exobrain-audit/tests/unit/test-mechanical.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
MECHANICAL="$(cd "$SCRIPT_DIR/../../scripts" && pwd)/mechanical.sh"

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

readme() { printf -- '---\nstatus: %s\ncreated: 2026-01-01\nowner: t\n---\n\n# Effort\n' "$1"; }

# make_repo — a minimal exobrain holding a copy of the script where an instance keeps
# it, a validator that answers, and four workspaces: one active and old, one active
# and new, one resolved, one with no frontmatter. The old one is committed a year back.
make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts skills/exobrain-audit/scripts workspaces/2025/01/01-old workspaces/2026/01/02-done workspaces/2026/01/03-bare
    cp "$MECHANICAL" skills/exobrain-audit/scripts/mechanical.sh
    cp "$(dirname "$MECHANICAL")/backlog.py" skills/exobrain-audit/scripts/backlog.py
    printf '#!/usr/bin/env bash\necho "exobrain validation: clean (0 violations)"\n' > scripts/validate-exobrain.sh
    readme active > workspaces/2025/01/01-old/README.md
    head -c 4096 /dev/zero | tr '\0' 'a' > workspaces/2025/01/01-old/notes.md
    readme resolved > workspaces/2026/01/02-done/README.md
    printf '# Bare\n' > workspaces/2026/01/03-bare/README.md
    git add -A
    GIT_AUTHOR_DATE="2025-01-05T12:00:00" GIT_COMMITTER_DATE="2025-01-05T12:00:00" git commit -qm base
    mkdir -p workspaces/2026/01/04-new
    readme active > workspaces/2026/01/04-new/README.md
    git add -A && git commit -qm new
}

mechanical() { bash skills/exobrain-audit/scripts/mechanical.sh "$@" 2>&1; }

test_runs_from_the_checkout_it_sits_in() {
    make_repo || return 1
    local out; out="$(cd / && bash "$TEST_DIR/skills/exobrain-audit/scripts/mechanical.sh" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "exobrain validation: clean" "the fixture's validator ran, so the script found the fixture" || return 1
    assert_contains "$out" "4 workspaces"
}

test_missing_checks_are_named_not_fatal() {
    make_repo || return 1
    local out; out="$(mechanical)" || { echo "exit was not 0: $out"; return 1; }
    assert_contains "$out" "skipped: no scripts/skills-validate.sh in this instance" || return 1
    assert_contains "$out" "skipped: no scripts/code-refs.py in this instance"
}

test_backlog_runs_and_flags_are_not_the_repository() {
    make_repo || return 1
    local out; out="$(mechanical --since HEAD~1)" || { echo "exit was not 0: $out"; return 1; }
    assert_contains "$out" "4 workspaces" "a flag's value is not taken for the repository" || return 1
    assert_contains "$out" "-- tracked binary files" "the backlog listing ran" || return 1
    assert_contains "$out" "-- paths deleted or renamed since" "--since reaches the listing" || return 1
    assert_contains "$out" "skipped: no scripts/exobrain-healthcheck.sh in this instance" || return 1
    assert_contains "$out" "not run: pass --units" || return 1
    out="$(mechanical --units)" || { echo "exit was not 0: $out"; return 1; }
    assert_contains "$out" "skipped: no skills/exobrain-tests/unit/run.sh in this instance" || return 1
    rm skills/exobrain-audit/scripts/backlog.py
    out="$(mechanical)" || { echo "exit was not 0: $out"; return 1; }
    assert_contains "$out" "skipped: no backlog.py beside this script"
}

test_a_long_frontmatter_still_gives_its_status() {
    make_repo || return 1
    mkdir -p workspaces/2026/01/05-long
    { printf -- '---\nrelated:\n'; for i in $(seq 1 200); do printf '  - "knowledge/some-long-domain-name/page-%s.md"\n' "$i"; done
      printf 'status: paused\n---\n\n# Long\n'; } > workspaces/2026/01/05-long/README.md
    [[ "$(wc -c < workspaces/2026/01/05-long/README.md)" -gt 2000 ]] || { echo "the fixture is not long enough"; return 1; }
    git add -A && git commit -qm long
    local out; out="$(mechanical)" || { echo "$out"; return 1; }
    assert_contains "$out" "   1  paused" "a status below 2,000 characters of frontmatter is read" || return 1
    assert_contains "$out" "   1  (no frontmatter)" "only the bare README has none"
}

test_workspaces_are_counted_by_status() {
    make_repo || return 1
    local out; out="$(mechanical)" || { echo "$out"; return 1; }
    assert_contains "$out" "   2  active" || return 1
    assert_contains "$out" "   1  resolved" || return 1
    assert_contains "$out" "   1  (no frontmatter)"
}

test_only_the_old_open_workspace_is_idle() {
    make_repo || return 1
    local out; out="$(mechanical)" || { echo "$out"; return 1; }
    assert_contains "$out" "open and without a commit for 30 days: 1" || return 1
    local idle; idle="$(sed -n '/^open and without a commit/,/^heaviest:/p' <<< "$out")"
    assert_contains "$idle" "2025-01-05  workspaces/2025/01/01-old" || return 1
    assert_not_contains "$idle" "04-new" "a workspace committed today is not idle" || return 1
    assert_not_contains "$idle" "02-done" "a resolved workspace is not open"
}

test_heaviest_workspace_comes_first() {
    make_repo || return 1
    local out first; out="$(mechanical)" || { echo "$out"; return 1; }
    first="$(sed -n '/^heaviest:/{n;p;}' <<< "$out")"
    assert_contains "$first" "workspaces/2025/01/01-old"
}

test_no_origin_skips_pull_requests() {
    make_repo || return 1
    local out; out="$(mechanical)" || { echo "$out"; return 1; }
    assert_contains "$out" "skipped: the checkout has no origin"
}

# fake_gh <body> — a `gh` in $TEST_DIR/bin that records its arguments and runs <body>.
fake_gh() {
    mkdir -p "$TEST_DIR/bin"
    printf '#!/usr/bin/env bash\necho "$@" > "%s/gh-args"\n%s\n' "$TEST_DIR" "$1" > "$TEST_DIR/bin/gh"
    chmod +x "$TEST_DIR/bin/gh"
}

test_an_origin_lists_pull_requests_through_gh() {
    make_repo || return 1
    git remote add origin https://git.example.org/acme/brain.git
    fake_gh 'echo "2 idle"'
    local out; out="$(PATH="$TEST_DIR/bin:$PATH" mechanical)" || { echo "$out"; return 1; }
    assert_contains "$out" "2 idle" || return 1
    assert_contains "$(cat "$TEST_DIR/gh-args")" "pr list --limit 200" "gh is asked for the open pull requests"
}

test_an_unreachable_forge_is_a_note() {
    make_repo || return 1
    git remote add origin git@git.example.org:acme/brain.git
    fake_gh 'exit 1'
    local out; out="$(PATH="$TEST_DIR/bin:$PATH" mechanical)" || { echo "exit was not 0: $out"; return 1; }
    assert_contains "$out" "could not list pull requests"
}

run_test "runs from the checkout it sits in"                    test_runs_from_the_checkout_it_sits_in
run_test "missing checks are named, not fatal"                  test_missing_checks_are_named_not_fatal
run_test "the backlog runs; a flag is not the repository"       test_backlog_runs_and_flags_are_not_the_repository
run_test "a long frontmatter still gives its status"            test_a_long_frontmatter_still_gives_its_status
run_test "workspaces are counted by status"                     test_workspaces_are_counted_by_status
run_test "only the old open workspace is idle"                  test_only_the_old_open_workspace_is_idle
run_test "heaviest workspace comes first"                       test_heaviest_workspace_comes_first
run_test "no origin skips pull requests"                        test_no_origin_skips_pull_requests
run_test "an origin lists pull requests through gh"             test_an_origin_lists_pull_requests_through_gh
run_test "an unreachable forge is a note"                       test_an_unreachable_forge_is_a_note

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
