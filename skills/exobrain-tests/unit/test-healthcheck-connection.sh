#!/usr/bin/env bash
# covers: exobrain-healthcheck.sh --connection (the check land.sh runs before a land: set up, an agent connected, its links current; Claude's and Codex's context and skills checked alike in the checkout the session is in, a worktree included)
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
    cp "$SCRIPTS_DIR"/{exobrain-healthcheck,skills-registry}.sh "$repo/scripts/"
    [[ "${1:-}" == "--no-config" ]] || printf '{"connected_scopes": []}\n' > "$repo/.exobrain.json"
    echo "$repo"
}

# connect_claude <repo> — the context connect-agent.sh writes for Claude, and a live skill link.
connect_claude() {
    mkdir -p "$1/.claude/skills" "$1/skill-src"
    printf '@connected-scopes.md\n@optional-skills.md\n' > "$1/.claude/CLAUDE.md"
    printf '# x\n' | tee "$1/.claude/connected-scopes.md" > "$1/.claude/optional-skills.md"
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

# bare_worktree — a repo with one always-tier skill, connected for both agents, and a
# worktree of it made with plain git; sets MAIN and WT.
bare_worktree() {
    local a root; root="$(cd "$TEST_DIR" && pwd -P)"; MAIN="$root/main"; WT="$root/wt"
    mkdir -p "$MAIN/scripts" "$MAIN/skills/s1"
    cp "$SCRIPTS_DIR"/{exobrain-healthcheck,skills-registry,link-worktree}.sh "$MAIN/scripts/"
    printf '# skill\n' > "$MAIN/skills/s1/SKILL.md"; printf '# root\n' > "$MAIN/AGENTS.md"
    printf '{"skills": [{"name": "s1", "owner": "x", "tier": "always", "force": true}]}\n' > "$MAIN/skills.json"
    printf '.claude/\n.agents/\n.codex\n.exobrain.json\nAGENTS.override.md\n' > "$MAIN/.gitignore"
    git -C "$MAIN" init -q; git -C "$MAIN" add -A
    git -C "$MAIN" -c user.name=t -c user.email=t@t.test commit -q --no-gpg-sign -m base
    printf '{"connected_scopes": []}\n' > "$MAIN/.exobrain.json"
    connect_claude "$MAIN"; mkdir -p "$MAIN/.codex" "$MAIN/.agents/skills"; printf 'x\n' > "$MAIN/AGENTS.override.md"
    rm "$MAIN/.claude/skills/a-skill"
    for a in .claude .agents; do ln -s "$MAIN/skills/s1" "$MAIN/$a/skills/s1"; done
    git -C "$MAIN" worktree add -q --detach "$WT"
}

test_unlinked_worktree_named_for_each_agent() {
    local a o; bare_worktree
    for a in claude codex; do
        o="$(bash "$MAIN/scripts/exobrain-healthcheck.sh" --connection "$a" 2>&1)" || { echo "$a: the main checkout fails: $o"; return 1; }
        o="$(bash "$WT/scripts/exobrain-healthcheck.sh" --connection "$a" 2>&1)" && { echo "$a: a bare worktree passed"; return 1; }
        [[ "$(wc -l <<< "$o")" -eq 1 ]] || { echo "$a: expected one line, got:"; echo "$o"; return 1; }
        assert_contains "$o" "$a: missing in $WT: " && assert_contains "$o" "skill s1" \
            && assert_contains "$o" "cd \"$WT\" && scripts/link-worktree.sh" || return 1
    done
    o="$(bash "$WT/scripts/exobrain-healthcheck.sh" claude 2>&1)"
    assert_contains "$o" "claude: missing in $WT: .claude/CLAUDE.md, .claude/connected-scopes.md" "the session-start run says it too" || return 1
    ( cd "$WT" && bash scripts/link-worktree.sh ) >/dev/null 2>&1 || { echo "the named repair failed"; return 1; }
    o="$(bash "$WT/scripts/exobrain-healthcheck.sh" --connection 2>&1)" || { echo "still failing after the repair: $o"; return 1; }
}

test_a_missing_import_is_named() {
    local r o; r="$(setup_repo)"; connect_claude "$r"; rm "$r/.claude/optional-skills.md"
    o="$(check "$r")" && { echo "passed without an imported index"; return 1; }
    assert_contains "$o" ".claude/optional-skills.md" && assert_contains "$o" "connect-agent.sh claude --relink"
}

run_test "a sound connection passes silently"       test_sound_connection_passes_silently
run_test "no .exobrain.json fails"                  test_no_config_fails
run_test "no agent connected fails"                 test_no_agent_fails
run_test "stale links fail"                         test_stale_links_fail
run_test "an unlinked worktree: named for each agent" test_unlinked_worktree_named_for_each_agent
run_test "a missing generated import is named"      test_a_missing_import_is_named
run_test "without --connection it stays advisory"   test_advisory_run_still_exits_zero

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    printf "${RED}Failed:${RESET} %s\n" ${FAILURES[*]+"${FAILURES[*]}"}
    exit 1
fi
