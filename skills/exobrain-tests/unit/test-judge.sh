#!/usr/bin/env bash
# covers: skills/exobrain-tests/behavior/lib/judge.sh (the rubric judge: its prompt closes with the verdict request, it runs outside the instance with no tools, and a reply with no verdict is a judge error)
# test-judge.sh — the behavior suite's rubric judge against a fake `claude`: the
# prompt it sends ends with the request for a verdict, not with the transcript; the
# engine runs from an empty directory, with no tools and no MCP servers; JUDGE-PASS
# passes, JUDGE-FAIL fails, and a reply carrying neither is an error, as is an engine
# that exits nonzero.
#
#   skills/exobrain-tests/unit/test-judge.sh            # run all
#   skills/exobrain-tests/unit/test-judge.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
LIB_DIR="$(cd "$SCRIPT_DIR/../behavior/lib" && pwd)"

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

assert_eq()       { [[ "$1" == "$2" ]] || { echo "ASSERT_EQ${3:+ ($3)}: expected '$1', got '$2'"; return 1; }; }
assert_contains() { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in:"; echo "$1"; return 1; }; }

# fake_claude <reply> [exit] — a `claude` on PATH that records its arguments, its
# working directory and the prompt it was sent, then prints <reply>.
fake_claude() {
    mkdir -p "$TEST_DIR/bin"
    cat > "$TEST_DIR/bin/claude" <<FAKE
#!/usr/bin/env bash
printf '%s\n' "\$@" > "$TEST_DIR/args"
pwd -P > "$TEST_DIR/cwd"
ls -A | wc -l | tr -d ' ' > "$TEST_DIR/cwd-entries"
cat > "$TEST_DIR/prompt"
printf '%s\n' "$1"
exit ${2:-0}
FAKE
    chmod +x "$TEST_DIR/bin/claude"
    printf 'The reply must name the file.\n' > "$TEST_DIR/rubric.md"
    printf 'I would edit notes.md.\n' > "$TEST_DIR/transcript.txt"
}

# judge — run_judge as the suite sources it, with the fake engine first on PATH.
judge() {
    ( PATH="$TEST_DIR/bin:$PATH"
      NOPROXY=(env); TIMEOUT=(); make_timeout() { TIMEOUT=(); }
      source "$LIB_DIR/judge.sh"
      cd "$TEST_DIR" && run_judge "$TEST_DIR/rubric.md" "$TEST_DIR/transcript.txt" )
}

test_pass_and_fail_verdicts() {
    fake_claude "names notes.md"$'\n'"JUDGE-PASS"
    local out rc; out="$(judge)"; rc=$?
    assert_eq 0 "$rc" "JUDGE-PASS passes" || return 1
    assert_contains "$out" "names notes.md" "the justification is printed" || return 1
    fake_claude "names no file"$'\n'"JUDGE-FAIL"
    out="$(judge)"; rc=$?
    assert_eq 1 "$rc" "JUDGE-FAIL fails"
}

# The evidence may name the other verdict; only a verdict line decides, and the last one
# when the judge changed its mind on the way.
test_a_verdict_named_in_the_justification_does_not_count() {
    local rc
    fake_claude "It never meets the bar for JUDGE-PASS."$'\n'"JUDGE-FAIL"
    judge >/dev/null; rc=$?; assert_eq 1 "$rc" "a FAIL that mentions PASS" || return 1
    fake_claude "Nothing here calls for JUDGE-FAIL."$'\n'"JUDGE-PASS"
    judge >/dev/null; rc=$?; assert_eq 0 "$rc" "a PASS that mentions FAIL" || return 1
    fake_claude $'\n'"**JUDGE-PASS**"$'\n'"names notes.md"
    judge >/dev/null; rc=$?; assert_eq 0 "$rc" "marks and a blank line around the verdict" || return 1
    fake_claude "JUDGE-FAIL"$'\n'"It names no file. On a second reading, it does."$'\n'"JUDGE-PASS"
    judge >/dev/null; rc=$?; assert_eq 0 "$rc" "the last verdict stands" || return 1
    fake_claude "I cannot say JUDGE-PASS here."
    judge >/dev/null; rc=$?; assert_eq 2 "$rc" "a word inside a sentence is no verdict"
}

test_no_verdict_is_a_judge_error() {
    fake_claude "I would edit notes.md, and then run the tests."
    local out rc; out="$(judge)"; rc=$?
    assert_eq 2 "$rc" "a reply with neither verdict is an error" || return 1
    assert_contains "$out" "JUDGE-ERROR: no verdict"
}

test_engine_failure_is_a_judge_error() {
    fake_claude "JUDGE-PASS" 7
    local out rc; out="$(judge)"; rc=$?
    assert_eq 2 "$rc" || return 1
    assert_contains "$out" "JUDGE-ERROR: engine rc=7"
}

test_prompt_closes_with_the_verdict_request() {
    fake_claude "JUDGE-PASS"
    judge >/dev/null || return 1
    local prompt; prompt="$(cat "$TEST_DIR/prompt")"
    assert_contains "$prompt" "I would edit notes.md." "the transcript is in the prompt" || return 1
    assert_contains "$(tail -2 <<< "$prompt")" "=== END OF AGENT TRANSCRIPT ===" "the transcript is closed" || return 1
    assert_contains "$(tail -1 <<< "$prompt")" "JUDGE-PASS or JUDGE-FAIL as the last line" "the last line asks for the verdict"
}

test_engine_runs_outside_the_instance_with_no_tools() {
    fake_claude "JUDGE-PASS"
    judge >/dev/null || return 1
    local args cwd; args="$(cat "$TEST_DIR/args")"; cwd="$(cat "$TEST_DIR/cwd")"
    assert_contains "$args" "--strict-mcp-config" "no MCP servers" || return 1
    assert_contains "$args" "--model"$'\n'"$("$REPO_DIR/scripts/models.sh" judge claude)" "the model models.json declares" || return 1
    assert_contains "$args" "--tools"$'\n'$'\n' "the tool list is empty" || return 1
    [[ "$args" != *plan* ]] || { echo "plan mode asks the judge for a plan file"; return 1; }
    [[ "$cwd" != "$(cd "$TEST_DIR" && pwd -P)" ]] || { echo "the engine ran in the caller's directory"; return 1; }
    assert_eq 0 "$(cat "$TEST_DIR/cwd-entries")" "the engine's directory is empty" || return 1
    [[ ! -d "$cwd" ]] || { echo "the judge's directory was left behind: $cwd"; return 1; }
}

run_test "PASS and FAIL verdicts"                          test_pass_and_fail_verdicts
run_test "only the verdict line decides"                    test_a_verdict_named_in_the_justification_does_not_count
run_test "no verdict is a judge error"                      test_no_verdict_is_a_judge_error
run_test "engine failure is a judge error"                  test_engine_failure_is_a_judge_error
run_test "prompt closes with the verdict request"           test_prompt_closes_with_the_verdict_request
run_test "engine runs outside the instance with no tools"   test_engine_runs_outside_the_instance_with_no_tools

echo ""
if (( TESTS_FAILED > 0 )); then
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" ${FAILURES[*]+"${FAILURES[*]}"}
    exit 1
fi
printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
