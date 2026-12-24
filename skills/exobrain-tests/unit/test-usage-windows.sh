#!/usr/bin/env bash
# covers: scripts/usage-windows.claude.sh — one JSON line per usage window with its length, the shared four-minute cache and attempt stamp, a recent answer served when a fetch fails, no login, an expired login and a refusal told apart, the CLI's login read past other logins in the entry, curl reading no ~/.curlrc, and a token that never reaches argv, stdout or the cache
# test-usage-windows.sh — tests for the usage gauge reader with stand-ins for the keychain
# (`security`) and `curl` on PATH and a temp config dir: no network, no credentials.
#
#   skills/exobrain-tests/unit/test-usage-windows.sh            # run all
#   skills/exobrain-tests/unit/test-usage-windows.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
READER="$REPO_DIR/scripts/usage-windows.claude.sh"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-58s${RESET} " "$name"
    TEST_DIR="$(mktemp -d)"
    # errexit holds only outside a condition: the test runs as a plain command, its status read after
    ( set -e; setup; "$@" ) >"$TEST_DIR/.out" 2>&1
    local rc=$?
    if [[ $rc -eq 0 ]]; then
        TESTS_PASSED=$((TESTS_PASSED + 1)); printf "${GREEN}ok${RESET}\n"
    else
        TESTS_FAILED=$((TESTS_FAILED + 1)); FAILURES+=("$name"); printf "${RED}FAILED${RESET}\n"
        sed 's/^/    /' "$TEST_DIR/.out" | tail -25
    fi
    rm -rf "$TEST_DIR"
}

die() { echo "assert: $*"; exit 1; }
eq() { [[ "$1" == "$2" ]] || die "${3:-value}: got '$1', expected '$2'"; }
TOKEN="stand-in-token-4711"   # gitleaks:allow — a stand-in, no credential

setup() {
    mkdir -p "$TEST_DIR/bin" "$TEST_DIR/cfg"
    local later=$(( ($(date +%s) + 3600) * 1000 ))
    echo "{\"claudeAiOauth\": {\"accessToken\": \"$TOKEN\", \"refreshToken\": \"r\", \"expiresAt\": $later}}" >"$TEST_DIR/creds.json"
    cat >"$TEST_DIR/bin/security" <<'EOF'
#!/usr/bin/env bash
[ -s "$FAKE_DIR/creds.json" ] || exit 44
cat "$FAKE_DIR/creds.json"
EOF
    cat >"$TEST_DIR/bin/curl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$FAKE_DIR/curl.argv"
cat >>"$FAKE_DIR/curl.stdin"
[ -n "${FAKE_CURL_FAIL:-}" ] && exit 7
cat "$FAKE_DIR/response.json"
printf '\n%s' "${FAKE_STATUS:-200}"
EOF
    chmod +x "$TEST_DIR/bin/security" "$TEST_DIR/bin/curl"
    cat >"$TEST_DIR/response.json" <<'EOF'
{"limits": [
  {"kind": "session", "percent": 12, "resets_at": "2031-01-01T05:00:00.123+00:00"},
  {"kind": "weekly_all", "percent": 30, "resets_at": 1924992000},
  {"kind": "weekly_scoped", "percent": 4, "resets_at": null, "scope": {"model": {"display_name": "Bigmodel"}}},
  {"kind": "weekly_other", "percent": "n/a"}]}
EOF
    export PATH="$TEST_DIR/bin:$PATH" CLAUDE_CONFIG_DIR="$TEST_DIR/cfg" FAKE_DIR="$TEST_DIR"
}
reader() { bash "$READER"; }
curls() { [[ -f "$TEST_DIR/curl.argv" ]] && wc -l <"$TEST_DIR/curl.argv" | tr -d ' ' || echo 0; }
age() {   # age <seconds> <files...>: set their mtime that far back
    python3 -c "import os,sys,time; t=time.time()-int(sys.argv[1]); [os.utime(f,(t,t)) for f in sys.argv[2:]]" "$@"
}

test_one_line_per_window_with_its_length() {
    reader >"$TEST_DIR/out"
    python3 - "$TEST_DIR/out" <<'EOF'
import json, sys
rows = [json.loads(l) for l in open(sys.argv[1])]
got = [(r["kind"], r["name"], r["percent"], r["resets_at"], r["seconds"], r["age"]) for r in rows]
want = [("session", "session", 12, 1925010000, 18000, 0),
        ("weekly_all", "weekly_all", 30, 1924992000, 604800, 0),
        ("weekly_scoped", "Bigmodel", 4, None, 604800, 0),
        ("weekly_other", "weekly_other", "n/a", None, 604800, 0)]     # kept as reported, for the caller to refuse
assert got == want, got
EOF
}

test_callers_share_one_answer_for_four_minutes() {
    reader >/dev/null; reader >/dev/null
    eq "$(curls)" 1 "fetches"
    age 250 "$TEST_DIR/cfg/usage-windows.jsonl" "$TEST_DIR/cfg/usage-windows.jsonl.stamp"
    reader >/dev/null
    eq "$(curls)" 2 "fetches after four minutes"
}

test_the_token_reaches_only_curls_stdin() {
    reader >"$TEST_DIR/out"
    grep -q "$TOKEN" "$TEST_DIR/curl.stdin" || die "the token was not sent"
    ! grep -q "$TOKEN" "$TEST_DIR/curl.argv" || die "the token was in curl's arguments"
    ! grep -rq "$TOKEN" "$TEST_DIR/cfg" "$TEST_DIR/out" || die "the token was stored or printed"
}

test_a_failed_fetch_serves_a_recent_answer_or_nothing() {
    local rc=0
    FAKE_CURL_FAIL=1 reader >"$TEST_DIR/out" || rc=$?
    eq "$rc" 4 "no answer: exit"
    [[ ! -s "$TEST_DIR/out" ]] || die "printed something with no answer"
    reader >/dev/null || true        # the stamp still holds: no fetch, no answer
    eq "$(curls)" 1 "fetches within four minutes of a failed one"
    age 250 "$TEST_DIR/cfg/usage-windows.jsonl.stamp"
    reader >/dev/null
    age 300 "$TEST_DIR/cfg/usage-windows.jsonl" "$TEST_DIR/cfg/usage-windows.jsonl.stamp"
    FAKE_CURL_FAIL=1 reader >"$TEST_DIR/out"
    python3 -c "import json,sys; r=[json.loads(l) for l in open(sys.argv[1])]; assert len(r) == 4 and all(x['age'] >= 300 for x in r), r" "$TEST_DIR/out"
    age 700 "$TEST_DIR/cfg/usage-windows.jsonl" "$TEST_DIR/cfg/usage-windows.jsonl.stamp"
    rc=0; FAKE_CURL_FAIL=1 reader >"$TEST_DIR/out" 2>"$TEST_DIR/err" || rc=$?
    eq "$rc" 4 "an answer past ten minutes: exit"
    grep -q "usage-windows: endpoint unreachable" "$TEST_DIR/err" || die "no reason given"
}

test_an_answer_with_no_window_is_no_answer() {
    echo '{"limits": []}' >"$TEST_DIR/response.json"
    local rc=0
    reader >"$TEST_DIR/out" || rc=$?
    eq "$rc" 1 "exit"
}

test_no_login_an_expired_login_and_a_refusal_are_told_apart() {
    local rc
    rm "$TEST_DIR/creds.json"
    rc=0; reader >"$TEST_DIR/out" 2>"$TEST_DIR/err" || rc=$?
    eq "$rc" 2 "no login: exit"; grep -q "usage-windows: no login" "$TEST_DIR/err" || die "no login: not said"
    echo "{\"claudeAiOauth\": {\"accessToken\": \"$TOKEN\", \"expiresAt\": $(( ($(date +%s) - 60) * 1000 ))}}" >"$TEST_DIR/creds.json"
    rc=0; reader >"$TEST_DIR/out" 2>"$TEST_DIR/err" || rc=$?
    eq "$rc" 3 "expired token: exit"; grep -q "usage-windows: expired login" "$TEST_DIR/err" || die "expired: not said"
    eq "$(curls)" 0 "fetches with an expired token"
    setup
    rc=0; FAKE_STATUS=401 reader >"$TEST_DIR/out" 2>"$TEST_DIR/err" || rc=$?
    eq "$rc" 3 "HTTP 401: exit"; grep -q "expired login (HTTP 401)" "$TEST_DIR/err" || die "401: not said"
    age 250 "$TEST_DIR/cfg/usage-windows.jsonl.stamp"
    rc=0; FAKE_STATUS=429 reader >"$TEST_DIR/out" 2>"$TEST_DIR/err" || rc=$?
    eq "$rc" 4 "HTTP 429: exit"; grep -q "endpoint refused (HTTP 429)" "$TEST_DIR/err" || die "429: not said"
    [[ ! -s "$TEST_DIR/out" ]] || die "printed something with no answer"
}

test_the_clis_login_is_read_past_other_logins() {
    # The keychain entry also holds connectors' logins, whose tokens may be empty and come first.
    local later=$(( ($(date +%s) + 3600) * 1000 ))
    echo "{\"mcpOAuth\": {\"mail|1\": {\"accessToken\": \"\", \"expiresAt\": 0}}, \"claudeAiOauth\": {\"accessToken\": \"$TOKEN\", \"expiresAt\": $later}}" >"$TEST_DIR/creds.json"
    reader >"$TEST_DIR/out"
    [[ -s "$TEST_DIR/out" ]] || die "no answer"
    grep -q "$TOKEN" "$TEST_DIR/curl.stdin" || die "curl did not get the CLI's token"
}

test_curl_reads_no_curlrc() {
    reader >/dev/null
    eq "$(head -1 "$TEST_DIR/curl.argv" | cut -d' ' -f1)" "-q" "curl's first argument"
}

run_test one_line_per_window_with_its_length        test_one_line_per_window_with_its_length
run_test callers_share_one_answer_for_four_minutes  test_callers_share_one_answer_for_four_minutes
run_test the_token_reaches_only_curls_stdin         test_the_token_reaches_only_curls_stdin
run_test a_failed_fetch_serves_recent_or_nothing    test_a_failed_fetch_serves_a_recent_answer_or_nothing
run_test an_answer_with_no_window_is_no_answer      test_an_answer_with_no_window_is_no_answer
run_test login_states_are_told_apart                test_no_login_an_expired_login_and_a_refusal_are_told_apart
run_test clis_login_read_past_other_logins          test_the_clis_login_is_read_past_other_logins
run_test curl_reads_no_curlrc                        test_curl_reads_no_curlrc

echo
if [[ $TESTS_FAILED -eq 0 ]]; then
    printf "${BOLD}${GREEN}%d passed${RESET}\n" "$TESTS_PASSED"; exit 0
fi
printf "${BOLD}${RED}%d failed${RESET} of %d: %s\n" "$TESTS_FAILED" "$TESTS_RUN" "${FAILURES[*]+"${FAILURES[*]}"}"; exit 1
