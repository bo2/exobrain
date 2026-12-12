#!/usr/bin/env bash
# covers: exobrain-healthcheck.sh --connection (the check persist.sh runs before a land: set up, an agent connected, its links current)
# test-healthcheck-connection.sh — under --connection the healthcheck runs only its
# setup and connection checks and, unlike its advisory run, exits 1 on a problem:
# no .exobrain.json, no agent connected, or an agent's links stale. A sound
# connection exits 0 and prints nothing.
#
#   skills/exobrain-tests/unit/test-healthcheck-connection.sh            # run all
#   skills/exobrain-tests/unit/test-healthcheck-connection.sh <pattern>  # filter by name
#
# Each test builds a fake exobrain in a system temp dir (outside any git repository,
# so the healthcheck's MAIN resolves to the fixture).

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

assert_contains() { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in output"; echo "$1"; return 1; }; }

# setup_repo [--no-config] — a fake exobrain carrying the healthcheck; prints its path.
setup_repo() {
    local repo="$TEST_DIR/exobrain"
    mkdir -p "$repo/scripts"
    cp "$SCRIPTS_DIR/exobrain-healthcheck.sh" "$repo/scripts/"
    [[ "${1:-}" == "--no-config" ]] || printf '{"connected_scopes": []}\n' > "$repo/.exobrain.json"
    echo "$repo"
}

# connect_claude <repo> — the marker connect-agent.sh writes for Claude, and a live skill link.
connect_claude() {
    mkdir -p "$1/.claude/skills" "$1/skill-src"
    printf "@connected-scopes.md\n" > "$1/.claude/CLAUDE.md"
    ln -s "$1/skill-src" "$1/.claude/skills/a-skill"
}

check() { (cd "$1" && bash scripts/exobrain-healthcheck.sh --connection 2>&1); }

test_sound_connection_passes_silently() {
    local r o rc; r="$(setup_repo)"; connect_claude "$r"
    o="$(check "$r")" && rc=0 || rc=$?
    [[ "$rc" -eq 0 ]] || { echo "exit $rc, expected 0"; echo "$o"; return 1; }
    [[ -z "$o" ]] || { echo "expected no output, got:"; echo "$o"; return 1; }
}

test_no_config_fails() {
    local r o rc; r="$(setup_repo --no-config)"
    o="$(check "$r")" && rc=0 || rc=$?
    [[ "$rc" -eq 1 ]] || { echo "exit $rc, expected 1"; echo "$o"; return 1; }
    assert_contains "$o" "isn't set up"
}

test_no_agent_fails() {
    local r o rc; r="$(setup_repo)"
    o="$(check "$r")" && rc=0 || rc=$?
    [[ "$rc" -eq 1 ]] || { echo "exit $rc, expected 1"; echo "$o"; return 1; }
    assert_contains "$o" "no agent is connected"
}

test_stale_links_fail() {
    local r o rc; r="$(setup_repo)"; connect_claude "$r"
    ln -s "$r/gone" "$r/.claude/skills/moved-skill"
    o="$(check "$r")" && rc=0 || rc=$?
    [[ "$rc" -eq 1 ]] || { echo "exit $rc, expected 1"; echo "$o"; return 1; }
    assert_contains "$o" "claude: 1 stale link(s)"
}

test_advisory_run_still_exits_zero() {
    local r o rc; r="$(setup_repo)"
    o="$(cd "$r" && bash scripts/exobrain-healthcheck.sh 2>&1)" && rc=0 || rc=$?
    [[ "$rc" -eq 0 ]] || { echo "exit $rc, expected 0 without --connection"; echo "$o"; return 1; }
}

run_test "a sound connection passes silently"       test_sound_connection_passes_silently
run_test "no .exobrain.json fails"                  test_no_config_fails
run_test "no agent connected fails"                 test_no_agent_fails
run_test "stale links fail"                         test_stale_links_fail
run_test "without --connection it stays advisory"   test_advisory_run_still_exits_zero

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    printf "${RED}Failed:${RESET} %s\n" ${FAILURES[*]+"${FAILURES[*]}"}
    exit 1
fi
