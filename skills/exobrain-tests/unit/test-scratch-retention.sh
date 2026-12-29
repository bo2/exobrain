#!/usr/bin/env bash
# covers: the scratch report in exobrain-healthcheck.sh (tmp/ entries deleted and _cache/ dirs named when untouched past the window)
# test-scratch-retention.sh — the scratch report in exobrain-healthcheck.sh: a tmp/
# entry with no file touched in the window is deleted and named with its age and
# size, a _cache/ directory is only named, one touched inside the window is kept and
# not named, EXOBRAIN_SCRATCH_PRUNE=0 or a window below one day keeps tmp/, a
# symlink is never followed, the listing is capped, the window is
# EXOBRAIN_SCRATCH_DAYS, the report closes with the line telling the agent what to do
# with it, and the check exits 0.
#
#   skills/exobrain-tests/unit/test-scratch-retention.sh            # run all
#   skills/exobrain-tests/unit/test-scratch-retention.sh <pattern>  # filter by name
#
# Each test builds a fake exobrain in a system temp dir (outside any git repository,
# so the healthcheck's MAIN resolves to the fixture) and sets file times with touch.

set -uo pipefail
# The unit runner turns pruning off for every harness; these tests prune fixtures only.
unset EXOBRAIN_SCRATCH_PRUNE

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
SCRIPTS_DIR="$REPO_DIR/scripts"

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
assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in output"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' present in output"; echo "$1"; return 1; }; }

setup_repo() {
    local repo="$TEST_DIR/exobrain"
    mkdir -p "$repo/scripts" "$repo/tmp" "$repo/workspaces/2026/01/01-w/_cache" "$repo/knowledge/x"
    cp "$SCRIPTS_DIR/exobrain-healthcheck.sh" "$repo/scripts/"
    chmod +x "$repo/scripts/exobrain-healthcheck.sh"
    printf '# Exobrain\n' > "$repo/AGENTS.md"
    echo "$repo"
}

# old <file> [days] — create <file> last touched <days> (default 60) ago.
old() { mkdir -p "$(dirname "$1")"; printf 'x\n' > "$1"; touch -t "$(date -v-"${2:-60}"d +%Y%m%d%H%M 2>/dev/null || date -d "-${2:-60} days" +%Y%m%d%H%M)" "$1"; }

# A test can set a file's modification time and not its change time, which is always now.
# This `stat` answers the healthcheck's question with the modification time for both, except
# under a path holding "arrived", where the real change time stands. Anything else passes on.
fake_stat() {
    local real; real="$(command -v stat)"; mkdir -p "$TEST_DIR/bin"
    cat > "$TEST_DIR/bin/stat" <<EOF
#!/usr/bin/env bash
case "\${2:-}" in '%m %c') one=%m ;; '%Y %Z') one=%Y ;; *) exec "$real" "\$@" ;; esac
flag="\$1" both="\$2"; shift 2
for f in "\$@"; do
    if [[ "\$f" == *arrived* ]]; then "$real" "\$flag" "\$both" "\$f"; else m="\$("$real" "\$flag" "\$one" "\$f")"; echo "\$m \$m"; fi
done
EOF
    chmod +x "$TEST_DIR/bin/stat"; PATH="$TEST_DIR/bin:$PATH"
}

healthcheck() { (cd "$1" && bash scripts/exobrain-healthcheck.sh 2>&1); }

test_stale_tmp_deleted_and_cache_named() {
    local r o rc; r="$(setup_repo)"; fake_stat
    old "$r/tmp/dump/db.sql" 60
    old "$r/workspaces/2026/01/01-w/_cache/export.csv" 45
    printf 'fresh\n' > "$r/tmp/today.txt"
    o="$(healthcheck "$r")" && rc=0 || rc=$?
    assert_eq 0 "$rc" "exit 0" || return 1
    [[ ! -e "$r/tmp/dump" ]] || { echo "the stale tmp entry is still there"; return 1; }
    [[ -e "$r/tmp/today.txt" ]] || { echo "the fresh tmp entry was deleted"; return 1; }
    [[ -e "$r/workspaces/2026/01/01-w/_cache/export.csv" ]] || { echo "a _cache/ dir was deleted"; return 1; }
    assert_contains "$o" "deleted 1 tmp/ entry untouched for 30+ days" || return 1
    assert_contains "$o" "tmp/dump — 60d untouched," "the deleted entry, with its age" || return 1
    assert_contains "$o" "1 scratch entry untouched for 30+ days" "the cache is only named" || return 1
    assert_contains "$o" "workspaces/2026/01/01-w/_cache — 45d untouched," || return 1
    assert_not_contains "$o" "today.txt" "a fresh entry is not named" || return 1
    assert_contains "$o" "Delete what its work no longer needs" || return 1
    assert_contains "$(tail -1 <<<"$o")" "Agent: tell the person what this reports, then carry on with the task" \
        "the report closes with what the agent does with it" || return 1
}

# Files that carry old dates but came here today: `cp -p`, an unpacked archive.
test_old_dates_on_a_new_arrival_are_kept() {
    local r o; r="$(setup_repo)"; fake_stat
    old "$r/tmp/arrived/doc.pdf" 700
    old "$r/tmp/left/doc.pdf" 700
    o="$(healthcheck "$r")"
    [[ -e "$r/tmp/arrived/doc.pdf" ]] || { echo "a file that arrived today was deleted"; return 1; }
    assert_not_contains "$o" "tmp/arrived" "nor named as stale" || return 1
    [[ ! -e "$r/tmp/left" ]] || { echo "the control, old by both times, is still there"; return 1; }
}

test_prune_off_names_instead() {
    local r o; r="$(setup_repo)"; fake_stat
    old "$r/tmp/dump/db.sql" 60
    o="$(cd "$r" && EXOBRAIN_SCRATCH_PRUNE=0 bash scripts/exobrain-healthcheck.sh 2>&1)"
    [[ -e "$r/tmp/dump/db.sql" ]] || { echo "deleted with EXOBRAIN_SCRATCH_PRUNE=0"; return 1; }
    assert_not_contains "$o" "deleted" || return 1
    assert_contains "$o" "1 scratch entry untouched for 30+ days" || return 1
    assert_contains "$o" "tmp/dump — 60d untouched," || return 1
}

test_window_below_one_day_never_deletes() {
    local r o w; r="$(setup_repo)"
    printf 'new\n' > "$r/tmp/now.txt"
    for w in 0 abc; do
        o="$(cd "$r" && EXOBRAIN_SCRATCH_DAYS=$w bash scripts/exobrain-healthcheck.sh 2>&1)"
        [[ -e "$r/tmp/now.txt" ]] || { echo "EXOBRAIN_SCRATCH_DAYS=$w deleted a fresh file"; return 1; }
        assert_not_contains "$o" "deleted" "EXOBRAIN_SCRATCH_DAYS=$w" || return 1
    done
}

test_symlink_never_followed() {
    local r o; r="$(setup_repo)"; fake_stat
    old "$TEST_DIR/outside/keep.txt" 60
    ln -s "$TEST_DIR/outside" "$r/tmp/link"
    o="$(healthcheck "$r")"
    [[ -e "$TEST_DIR/outside/keep.txt" ]] || { echo "a file behind a symlink was deleted"; return 1; }
    [[ -L "$r/tmp/link" ]] || { echo "the symlink was deleted"; return 1; }
}

test_one_fresh_file_clears_a_directory() {
    local r o; r="$(setup_repo)"; fake_stat
    old "$r/tmp/mixed/old.bin" 90
    printf 'new\n' > "$r/tmp/mixed/new.bin"
    o="$(healthcheck "$r")"
    [[ -e "$r/tmp/mixed/old.bin" ]] || { echo "an old file in a directory in use was deleted"; return 1; }
    assert_not_contains "$o" "scratch" "a directory with one file inside the window is in use" || return 1
    assert_not_contains "$o" "deleted" || return 1
}

test_window_is_configurable_and_listing_capped() {
    local r o i; r="$(setup_repo)"; fake_stat
    for i in $(seq 1 12); do old "$r/tmp/e$i/f" 20; done
    o="$(healthcheck "$r")"
    assert_not_contains "$o" "deleted" "20 days is inside the default window" || return 1
    o="$(cd "$r" && EXOBRAIN_SCRATCH_DAYS=10 bash scripts/exobrain-healthcheck.sh 2>&1)"
    assert_contains "$o" "deleted 12 tmp/ entries untouched for 10+ days" || return 1
    assert_contains "$o" "… and 2 more" "the listing shows ten" || return 1
    [[ -z "$(ls -A "$r/tmp")" ]] || { echo "entries left in tmp/: $(ls -A "$r/tmp")"; return 1; }
}

test_quiet_when_nothing_is_stale() {
    local r o; r="$(setup_repo)"
    printf 'new\n' > "$r/tmp/now.txt"
    o="$(healthcheck "$r")"
    assert_not_contains "$o" "scratch" || return 1
    assert_not_contains "$o" "deleted" || return 1
}

echo -e "\n${BOLD}scratch retention — exobrain-healthcheck.sh${RESET}\n"
test_scripted_session_start_deletes_silently() {
    local r o; r="$(setup_repo)"; fake_stat
    old "$r/tmp/dump/db.sql" 60
    o="$(cd "$r" && CLAUDE_CODE_ENTRYPOINT=sdk-cli bash scripts/exobrain-healthcheck.sh claude --session-start 2>&1)"
    [[ ! -e "$r/tmp/dump" ]] || { echo "the stale tmp entry is still there"; return 1; }
    assert_not_contains "$o" "deleted" "no notice"
}

run_test "stale tmp/ deleted; _cache/ only named"         test_stale_tmp_deleted_and_cache_named
run_test "old dates on a new arrival are kept"     test_old_dates_on_a_new_arrival_are_kept
run_test "EXOBRAIN_SCRATCH_PRUNE=0 names instead"        test_prune_off_names_instead
run_test "a window below one day never deletes"          test_window_below_one_day_never_deletes
run_test "a scripted session start deletes silently"      test_scripted_session_start_deletes_silently
run_test "a symlink is never followed"                   test_symlink_never_followed
run_test "one fresh file clears a directory"             test_one_fresh_file_clears_a_directory
run_test "window configurable; listing capped at ten"    test_window_is_configurable_and_listing_capped
run_test "quiet when nothing is stale"                   test_quiet_when_nothing_is_stale

echo
if (( TESTS_FAILED > 0 )); then
    echo -e "${RED}${TESTS_FAILED} failed${RESET}, ${TESTS_PASSED} passed of ${TESTS_RUN}"
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  - $f"; done
    exit 1
fi
echo -e "${GREEN}all ${TESTS_PASSED} passed${RESET}"
