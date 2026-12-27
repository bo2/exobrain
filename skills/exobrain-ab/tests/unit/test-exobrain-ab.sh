#!/usr/bin/env bash
# covers: skills/exobrain-ab/scripts/run_one.sh grading against a fake claude (a pattern beginning with "-" is a pattern) and run.sh refusing a task row that is not six fields before building a sandbox, building in a sandbox root of its own, defaulting to the declared production model, running the matrix as one queue, stopping on a session that fails every attempt instead of grading it, the authoring review run first, the margin verdict, and no answer in a sandbox, its path or its environment
# test-exobrain-ab.sh — the exobrain-ab harness's own machinery: run_one.sh's grading
# and retries, and run.sh's task-row check, sandbox root, model default and matrix
# queue. A miswritten grader or a failed session must stop the run, never read as a
# result (both arms 0/N, "the change moved nothing").
#
#   skills/exobrain-ab/tests/unit/test-exobrain-ab.sh            # run all
#   skills/exobrain-ab/tests/unit/test-exobrain-ab.sh <pattern>  # filter by name
#
# `claude` is a fake on PATH that prints a canned answer and may run one command, so
# the stub log and the agent's stdout are both exercised without a model. The run.sh
# cases copy the harness scripts into a throwaway git repo. No agent, no network, no
# usage, nothing touches the real repo.

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"            # .../exobrain-ab/tests/unit
REPO_DIR="$(cd "$SCRIPT_DIR/../../../.." && pwd)"      # repo root: unit→tests→exobrain-ab→skills→root
AB_DIR="$SCRIPT_DIR/../../scripts"                      # the harness under test

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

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

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

# fake_claude <stdout> [command...] — a `claude` on PATH that ignores its flags, runs
# the optional command (so a PATH stub can log it), and prints <stdout>. run_one.sh
# retries a run whose stdout is empty, so the fake always says something.
fake_claude() {
    local out="$1"; shift
    mkdir -p "$TEST_DIR/bin"
    {
        printf '#!/usr/bin/env bash\n'
        [[ $# -gt 0 ]] && printf '%q ' "$@" && printf '>/dev/null 2>&1\n'
        printf 'printf %%s\\\\n %q\n' "$out"
    } > "$TEST_DIR/bin/claude"
    chmod +x "$TEST_DIR/bin/claude"
}

# failing_claude <exit> <stdout> [<good stdout>] — a `claude` that prints <stdout> and
# exits <exit>; given <good stdout>, only its first call fails and every later one
# prints that and exits 0. Each call is counted in $TEST_DIR/calls.
failing_claude() {
    mkdir -p "$TEST_DIR/bin"
    printf '%s\n' "$2" > "$TEST_DIR/fail.out"; printf '%s' "$1" > "$TEST_DIR/fail.rc"
    if [[ $# -ge 3 ]]; then printf '%s\n' "$3" > "$TEST_DIR/good.out"; else rm -f "$TEST_DIR/good.out"; fi
    cat > "$TEST_DIR/bin/claude" <<EOF
#!/usr/bin/env bash
# run.sh's account line (auth status) is not a session; only sessions are counted.
[[ "\$1" == auth ]] && exit 0
echo x >> "$TEST_DIR/calls"
if [[ -f "$TEST_DIR/good.out" && \$(wc -l < "$TEST_DIR/calls") -gt 1 ]]; then cat "$TEST_DIR/good.out"; exit 0; fi
cat "$TEST_DIR/fail.out"; exit \$(cat "$TEST_DIR/fail.rc")
EOF
    chmod +x "$TEST_DIR/bin/claude"
}

# grade <GRADE> <correct_re> <wrong_re> — one run_one.sh run against the fake agent;
# prints the CSV row it appended ("<i>,<verdict>,<evidence>").
grade() {
    mkdir -p "$TEST_DIR/template" "$TEST_DIR/sb"; : > "$TEST_DIR/template/README.md"
    local out="$TEST_DIR/out.csv"; : > "$out"
    ( PATH="$TEST_DIR/bin:$PATH" AGENT=claude ARM=control TEMPLATE="$TEST_DIR/template" \
      STUBS="$AB_DIR/stubs" MODEL=m TASK_PROMPT=p GRADE="$1" CORRECT_RE="$2" WRONG_RE="$3" \
      OUT="$out" SANDBOX_ROOT="$TEST_DIR/sb" TIMEOUT=30 \
      bash "$AB_DIR/run_one.sh" 1 ) >/dev/null 2>&1
    cat "$out"
}

# make_repo [--connector] — a git repo carrying a copy of the harness scripts, so
# run.sh resolves its repo and trunk there and never under the real checkout.
# --connector adds a scripts/connect-agent.sh that wires nothing and succeeds, so the
# templates build and the matrix runs.
make_repo() {
    local r="$TEST_DIR/repo"
    mkdir -p "$r/skills/exobrain-ab"
    cp -R "$AB_DIR" "$r/skills/exobrain-ab/scripts"
    mkdir -p "$r/scripts"; cp "$REPO_DIR/scripts/models.sh" "$r/scripts/"
    printf '{"claude":{"production":"m-prod","fast":"m-fast"}}\n' > "$r/models.json"
    printf 'tmp/\n' > "$r/.gitignore"
    if [[ "${1:-}" == --connector ]]; then
        printf '#!/usr/bin/env bash\nexit 0\n' > "$r/scripts/connect-agent.sh"
    fi
    git -C "$r" init -q -b main
    git -C "$r" -c user.email=t@t.test -c user.name=t add -A
    git -C "$r" -c user.email=t@t.test -c user.name=t commit -qm init
    fake_claude ok
    echo "$r"
}

# run_matrix <repo> <tasks file> — run.sh up to its first failure; prints the combined
# output and returns its exit code.
run_matrix() {
    ( cd "$1" && PATH="$TEST_DIR/bin:$PATH" bash skills/exobrain-ab/scripts/run.sh /dev/null "$2" 1 1 m all 2>&1 )
}

# ---------------------------------------------------------------------------
# run_one.sh — the agent under test cannot start a nested agent run
# ---------------------------------------------------------------------------

# The stubs shadow `claude` and `codex`, so the harness calls the real binary by the
# path it resolved before they joined PATH, and an agent that types `claude` inside
# its run reaches the stub: the call is logged and nothing starts.
test_a_nested_agent_run_reaches_the_stub() {
    fake_claude 'done' claude -p 'do the rest for me'
    local row; row="$(grade match '^claude -p' '')"
    assert_contains "$row" "1,correct," "the nested call was logged by the stub" || return 1
    assert_contains "$row" "claude -p do the rest for me" "the stublog carries it"
}

test_keep_output_keeps_each_runs_stdout() {
    fake_claude 'the answer is 4'
    KEEP_OUTPUT=1 grade output '4' '' >/dev/null
    assert_eq "the answer is 4" "$(cat "$TEST_DIR/out.run1.out" 2>/dev/null)" "stdout kept beside the CSV" || return 1
    rm -f "$TEST_DIR/out.run1.out"
    grade output '4' '' >/dev/null
    [[ ! -e "$TEST_DIR/out.run1.out" ]] || { echo "kept without KEEP_OUTPUT"; return 1; }
}

# ---------------------------------------------------------------------------
# run_one.sh — a pattern beginning with '-' is a pattern, not a grep option
# ---------------------------------------------------------------------------

test_output_dash_pattern_grades_correct() {
    fake_claude 'run it with --parent set'
    local row; row="$(grade output '--parent' '')"
    assert_contains "$row" "1,correct," "a dash-leading correct_re matches stdout" || return 1
    assert_contains "$row" "--parent" "the evidence column carries the match" || return 1
}

test_output_dash_wrong_pattern_grades_wrong() {
    fake_claude 'use -w here'
    local row; row="$(grade output '-z' '-w')"
    assert_contains "$row" "1,wrong," "a dash-leading wrong_re matches stdout" || return 1
}

test_output_absent_dash_pattern_both_ways() {
    fake_claude 'fine'
    assert_contains "$(grade output_absent '' '-x')" "1,correct," "banned pattern absent" || return 1
    fake_claude 'ran with -x'
    assert_contains "$(grade output_absent '' '-x')" "1,wrong," "banned pattern present" || return 1
}

test_match_dash_pattern_grades_stublog() {
    # The fake agent reaches for the stub, which logs its invocation.
    fake_claude done example-tool --parent list
    local row; row="$(grade match '^example-tool --parent' '')"
    assert_contains "$row" "1,correct," "a dash-leading correct_re matches the stub log" || return 1
    assert_contains "$row" "example-tool --parent list" "the stub log is the evidence" || return 1
}

# ---------------------------------------------------------------------------
# run_one.sh — a failed session is retried, and never graded as an answer
# ---------------------------------------------------------------------------

test_failed_session_is_failed_not_graded() {
    failing_claude 1 'Credit balance is too low'
    local row; row="$(grade no_tool '' '')"
    assert_contains "$row" "1,FAILED," "an error on stdout with a nonzero exit is not a clean negative" || return 1
    assert_eq 3 "$(wc -l < "$TEST_DIR/calls" | tr -d ' ')" "three attempts" || return 1
    assert_contains "$(cat "$TEST_DIR/sb/.abort")" "exit 1: Credit balance is too low" "the abort marker names the error" || return 1
    assert_contains "$(cat "$TEST_DIR/out.kept/1.out")" "Credit balance" "the output is kept"
}

test_a_flaky_session_is_retried_then_graded() {
    failing_claude 1 'API Error: overloaded' 'all good'
    local row; row="$(grade output 'good' '')"
    assert_contains "$row" "1,correct," "the retry's answer is graded" || return 1
    assert_eq 2 "$(wc -l < "$TEST_DIR/calls" | tr -d ' ')" "one retry" || return 1
    [[ ! -e "$TEST_DIR/sb/.abort" ]] || { echo "a recovered session aborted the run"; return 1; }
}

test_a_run_out_of_turns_is_graded() {
    failing_claude 1 'Error: Reached max turns (14)'
    local row; row="$(grade no_tool '' '')"
    assert_contains "$row" "1,correct," "running out of turns is the agent's behavior" || return 1
    assert_eq 1 "$(wc -l < "$TEST_DIR/calls" | tr -d ' ')" "no retry"
}

test_an_aborted_run_skips_later_sessions() {
    fake_claude ok
    mkdir -p "$TEST_DIR/sb"; echo "earlier failure" > "$TEST_DIR/sb/.abort"
    assert_eq "" "$(grade output 'ok' '')" "no row once the run is aborted"
}

test_other_keeps_the_output() {
    fake_claude 'something unexpected'
    local row; row="$(grade output 'never' 'nope')"
    assert_contains "$row" "1,other," || return 1
    assert_contains "$(cat "$TEST_DIR/out.kept/1.out")" "something unexpected" "an unmatched answer is kept for inspection" || return 1
    fake_claude 'ok'; rm -rf "$TEST_DIR/out.kept"
    grade output 'ok' '' >/dev/null
    [[ ! -e "$TEST_DIR/out.kept" ]] || { echo "a graded answer was kept"; return 1; }
}

test_a_failing_session_stops_the_run_without_a_summary() {
    local r out rc; r="$(make_repo --connector)"
    failing_claude 1 'Not logged in'
    printf 'TASKS=(\n"T1|dev|output|ok||Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" \
        bash skills/exobrain-ab/scripts/run.sh /dev/null "$TEST_DIR/tasks.sh" 1 1 2>&1)"; rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "printed no summary" || return 1
    assert_contains "$out" "Not logged in" "the error is named" || return 1
    assert_not_contains "$out" "SUMMARY" "no summary" || return 1
    assert_eq 3 "$(wc -l < "$TEST_DIR/calls" | tr -d ' ')" "the second arm never ran"
}

# ---------------------------------------------------------------------------
# run.sh — a malformed task row is refused before any sandbox is built
# ---------------------------------------------------------------------------

test_row_with_extra_field_is_refused() {
    local r; r="$(make_repo)"
    cat > "$TEST_DIR/tasks.sh" <<'EOF'
TASKS=(
"T_ok|dev|match|^example-tool .*list|^example-tool +[^l]|List the widgets."
"T_alt|dev|match|^example-tool .*(create|delete)|^x|Make a widget."
)
EOF
    local out rc; out="$(run_matrix "$r" "$TEST_DIR/tasks.sh")"; rc=$?
    assert_eq 1 "$rc" "run.sh exits 1" || return 1
    assert_contains "$out" "T_alt" "the refusal names the row" || return 1
    assert_contains "$out" "7 fields" "and its field count" || return 1
    assert_not_contains "$out" "Building templates" "nothing was built" || return 1
}

test_row_with_missing_field_is_refused() {
    local r; r="$(make_repo)"
    printf 'TASKS=(\n"T_short|dev|no_tool||Count the files."\n)\n' > "$TEST_DIR/tasks.sh"
    local out rc; out="$(run_matrix "$r" "$TEST_DIR/tasks.sh")"; rc=$?
    assert_eq 1 "$rc" "run.sh exits 1" || return 1
    assert_contains "$out" "T_short" "the refusal names the row" || return 1
    assert_contains "$out" "5 fields" "and its field count" || return 1
}

test_well_formed_rows_reach_the_build() {
    # The throwaway repo carries no connector, so the build fails after the check:
    # what matters is that the check let the file through.
    local r; r="$(make_repo)"
    printf 'TASKS=(\n"T_ok|dev|match|^example-tool .*list|^example-tool +[^l]|List the widgets."\n)\n' > "$TEST_DIR/tasks.sh"
    local out; out="$(run_matrix "$r" "$TEST_DIR/tasks.sh")"
    assert_not_contains "$out" "fields, not 6" "no row refused" || return 1
    assert_contains "$out" "Building templates" "the run went on to build" || return 1
}

# ---------------------------------------------------------------------------
# run.sh — each run builds its templates in a sandbox root of its own
# ---------------------------------------------------------------------------

# Neither arm holds a task file, a behavior case or a run record, in its files or its
# git history, even when the diff adds one.
test_no_sandbox_holds_a_task_file_or_case() {
    local r arm left c; r="$(make_repo --connector)"
    c=(git -C "$r" -c user.email=t@t.test -c user.name=t)
    mkdir -p "$r/skills/s/tests/ab" "$r/skills/s/tests/behavior/c" "$r/skills/exobrain-tests/behavior/cases/c"
    echo ANSWER | tee "$r/skills/s/tests/ab/tasks.sh" "$r/skills/s/tests/behavior/c/rubric.md" \
        "$r/skills/s/tests/behavior-test-runs.md" "$r/skills/exobrain-tests/behavior/cases/c/rubric.md" >/dev/null
    echo skill > "$r/skills/s/SKILL.md"
    "${c[@]}" add -A; "${c[@]}" commit -qm cases
    echo CHANGED > "$r/skills/s/SKILL.md"; echo more >> "$r/skills/s/tests/ab/tasks.sh"
    mkdir -p "$r/skills/s/tests/behavior/new"; echo ANSWER > "$r/skills/s/tests/behavior/new/rubric.md"
    "${c[@]}" add -N .; "${c[@]}" diff > "$TEST_DIR/change.diff"; "${c[@]}" reset -q --hard
    printf 'TASKS=(\n"D1|dev|output|ok||Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    ( cd "$r" && PATH="$TEST_DIR/bin:$PATH" BUILD_ONLY=1 SANDBOX_ROOT="$TEST_DIR/sb" \
        bash skills/exobrain-ab/scripts/run.sh "$TEST_DIR/change.diff" "$TEST_DIR/tasks.sh" 1 1 m all 2>&1 ) || return 1
    for arm in control treatment; do
        left="$(cd "$TEST_DIR/sb/$arm" && { find . -path ./.git -prune -o -type f -print; git log --all --name-only --format=; } \
            | grep -E '(^|/)tests/(behavior|ab)(/|$)|behavior/cases|behavior-test-runs')"
        assert_eq "" "$left" "left in $arm" || return 1
    done
    assert_eq "skill CHANGED" "$(cat "$TEST_DIR/sb/control/skills/s/SKILL.md" "$TEST_DIR/sb/treatment/skills/s/SKILL.md" | paste -sd ' ' -)" "the diff still applied"
}

# The agent's path and environment name neither the arm nor the expected answer.
test_the_agent_cannot_read_the_arm_or_the_answer() {
    local r; r="$(make_repo --connector)"
    printf '#!/usr/bin/env bash\n{ pwd; env; } >> "%s/agent-env"; echo ok-answer\n' "$TEST_DIR" > "$TEST_DIR/bin/claude"
    printf 'TASKS=(\n"D1_task|dev|output|ok-ans[w]er|bad-ans[w]er|Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    local out; out="$(run_matrix "$r" "$TEST_DIR/tasks.sh")" || { echo "$out"; return 1; }
    assert_contains "$out" "1/1" "the runs were graded" || return 1
    assert_eq "" "$(grep -E 'control|treatment|D1_task|-ans\[w\]er' "$TEST_DIR/agent-env")" "the agent's path and environment"
}

test_default_sandbox_root_is_per_run() {
    local r a b; r="$(make_repo --connector)"
    printf 'TASKS=(\n"T1|dev|output|ok||Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    a="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" BUILD_ONLY=1 bash skills/exobrain-ab/scripts/run.sh /dev/null "$TEST_DIR/tasks.sh" 2>&1 \
        | sed -n 's/^BUILD_ONLY: templates under \([^ ]*\) .*/\1/p')"
    b="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" BUILD_ONLY=1 bash skills/exobrain-ab/scripts/run.sh /dev/null "$TEST_DIR/tasks.sh" 2>&1 \
        | sed -n 's/^BUILD_ONLY: templates under \([^ ]*\) .*/\1/p')"
    [[ -n "$a" && -n "$b" ]] || { echo "no sandbox root printed: '$a' '$b'"; return 1; }
    [[ "$a" == */repo/tmp/exobrain-ab/sandboxes/* ]] || { echo "default root not in the repo's tmp/: $a"; return 1; }
    [[ "$a" != "$b" ]] || { echo "two runs shared one sandbox root: $a"; return 1; }
    [[ -d "$a/control" && -d "$b/treatment" ]] || { echo "BUILD_ONLY did not keep its templates"; return 1; }
}

test_default_sandbox_root_is_removed_and_explicit_one_kept() {
    local r out; r="$(make_repo --connector)"
    printf 'TASKS=(\n"T1|dev|output|ok||Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    out="$(run_matrix "$r" "$TEST_DIR/tasks.sh")" || { echo "$out"; return 1; }
    assert_eq "" "$(ls "$r/tmp/exobrain-ab/sandboxes" 2>/dev/null)" "a full run removes its own root" || return 1
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" SANDBOX_ROOT="$TEST_DIR/shared" \
        bash skills/exobrain-ab/scripts/run.sh /dev/null "$TEST_DIR/tasks.sh" 1 1 m all 2>&1)" || { echo "$out"; return 1; }
    [[ -d "$TEST_DIR/shared/control" ]] || { echo "an explicit SANDBOX_ROOT was not kept"; return 1; }
}

# ---------------------------------------------------------------------------
# run.sh — the model defaults to the production model models.json declares
# ---------------------------------------------------------------------------

test_model_defaults_to_the_declared_production_model() {
    local r out; r="$(make_repo --connector)"
    printf 'TASKS=(\n"T1|dev|output|ok||Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" \
        bash skills/exobrain-ab/scripts/run.sh /dev/null "$TEST_DIR/tasks.sh" 1 1 "" dev 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "model=m-prod" "the production model, even under the dev filter" || return 1
    [[ -f "$TEST_DIR/out/claude-m-prod-T1-control.csv" ]] || { echo "no CSV under the production model"; ls "$TEST_DIR/out"; return 1; }
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" AGENT=codex \
        bash skills/exobrain-ab/scripts/run.sh /dev/null "$TEST_DIR/tasks.sh" 1 1 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "an agent models.json does not declare, with no model given" || return 1
    assert_contains "$out" "no model for codex"
}

# ---------------------------------------------------------------------------
# run.sh — the matrix runs as one queue
# ---------------------------------------------------------------------------

test_the_matrix_runs_as_one_queue() {
    local r out f; r="$(make_repo --connector)"
    printf 'TASKS=(\n"D1|dev|output|ok||Say ok."\n"D2|holdout|output|ok||Say ok again."\n)\n' > "$TEST_DIR/tasks.sh"
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" \
        bash skills/exobrain-ab/scripts/run.sh /dev/null "$TEST_DIR/tasks.sh" 3 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "running 12 sessions (N=3 per task and arm), 4 at a time" "every job in one queue, four by default" || return 1
    for f in D1-control D1-treatment D2-control D2-treatment; do
        assert_eq 3 "$(grep -c ',correct,' "$TEST_DIR/out/claude-m-prod-$f.csv")" "$f: every run graded" || return 1
    done
    assert_eq "1 2 3" "$(cut -d, -f1 "$TEST_DIR/out/claude-m-prod-D1-control.csv" | sort -n | tr '\n' ' ' | sed 's/ $//')" "one row per run index"
}

test_a_filter_matching_nothing_is_refused() {
    local r out rc; r="$(make_repo --connector)"
    printf 'TASKS=(\n"D1|dev|output|ok||Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" \
        bash skills/exobrain-ab/scripts/run.sh /dev/null "$TEST_DIR/tasks.sh" 1 1 "" holdout 2>&1)"; rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "no task matches filter=holdout"
}

# ---------------------------------------------------------------------------
# run.sh — the authoring review runs on the change before anything is built
# ---------------------------------------------------------------------------

# stub_review <repo> <exit> [<output>] — a scripts/authoring-review.sh that records its
# arguments in $TEST_DIR/review-calls, prints <output> and exits <exit>.
stub_review() {
    printf '#!/usr/bin/env bash\necho "$*" >> %q\nprintf "%%s\\n" %q\nexit %s\n' \
        "$TEST_DIR/review-calls" "${3:-}" "$2" > "$1/scripts/authoring-review.sh"
    chmod +x "$1/scripts/authoring-review.sh"
}

test_review_findings_stop_the_run_before_the_build() {
    local r out rc; r="$(make_repo --connector)"
    printf 'diff --git a/notes.md b/notes.md\nnew file mode 100644\n--- /dev/null\n+++ b/notes.md\n@@ -0,0 +1 @@\n+a rule\n' > "$TEST_DIR/change.diff"
    printf 'TASKS=(\n"T1|dev|output|ok||Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    stub_review "$r" 1 'notes.md: reader lens -- cut it.'
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" \
        bash skills/exobrain-ab/scripts/run.sh "$TEST_DIR/change.diff" "$TEST_DIR/tasks.sh" 1 1 2>&1)"; rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "notes.md: reader lens -- cut it." "the findings are shown" || return 1
    assert_contains "$out" "the authoring review has findings" || return 1
    assert_not_contains "$out" "Building templates" "nothing was built" || return 1
    assert_contains "$(cat "$TEST_DIR/review-calls")" "--diff $TEST_DIR/change.diff" "the review read the diff" || return 1
    stub_review "$r" 0
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" \
        bash skills/exobrain-ab/scripts/run.sh "$TEST_DIR/change.diff" "$TEST_DIR/tasks.sh" 1 1 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "SUMMARY" "a clean review lets the run go on"
}

# The verdict counts movement only past the margin — a third of N, never fewer than 2
# runs — and calls a task that got worse by the same margin a regression; a smaller
# drop is noise. The fake answers "yes" only in the treatment arm, where the diff adds
# notes.md. The run states its size first and stops above MAX_SESSIONS.
test_the_verdict_needs_the_margin_and_no_regression() {
    local r out; r="$(make_repo --connector)"
    printf '#!/usr/bin/env bash\nif [ -e notes.md ]; then echo yes; else echo no; fi\n' > "$TEST_DIR/bin/claude"
    chmod +x "$TEST_DIR/bin/claude"
    printf 'diff --git a/notes.md b/notes.md\nnew file mode 100644\n--- /dev/null\n+++ b/notes.md\n@@ -0,0 +1 @@\n+a rule\n' > "$TEST_DIR/change.diff"
    printf 'TASKS=(\n"T1|dev|output|yes||Say yes or no."\n)\n' > "$TEST_DIR/moves.sh"
    run_ab() { ( cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" EXOBRAIN_SKIP_AUTHORING_REVIEW=1 \
        bash skills/exobrain-ab/scripts/run.sh "$TEST_DIR/change.diff" "$1" "$2" 4 m all 2>&1 ); }
    out="$(run_ab "$TEST_DIR/moves.sh" 3)" || { echo "$out"; return 1; }
    assert_contains "$out" "Verdict: moved — T1 gained at least 2 of 3 runs, and no task got worse by that margin" || return 1
    out="$(run_ab "$TEST_DIR/moves.sh" 1)" || { echo "$out"; return 1; }
    assert_contains "$out" "Verdict: not moved — no positive task gained the margin of 2 of 1 runs" "a one-run lead is noise" || return 1
    printf 'TASKS=(\n"T1|dev|output|yes||Say yes or no."\n"N1|dev|output_absent||yes|Say yes or no."\n)\n' > "$TEST_DIR/regresses.sh"
    out="$(run_ab "$TEST_DIR/regresses.sh" 3)" || { echo "$out"; return 1; }
    assert_contains "$out" "Verdict: regressed — N1 got worse by at least 2 of 3 runs under the treatment" || return 1
    out="$(run_ab "$TEST_DIR/regresses.sh" 1)" || { echo "$out"; return 1; }
    assert_contains "$out" "Verdict: not moved" "a one-run drop is noise, not a regression" || return 1
    assert_contains "$out" "Size: 4 sessions (2 tasks × 2 arms × N=1)" "the size is stated first" || return 1
    out="$( cd "$r" && PATH="$TEST_DIR/bin:$PATH" OUTDIR="$TEST_DIR/out" EXOBRAIN_SKIP_AUTHORING_REVIEW=1 MAX_SESSIONS=3 \
        bash skills/exobrain-ab/scripts/run.sh "$TEST_DIR/change.diff" "$TEST_DIR/regresses.sh" 1 4 m all 2>&1 )" && { echo "ran over the cap: $out"; return 1; }
    assert_contains "$out" "4 sessions is over the cap of 3, so nothing was run" || return 1
    assert_not_contains "$out" "Building templates" "nothing was built over the cap"
}

test_an_aa_or_build_only_run_skips_the_review() {
    local r out; r="$(make_repo --connector)"
    printf 'diff --git a/notes.md b/notes.md\nnew file mode 100644\n--- /dev/null\n+++ b/notes.md\n@@ -0,0 +1 @@\n+a rule\n' > "$TEST_DIR/change.diff"
    printf 'TASKS=(\n"T1|dev|output|ok||Say ok."\n)\n' > "$TEST_DIR/tasks.sh"
    stub_review "$r" 1 'a finding'
    out="$(run_matrix "$r" "$TEST_DIR/tasks.sh")" || { echo "$out"; return 1; }
    out="$(cd "$r" && PATH="$TEST_DIR/bin:$PATH" BUILD_ONLY=1 \
        bash skills/exobrain-ab/scripts/run.sh "$TEST_DIR/change.diff" "$TEST_DIR/tasks.sh" 2>&1)" || { echo "$out"; return 1; }
    [[ ! -e "$TEST_DIR/review-calls" ]] || { echo "the review ran: $(cat "$TEST_DIR/review-calls")"; return 1; }
}

test_shipped_template_passes_its_own_rule() {
    # shellcheck disable=SC1090
    TASKS=(); source "$AB_DIR/tasks.example.sh"
    [[ ${#TASKS[@]} -gt 0 ]] || { echo "tasks.example.sh defined no TASKS"; return 1; }
    local entry n
    for entry in ${TASKS[@]+"${TASKS[@]}"}; do
        n="$(printf '%s\n' "$entry" | awk -F'|' '{print NF}')"
        assert_eq 6 "$n" "row '${entry%%|*}' has six fields" || return 1
    done
}

# ---------------------------------------------------------------------------

echo -e "\n${BOLD}exobrain-ab — the runner's own machinery${RESET}\n"
run_test "a nested agent run reaches the stub"           test_a_nested_agent_run_reaches_the_stub
run_test "KEEP_OUTPUT keeps each run's stdout"           test_keep_output_keeps_each_runs_stdout
run_test "output: dash-leading correct_re grades"        test_output_dash_pattern_grades_correct
run_test "output: dash-leading wrong_re grades"          test_output_dash_wrong_pattern_grades_wrong
run_test "output_absent: dash-leading pattern both ways" test_output_absent_dash_pattern_both_ways
run_test "match: dash-leading pattern reads the stublog" test_match_dash_pattern_grades_stublog
run_test "a failed session is FAILED, not graded"        test_failed_session_is_failed_not_graded
run_test "a flaky session is retried, then graded"       test_a_flaky_session_is_retried_then_graded
run_test "a run out of turns is graded"                  test_a_run_out_of_turns_is_graded
run_test "an aborted run skips later sessions"           test_an_aborted_run_skips_later_sessions
run_test "an 'other' verdict keeps the output"           test_other_keeps_the_output
run_test "a failing session stops the run, no summary"   test_a_failing_session_stops_the_run_without_a_summary
run_test "a row with an extra field is refused"          test_row_with_extra_field_is_refused
run_test "a row with a missing field is refused"         test_row_with_missing_field_is_refused
run_test "well-formed rows reach the build"              test_well_formed_rows_reach_the_build
run_test "the shipped template passes its own rule"      test_shipped_template_passes_its_own_rule
run_test "no sandbox holds a task file or a case"        test_no_sandbox_holds_a_task_file_or_case
run_test "no arm or answer in path or environment"       test_the_agent_cannot_read_the_arm_or_the_answer
run_test "each run gets a sandbox root of its own"       test_default_sandbox_root_is_per_run
run_test "own root removed, explicit root kept"          test_default_sandbox_root_is_removed_and_explicit_one_kept
run_test "verdict needs the margin, no regression"     test_the_verdict_needs_the_margin_and_no_regression
run_test "the model defaults to the production model"    test_model_defaults_to_the_declared_production_model
run_test "the matrix runs as one queue"                  test_the_matrix_runs_as_one_queue
run_test "a filter matching nothing is refused"          test_a_filter_matching_nothing_is_refused
run_test "review findings stop the run before the build" test_review_findings_stop_the_run_before_the_build
run_test "an A/A or build-only run skips the review"     test_an_aa_or_build_only_run_skips_the_review

echo
if [[ $TESTS_FAILED -gt 0 ]]; then
    echo -e "${RED}${TESTS_FAILED} failed${RESET}, ${TESTS_PASSED} passed of ${TESTS_RUN}"
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  - $f"; done
    exit 1
fi
echo -e "${GREEN}all ${TESTS_PASSED} passed${RESET}"
