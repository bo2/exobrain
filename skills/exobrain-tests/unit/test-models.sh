#!/usr/bin/env bash
# covers: scripts/models.sh (the production and fast model models.json declares per agent) and the models.json shape check in validate-exobrain.sh
# test-models.sh — models.json and what reads it: scripts/models.sh (the declared
# production and fast models, nothing for an undeclared agent) and the models.json
# shape check in validate-exobrain.sh.
#
#   skills/exobrain-tests/unit/test-models.sh            # run all
#   skills/exobrain-tests/unit/test-models.sh <pattern>  # filter by name
#
# Fixtures are throwaway git repos carrying copies of the scripts. No agent, no
# network, nothing touches the real repo.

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

assert_eq()           { [[ "$1" == "$2" ]] || { echo "ASSERT_EQ${3:+ ($3)}: expected '$1', got '$2'"; return 1; }; }
assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in:"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' present in:"; echo "$1"; return 1; }; }

# make_repo [<models.json content>] — a minimal exobrain with the scripts under test.
make_repo() {
    local r="$TEST_DIR/exobrain"
    mkdir -p "$r/scripts"
    cp "$SCRIPTS_DIR/models.sh" "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$r/scripts/"
    printf '# Exobrain\n' > "$r/AGENTS.md"
    printf '{"skills":[]}\n' > "$r/skills.json"
    [[ $# -eq 0 ]] || printf '%s\n' "$1" > "$r/models.json"
    echo "$r"
}

models()   { bash "$1/scripts/models.sh" "${@:2}"; }
validate() {
    git -C "$1" init -q -b main
    git -C "$1" -c user.email=t@t.test -c user.name=t add -A
    git -C "$1" -c user.email=t@t.test -c user.name=t commit -qm fixture
    git -C "$1" update-ref refs/remotes/origin/main HEAD
    (cd "$1" && bash scripts/validate-exobrain.sh 2>&1)
}

# ---------------------------------------------------------------------------

test_declared_production_and_fast() {
    local r; r="$(make_repo '{"$schema":"./models.schema.json","claude":{"production":"m-prod","fast":"m-fast"},"codex":{"production":"g-prod"}}')"
    assert_eq m-prod "$(models "$r" production claude)" || return 1
    assert_eq m-fast "$(models "$r" fast claude)" || return 1
    assert_eq g-prod "$(models "$r" fast codex)" "fast falls back to production" || return 1
    assert_eq m-prod "$(models "$r" judge claude)" "judge falls back to production" || return 1
    printf '{"claude":{"production":"m-prod","judge":"m-judge"}}\n' > "$r/models.json"
    assert_eq m-judge "$(models "$r" judge claude)" || return 1
    assert_not_contains "$(validate "$r")" "models.json" "a judge entry is valid"
}

test_undeclared_prints_nothing() {
    local r; r="$(make_repo '{"claude":{"production":"m-prod"}}')"
    assert_eq "" "$(models "$r" production codex)" "an agent the file does not declare" || return 1
    rm "$r/models.json"
    assert_eq "" "$(models "$r" production claude)" "no models.json" || return 1
    models "$r" production claude || { echo "an undeclared model is not an error"; return 1; }
}

test_usage_errors_exit_2() {
    local r rc; r="$(make_repo '{}')"
    models "$r" newest claude >/dev/null 2>&1; rc=$?
    assert_eq 2 "$rc" "unknown mode" || return 1
    models "$r" production >/dev/null 2>&1; rc=$?
    assert_eq 2 "$rc" "missing agent"
}

test_shipped_models_json_is_well_formed() {
    local r out; r="$(make_repo "$(cat "$REPO_DIR/models.json")")"
    out="$(validate "$r")"
    assert_not_contains "$out" "models.json" "the file the seed ships passes its own check" || return 1
    [[ -n "$(models "$r" production claude)" ]] || { echo "the shipped file declares no claude production model"; return 1; }
}

test_validator_checks_the_shape() {
    local r out
    r="$(make_repo '{"claude":{"production":"opus","fast":"","judge":""},"gemini":{"production":"x"},"codex":{"fast":"y","effort":"high"}}')"
    out="$(validate "$r")"
    assert_contains "$out" "models.json: claude has an empty fast model" || return 1
    assert_contains "$out" "models.json: claude has an empty judge model" || return 1
    assert_contains "$out" "models.json: gemini is not an agent the harnesses run" || return 1
    assert_contains "$out" "models.json: codex needs a non-empty production model" || return 1
    assert_contains "$out" "models.json: codex has an unknown key effort" || return 1
    rm -rf "$r"; r="$(make_repo '{"claude": ')"
    out="$(validate "$r")"
    assert_contains "$out" "Invalid JSON: models.json"
}

# ---------------------------------------------------------------------------

command -v jq >/dev/null || { echo "jq not on PATH" >&2; exit 2; }

run_test declared_production_and_fast        test_declared_production_and_fast
run_test undeclared_prints_nothing           test_undeclared_prints_nothing
run_test usage_errors_exit_2                 test_usage_errors_exit_2
run_test shipped_models_json_is_well_formed  test_shipped_models_json_is_well_formed
run_test validator_checks_the_shape          test_validator_checks_the_shape

echo ""
if [[ $TESTS_FAILED -gt 0 ]]; then
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" ${FAILURES[*]+"${FAILURES[*]}"}
    exit 1
fi
printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
