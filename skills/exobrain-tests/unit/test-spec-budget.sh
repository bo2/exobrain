#!/usr/bin/env bash
# covers: the auto-load word budgets: a changed spec past its budget in validate-exobrain.sh, the scopes.json budgets shape, the context total in exobrain-healthcheck.sh, and --session-start, which prints no notice to a scripted session and each note once a day to an interactive one
# test-spec-budget.sh — the auto-load word budgets: validate-exobrain.sh refuses a
# changed AGENTS.md or agent sidecar past its budget (scopes.json's budgets block —
# spec_words_for.<path>, else spec_words_root / spec_words — else the defaults) and
# names the budget and what set it; an unchanged file over budget is grandfathered; a
# README is not a spec; the block's shape is checked. exobrain-healthcheck.sh names
# the words a connected agent auto-loads once past budgets.context_words, and stays
# advisory.
#
#   skills/exobrain-tests/unit/test-spec-budget.sh            # run all
#   skills/exobrain-tests/unit/test-spec-budget.sh <pattern>  # filter by name
#
# The validator cases are diff-scoped, so each builds a real git repo with a base
# commit and a default-branch ref; the healthcheck cases build a fake exobrain
# outside any git repository, so the healthcheck's MAIN resolves to the fixture.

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

# words <n> — a two-word heading plus n words.
words() { local n="$1" i; printf '# Spec\n\n'; for ((i = 1; i <= n; i++)); do printf 'rule '; done; printf '\n'; }

make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts people/alex
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" scripts/
    printf '# Exobrain\n' > AGENTS.md
    printf '# alex\n' > people/alex/AGENTS.md
    printf '{"scopes":[]}\n' > scopes.json
    printf '{"skills":[]}\n' > skills.json
    git add -A && git commit -qm base
    git update-ref refs/remotes/origin/main HEAD
}

commit_all() { git add -A && git commit -qm change; }
check() { bash scripts/validate-exobrain.sh 2>&1; }

test_root_spec_over_the_default_is_refused() {
    make_repo || return 1
    words 1600 > AGENTS.md
    words 1600 > CODEX.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "auto-loaded spec over budget: AGENTS.md is 1602 words, budget 1500 (the default; scopes.json's budgets.spec_words_root" || return 1
    assert_contains "$out" "CODEX.md is 1602 words" "a root sidecar takes the root budget"
}

test_scope_spec_has_the_smaller_default() {
    make_repo || return 1
    words 450 > people/alex/AGENTS.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "people/alex/AGENTS.md is 452 words, budget 400 (the default; scopes.json's budgets.spec_words," || return 1
    words 350 > people/alex/AGENTS.md
    git commit -qam smaller
    out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "over budget"
}

test_unchanged_offender_is_grandfathered_and_readme_is_not_a_spec() {
    make_repo || return 1
    words 1600 > AGENTS.md
    commit_all
    git update-ref refs/remotes/origin/main HEAD
    words 3000 > README.md
    words 3000 > people/alex/README.md
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "over budget"
}

test_budgets_come_from_scopes_json() {
    make_repo || return 1
    words 450 > people/alex/AGENTS.md
    printf '{"scopes": [], "budgets": {"spec_words": 500}}\n' > scopes.json
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "over budget" "the scope budget in scopes.json holds" || return 1
    printf '{"scopes": [], "budgets": {"spec_words": 300}}\n' > scopes.json
    git commit -qam tighter
    out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "people/alex/AGENTS.md is 452 words, budget 300 (budgets.spec_words in scopes.json)" "names where the budget is set"
}

test_a_file_budget_wins_over_its_scope() {
    make_repo || return 1
    words 450 > people/alex/AGENTS.md
    printf '{"scopes": [], "budgets": {"spec_words": 300, "spec_words_for": {"people/alex/AGENTS.md": 500}}}\n' > scopes.json
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "over budget" || return 1
    printf '{"scopes": [], "budgets": {"spec_words": 900, "spec_words_for": {"people/alex/AGENTS.md": 420}}}\n' > scopes.json
    git commit -qam tighter
    out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "budget 420 (budgets.spec_words_for in scopes.json)"
}

test_a_malformed_budgets_block_is_refused() {
    make_repo || return 1
    printf '{"scopes": [], "budgets": {"spec_words": "many", "context_words": 0, "spec_word": 300, "spec_words_for": {"people/alex/AGENTS.md": 1.5}}}\n' > scopes.json
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "scopes.json: budgets.spec_words is not a word count" || return 1
    assert_contains "$out" "scopes.json: budgets.context_words is not a word count" "zero is no budget" || return 1
    assert_contains "$out" "scopes.json: budgets.spec_word is not a budget" "a misspelt key" || return 1
    assert_contains "$out" "scopes.json: budgets.spec_words_for.people/alex/AGENTS.md is not a word count" || return 1
    printf '{"scopes": [], "budgets": [1]}\n' > scopes.json
    git commit -qam array
    out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "scopes.json: budgets.(the block) is not an object"
}

# hc_repo <root-spec-words> — a fake exobrain connected for Claude: the root CLAUDE.md
# imports the root AGENTS.md, the generated .claude/CLAUDE.md imports the manifest and
# one index, the manifest imports a scope's AGENTS.md and the root AGENTS.md again
# (counted once).
hc_repo() {
    local repo="$TEST_DIR/exobrain"
    mkdir -p "$repo/scripts" "$repo/.claude" "$repo/people/alex"
    cp "$SCRIPTS_DIR/exobrain-healthcheck.sh" "$repo/scripts/"
    printf '{"connected_scopes": ["people/alex"]}\n' > "$repo/.exobrain.json"
    printf '{"scopes": []}\n' > "$repo/scopes.json"
    words "$1" > "$repo/AGENTS.md"
    words 18 > "$repo/people/alex/AGENTS.md"
    printf 'seven words of sidecar prose here and\n@AGENTS.md\n' > "$repo/CLAUDE.md"
    printf '@connected-scopes.md\n@optional-skills.md\n' > "$repo/.claude/CLAUDE.md"
    printf '@../people/alex/AGENTS.md\n@../AGENTS.md\n' > "$repo/.claude/connected-scopes.md"
    words 8 > "$repo/.claude/optional-skills.md"
    echo "$repo"
}

healthcheck() { (cd "$1" && bash scripts/exobrain-healthcheck.sh claude 2>&1); }

# Words for hc_repo 100: AGENTS.md 102, CLAUDE.md 8 (its import line included), the generated
# CLAUDE.md 2, the manifest 2, the scope spec 20, the index 10 — 144.
test_context_past_its_budget_is_named() {
    local r o rc; r="$(hc_repo 100)"
    printf '{"scopes": [], "budgets": {"context_words": 50}}\n' > "$r/scopes.json"
    o="$(healthcheck "$r")" && rc=0 || rc=$?
    [[ "$rc" -eq 0 ]] || { echo "exit $rc, expected 0 (advisory)"; echo "$o"; return 1; }
    assert_contains "$o" "⚠ context: claude auto-loads 144 words (~187 tokens) every session, past the budget of 50 (budgets.context_words in scopes.json)"
}

test_context_under_its_budget_is_silent() {
    local r o; r="$(hc_repo 100)"
    o="$(healthcheck "$r")"
    assert_not_contains "$o" "context:"
}

test_context_default_applies() {
    local r o; r="$(hc_repo 4500)"
    o="$(healthcheck "$r")"
    assert_contains "$o" "auto-loads 4544 words" || return 1
    assert_contains "$o" "(the default; budgets.context_words in scopes.json, or in this machine's .exobrain.json, sets another)"
}

# The machine's own budget wins over the repository's, in both directions.
test_a_machine_sets_its_own_context_budget() {
    local r o; r="$(hc_repo 100)"
    printf '{"scopes": [], "budgets": {"context_words": 50}}\n' > "$r/scopes.json"
    printf '{"connected_scopes": ["people/alex"], "budgets": {"context_words": 200}}\n' > "$r/.exobrain.json"
    o="$(healthcheck "$r")"
    assert_not_contains "$o" "context:" || { echo "a machine budget above the total must silence the repository's lower one"; return 1; }
    printf '{"scopes": [], "budgets": {"context_words": 500}}\n' > "$r/scopes.json"
    printf '{"connected_scopes": ["people/alex"], "budgets": {"context_words": 60}}\n' > "$r/.exobrain.json"
    o="$(healthcheck "$r")"
    assert_contains "$o" "past the budget of 60 (budgets.context_words in this machine's .exobrain.json)"
}

test_a_malformed_machine_budget_is_named_and_ignored() {
    local r o bad; r="$(hc_repo 100)"
    printf '{"scopes": [], "budgets": {"context_words": 50}}\n' > "$r/scopes.json"
    for bad in '"many"' 0 -5 1.5; do
        printf '{"connected_scopes": ["people/alex"], "budgets": {"context_words": %s}}\n' "$bad" > "$r/.exobrain.json"
        o="$(healthcheck "$r")"
        assert_contains "$o" "budgets.context_words in this machine's .exobrain.json is not a positive whole number — ignored" || { echo "value: $bad"; return 1; }
        assert_contains "$o" "past the budget of 50 (budgets.context_words in scopes.json)" || { echo "value: $bad"; return 1; }
    done
}

# hook_run <repo> <entrypoint> — the SessionStart hook's call.
hook_run() { (cd "$1" && CLAUDE_CODE_ENTRYPOINT="$2" bash scripts/exobrain-healthcheck.sh claude --session-start 2>&1); }

test_scripted_session_start_prints_only_the_clock() {
    local r o; r="$(hc_repo 4500)"
    o="$(hook_run "$r" sdk-cli)" || { echo "nonzero exit"; return 1; }
    [[ "$o" == "Local time: "* && "$(wc -l <<<"$o" | tr -d ' ')" == 1 ]] || { echo "more than the clock line:"; echo "$o"; return 1; }
    assert_contains "$(hook_run "$r" cli)" "auto-loads" "an interactive session is told" || return 1
    assert_contains "$(CLAUDE_CODE_ENTRYPOINT=sdk-cli healthcheck "$r")" "auto-loads" "a check run by hand reports from any session"
}

test_a_note_prints_once_a_day() {
    local r o f; r="$(hc_repo 4500)"; f="$r/tmp/healthcheck-notes.claude"
    assert_contains "$(hook_run "$r" cli)" "auto-loads" "the day's first session" || return 1
    echo "three more words" >> "$r/AGENTS.md"
    o="$(hook_run "$r" cli)"
    assert_not_contains "$o" "auto-loads" "a later one, though the count moved" || return 1
    assert_contains "$o" "Local time: " "the clock prints every time" || return 1
    assert_contains "$(healthcheck "$r")" "auto-loads" "by hand it always reports" || return 1
    { echo 2020-01-01; sed 1d "$f"; } > "$f.new" && mv "$f.new" "$f"
    assert_contains "$(hook_run "$r" cli)" "auto-loads" "the next day it prints again"
}

test_a_connection_problem_prints_every_session() {
    local r; r="$(hc_repo 4500)"; rm "$r/.claude/connected-scopes.md"
    hook_run "$r" cli >/dev/null
    assert_contains "$(hook_run "$r" cli)" "connection needs attention"
}

run_test "a scripted session start prints only the clock" test_scripted_session_start_prints_only_the_clock
run_test "a note prints once a day"                       test_a_note_prints_once_a_day
run_test "a connection problem prints every session"      test_a_connection_problem_prints_every_session
run_test "root spec over the default is refused"          test_root_spec_over_the_default_is_refused
run_test "scope spec has the smaller default"             test_scope_spec_has_the_smaller_default
run_test "unchanged offender grandfathered; README free"  test_unchanged_offender_is_grandfathered_and_readme_is_not_a_spec
run_test "budgets come from scopes.json"                  test_budgets_come_from_scopes_json
run_test "a file budget wins over its scope"              test_a_file_budget_wins_over_its_scope
run_test "a malformed budgets block is refused"           test_a_malformed_budgets_block_is_refused
run_test "context past its budget is named"               test_context_past_its_budget_is_named
run_test "context under its budget is silent"             test_context_under_its_budget_is_silent
run_test "the context default applies"                    test_context_default_applies
run_test "a machine sets its own context budget"          test_a_machine_sets_its_own_context_budget
run_test "a malformed machine budget is named and ignored" test_a_malformed_machine_budget_is_named_and_ignored

echo ""
printf "Ran %d  ${GREEN}passed %d${RESET}  ${RED}failed %d${RESET}\n" "$TESTS_RUN" "$TESTS_PASSED" "$TESTS_FAILED"
if [[ $TESTS_FAILED -gt 0 ]]; then printf 'Failures: %s\n' ${FAILURES[*]+"${FAILURES[*]}"}; exit 1; fi
exit 0
