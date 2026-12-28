#!/usr/bin/env bash
# covers: skills/exobrain-tests/unit/run.sh (which harnesses it discovers and where, the covers line it lists, --harnesses, --filter, --affected, --jobs, and its exit codes)
# test-unit-runner.sh — the unit suite's own runner: it holds no list of harnesses
# but discovers every test-<name>.sh in its own unit/ and in each tests/unit/ of the
# root, a scope, or a skill, and never one in a clone, scratch, a content tree, or a
# tests/ directory of another kind. --affected picks the harnesses a change reaches,
# and all of them when it cannot tell.
#
#   skills/exobrain-tests/unit/test-unit-runner.sh            # run all
#   skills/exobrain-tests/unit/test-unit-runner.sh <pattern>  # filter by name
#
# Each test copies run.sh into a fake instance whose harnesses only echo their name
# and filter, so nothing here runs a real harness. No agent, no network, no usage.

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"            # .../exobrain-tests/unit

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
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' unexpectedly present"; return 1; }; }

# harness <path> [exit code] — a harness that prints its name and filter, then exits.
harness() {
    local n="${1##*/test-}"; n="${n%.sh}"
    mkdir -p "$(dirname "$INST/$1")"
    printf '#!/usr/bin/env bash\n# covers: what %s tests\necho "ran %s filter=${1:-}"\nexit %s\n' \
        "$n" "$n" "${2:-0}" > "$INST/$1"
}

# make_instance — run.sh in a fake instance with harnesses in every place it looks
# and in places it must not.
make_instance() {
    INST="$TEST_DIR/inst"
    mkdir -p "$INST/skills/exobrain-tests/unit" "$INST/people/p/skills/s"
    cp "$SCRIPT_DIR/run.sh" "$INST/skills/exobrain-tests/unit/run.sh"
    printf '# p\n' > "$INST/people/p/AGENTS.md"
    harness skills/exobrain-tests/unit/test-suite.sh
    harness skills/k/tests/unit/test-skill.sh
    harness tests/unit/test-root.sh
    harness people/p/tests/unit/test-scope.sh
    harness people/p/skills/s/tests/unit/test-scope-skill.sh
    harness knowledge/d/tests/unit/test-in-content.sh
    harness people/nope/tests/unit/test-no-scope.sh
    harness src/clone/skills/c/tests/unit/test-in-clone.sh
    harness tmp/copy/skills/c/tests/unit/test-in-tmp.sh
    harness skills/k/tests/test-not-unit.sh
}

runner() { "$INST/skills/exobrain-tests/unit/run.sh" "$@"; }
names()  { runner --list | sed 's/\x1b\[[0-9;]*m//g' | awk '/^  [a-z]/ { print $1 }' | sort | tr '\n' ' '; }

# ---------------------------------------------------------------------------

test_discovers_harnesses_where_they_live() {
    make_instance
    assert_eq "root scope scope-skill skill suite " "$(names)"
}

test_list_prints_the_covers_line_and_path() {
    make_instance
    local out; out="$(runner --list)" || return 1
    assert_contains "$out" "what scope-skill tests" || return 1
    assert_contains "$out" "people/p/skills/s/tests/unit/test-scope-skill.sh"
}

test_a_harness_without_covers_lists_its_path() {
    make_instance
    printf '#!/usr/bin/env bash\nexit 0\n' > "$INST/tests/unit/test-root.sh"
    assert_contains "$(runner --list)" "tests/unit/test-root.sh"
}

test_runs_every_harness_and_passes() {
    make_instance
    local out; out="$(runner 2>&1)"; local rc=$?
    assert_eq 0 "$rc" "exit code" || { echo "$out"; return 1; }
    local n; for n in suite skill root scope scope-skill; do
        assert_contains "$out" "ran $n filter=" || return 1
    done
    assert_contains "$out" "All 5 harnesses passed"
}

# What the caller set for its own land must not reach the harnesses that test a land.
test_a_callers_land_settings_reach_no_harness() {
    make_instance
    printf '#!/usr/bin/env bash\n# covers: x\necho "mark=${EXOBRAIN_LAND_DETACHED:-none} skip=${EXOBRAIN_SKIP_AUTHORING_REVIEW:-none}"\n' \
        > "$INST/skills/exobrain-tests/unit/test-suite.sh"
    local out; out="$(EXOBRAIN_LAND_DETACHED=1 EXOBRAIN_SKIP_AUTHORING_REVIEW=1 runner --harnesses suite 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "mark=none skip=none"
}

test_a_failing_harness_fails_the_run() {
    make_instance
    harness skills/k/tests/unit/test-skill.sh 1
    local out; out="$(runner 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "1/5 harnesses failed"
}

# Two harnesses that each wait for the other's mark pass only when they run together, and
# their output still comes whole and in discovery order. One at a time, the first fails.
meeting_harness() {   # <path> <own name> <other's name>
    printf '#!/usr/bin/env bash\n# covers: %s\necho "%s begins"; touch "%s"\nfor _ in $(seq 50); do [[ -e "%s" ]] && { echo "%s ends"; exit 0; }; sleep 0.1; done\nexit 1\n' \
        "$2" "$2" "$TEST_DIR/met-$2" "$TEST_DIR/met-$3" "$2" > "$INST/$1"
}
test_jobs_run_side_by_side_and_print_in_order() {
    make_instance
    meeting_harness tests/unit/test-root.sh root skill
    meeting_harness skills/k/tests/unit/test-skill.sh skill root
    local out rc=0 want
    want="$(runner --list --harnesses root,skill | sed $'s/\x1b\\[[0-9;]*m//g' | awk '/^  [a-z]/ { print $1 " begins"; print $1 " ends" }')"
    out="$(runner --harnesses root,skill --jobs 2 2>&1)" || rc=$?
    assert_eq 0 "$rc" "two at once: $out" || return 1
    assert_eq "$want" "$(grep -E '(begins|ends)$' <<< "$out")" "whole, in discovery order" || return 1
    rm -f "$TEST_DIR"/met-*; rc=0
    out="$(runner --harnesses root,skill --jobs 1 2>&1)" || rc=$?
    assert_eq 1 "$rc" "one at a time, the first waits in vain" || return 1
    runner --jobs 0 >/dev/null 2>&1; assert_eq 2 "$?" "--jobs 0 is a usage error"
}

# A harness that splits itself: its parts together run each test once, count as one
# harness, and one failing part fails it. A part number from an outer run is not inherited.
test_shards_run_every_test_once() {
    make_instance
    printf '#!/usr/bin/env bash\n# covers: split\n# shards: 3\nn=0; for t in a b c d e f g; do n=$((n+1)); [[ -z "${UNIT_SHARD:-}" ]] || (( (n - 1) %% ${UNIT_SHARD#*/} == ${UNIT_SHARD%%/*} - 1 )) || continue; echo "test $t"; [[ "$t" != "${1:-}" ]] || exit 1; done\n' \
        > "$INST/tests/unit/test-root.sh"
    local out rc=0; out="$(UNIT_SHARD=2/3 runner --harnesses root 2>&1)" || rc=$?
    assert_eq 0 "$rc" "$out" || return 1
    assert_eq "a b c d e f g" "$(sed -n 's/^test //p' <<< "$out" | sort | tr '\n' ' ' | sed 's/ $//')" "each test once" || return 1
    assert_contains "$out" "All 1 harness passed" || return 1
    rc=0; out="$(runner --harnesses root --filter e 2>&1)" || rc=$?
    assert_eq 1 "$rc" "one part fails" || return 1
    assert_contains "$out" "1/1 harness failed"
}

test_a_harness_that_never_reports_is_a_failure() {
    make_instance
    # It kills the shell that would record its exit code.
    printf '#!/usr/bin/env bash\n# covers: root\necho "before the end"\nkill -9 $PPID\n' > "$INST/tests/unit/test-root.sh"
    local out rc=0; out="$(runner --harnesses root 2>&1)" || rc=$?
    assert_eq 1 "$rc" "exit code: $out" || return 1
    assert_contains "$out" "ended without an exit code" || return 1
    assert_contains "$out" "1/1 harness failed" || return 1
    assert_contains "$out" "before the end" "what it did print is shown"
}

test_a_git_wrapper_that_reads_home_still_works_in_a_harness() {
    make_instance
    # A `git` first on PATH that finds the real binary under $HOME, as a wrapper may.
    local home="$TEST_DIR/home" wrap="$TEST_DIR/wrap"
    mkdir -p "$home/.gitwrap" "$wrap"
    command -v git > "$home/.gitwrap/real"
    printf '#!/usr/bin/env bash\nreal="$(cat "$HOME/.gitwrap/real" 2>/dev/null)" || exit 97\nexec "$real" "$@"\n' > "$wrap/git"
    chmod +x "$wrap/git"
    # A harness that points HOME at a temp dir, as the real ones do, then calls git.
    printf '#!/usr/bin/env bash\n# covers: git under a temp HOME\nHOME="$(mktemp -d)" git --version >/dev/null || { echo "git failed under a temp HOME"; exit 1; }\necho "ran git"\n' \
        > "$INST/tests/unit/test-git.sh"
    local out rc=0
    out="$(HOME="$home" PATH="$wrap:$PATH" bash "$INST/skills/exobrain-tests/unit/run.sh" --harnesses git 2>&1)" || rc=$?
    assert_eq 0 "$rc" "exit code: $out" || return 1
    assert_contains "$out" "All 1 harness passed"
}

test_selection_and_filter() {
    make_instance
    local out; out="$(runner --harnesses scope-skill,root --filter abc 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "ran scope-skill filter=abc" || return 1
    assert_contains "$out" "ran root filter=abc" || return 1
    assert_not_contains "$out" "ran suite" || return 1
    assert_not_contains "$out" "ran scope filter" "a name inside a selected name is not selected"
}

test_an_unknown_selection_is_a_harness_error() {
    make_instance
    runner --harnesses no-such >/dev/null 2>&1; local rc=$?
    assert_eq 2 "$rc" "exit code"
}

# ---------------------------------------------------------------------------
# --affected — a fake instance on trunk: scripts a.sh and b.sh, a Python module
# util.py, a shared helper, and harnesses naming each. Selection is read through
# --list, so no harness runs.

git_q() { git -C "$INST" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false "$@"; }
commit() { git_q add -A && git_q commit -qm "$1"; }
aff_harness() { mkdir -p "$(dirname "$INST/$1")"; { printf '#!/usr/bin/env bash\n# covers: %s\n' "${1##*/}"; cat; printf 'exit 0\n'; } > "$INST/$1"; }

make_affected() {
    INST="$TEST_DIR/inst"
    mkdir -p "$INST/skills/exobrain-tests/unit" "$INST/scripts" "$INST/tests/unit"
    cp "$SCRIPT_DIR/run.sh" "$INST/skills/exobrain-tests/unit/run.sh"
    cp "$SCRIPT_DIR/../../../scripts/changed-paths.sh" "$INST/scripts/"
    printf '# Exobrain\n' > "$INST/AGENTS.md"
    printf 'echo a\n' > "$INST/scripts/a.sh"
    printf 'echo b\n' > "$INST/scripts/b.sh"
    printf 'X = 1\n' > "$INST/scripts/util.py"
    printf 'helper() { :; }\n' > "$INST/tests/unit/helpers.sh"
    aff_harness tests/unit/test-a.sh <<< ': bash "$REPO/scripts/a.sh"'
    aff_harness tests/unit/test-b.sh <<< ': cp "$REPO/scripts/b.sh" "$fixture/"'
    aff_harness tests/unit/test-util.sh <<< "python3 -c 'from util import X'"
    aff_harness tests/unit/test-mentions.sh <<< ': the util module is tested elsewhere'
    git -C "$INST" init -q -b trunk . && commit base && git -C "$INST" checkout -q -b work
}

selected() {
    (cd "$INST" && skills/exobrain-tests/unit/run.sh --list --affected trunk 2>&1) \
        | sed 's/\x1b\[[0-9;]*m//g' | awk '/^  [a-z]/ { print $1 }' | sort | tr '\n' ' ' | sed 's/ $//'
}
aff_header() { (cd "$INST" && skills/exobrain-tests/unit/run.sh --list --affected trunk 2>&1) | sed 's/\x1b\[[0-9;]*m//g' | head -1; }

test_affected_a_named_script_selects_its_harness() {
    make_affected || return 1
    printf 'echo a2\n' > "$INST/scripts/a.sh"; commit "Change a"
    assert_eq "a" "$(selected)" || return 1
    assert_contains "$(aff_header)" "1 of 4 harnesses"
}

test_affected_uncommitted_change_counts() {
    make_affected || return 1
    printf 'echo b2\n' > "$INST/scripts/b.sh"
    assert_eq "b" "$(selected)"
}

test_affected_an_edited_harness_selects_itself() {
    make_affected || return 1
    printf '# more\n' >> "$INST/tests/unit/test-mentions.sh"; commit "Change a harness"
    assert_eq "mentions" "$(selected)"
}

test_affected_a_module_selects_its_importer_not_a_mention() {
    make_affected || return 1
    printf 'X = 2\n' > "$INST/scripts/util.py"; commit "Change util"
    assert_eq "util" "$(selected)" "test-mentions only says the word"
}

test_affected_markdown_only_runs_all() {
    make_affected || return 1
    printf 'more\n' >> "$INST/AGENTS.md"; mkdir -p "$INST/workspaces/w"; printf 'echo\n' > "$INST/workspaces/w/q.sh"; commit "Docs"
    assert_eq "a b mentions util" "$(selected)" || return 1
    assert_contains "$(aff_header)" "all 4 harnesses (no changed path but Markdown or a workspace)"
}

test_affected_runner_change_runs_all() {
    make_affected || return 1
    printf 'echo a2\n' > "$INST/scripts/a.sh"
    printf '# note\n' >> "$INST/skills/exobrain-tests/unit/run.sh"; commit "Change the runner"
    assert_eq "a b mentions util" "$(selected)" || return 1
    assert_contains "$(aff_header)" "skills/exobrain-tests/unit/run.sh is shared by the harnesses"
}

test_affected_shared_helper_change_runs_all() {
    make_affected || return 1
    printf '# note\n' >> "$INST/tests/unit/helpers.sh"; commit "Change a helper"
    assert_eq "a b mentions util" "$(selected)" || return 1
    assert_contains "$(aff_header)" "tests/unit/helpers.sh is shared by the harnesses"
}

test_affected_unreached_change_runs_all() {
    make_affected || return 1
    printf 'echo c\n' > "$INST/scripts/c.sh"; commit "Add c"
    assert_eq "a b mentions util" "$(selected)" || return 1
    assert_contains "$(aff_header)" "no harness names a changed file"
}

test_affected_runs_only_the_selection() {
    make_affected || return 1
    printf 'echo a2\n' > "$INST/scripts/a.sh"; commit "Change a"
    local out; out="$(cd "$INST" && skills/exobrain-tests/unit/run.sh --affected trunk 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "All 1 harness passed" || return 1
    (cd "$INST" && skills/exobrain-tests/unit/run.sh --affected >/dev/null 2>&1); assert_eq 2 "$?" "--affected needs a base"
}

# ---------------------------------------------------------------------------

echo
printf "${BOLD}unit runner${RESET}\n"
run_test "discovers harnesses where they live"           test_discovers_harnesses_where_they_live
run_test "--list prints the covers line and path"        test_list_prints_the_covers_line_and_path
run_test "no covers line lists the path"                 test_a_harness_without_covers_lists_its_path
run_test "runs every harness"                            test_runs_every_harness_and_passes
run_test "a caller's land settings reach no harness"      test_a_callers_land_settings_reach_no_harness
run_test "a failing harness fails the run"               test_a_failing_harness_fails_the_run
run_test "--jobs: side by side, printed in order"        test_jobs_run_side_by_side_and_print_in_order
run_test "shards: each test once, one harness"           test_shards_run_every_test_once
run_test "a harness that never reports is a failure"     test_a_harness_that_never_reports_is_a_failure
run_test "a git wrapper reading HOME works in a harness"  test_a_git_wrapper_that_reads_home_still_works_in_a_harness
run_test "--harnesses and --filter"                      test_selection_and_filter
run_test "an unknown selection is a harness error"       test_an_unknown_selection_is_a_harness_error
run_test "--affected: a named script selects its harness"   test_affected_a_named_script_selects_its_harness
run_test "--affected: an uncommitted change counts"         test_affected_uncommitted_change_counts
run_test "--affected: an edited harness selects itself"     test_affected_an_edited_harness_selects_itself
run_test "--affected: an importer, not a mention"           test_affected_a_module_selects_its_importer_not_a_mention
run_test "--affected: Markdown and workspaces only run all" test_affected_markdown_only_runs_all
run_test "--affected: a runner change runs all"             test_affected_runner_change_runs_all
run_test "--affected: a shared helper change runs all"      test_affected_shared_helper_change_runs_all
run_test "--affected: a change no harness names runs all"   test_affected_unreached_change_runs_all
run_test "--affected runs only the selection"               test_affected_runs_only_the_selection

echo
if [[ $TESTS_FAILED -gt 0 ]]; then
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" ${FAILURES[*]+"${FAILURES[*]}"}
    exit 1
fi
printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
