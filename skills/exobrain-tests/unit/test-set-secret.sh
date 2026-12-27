#!/usr/bin/env bash
# covers: scripts/set-secret.sh (a value from a file, a terminal or the macOS dialog reaches .env and never the output, through scripts/envfile.py; other lines, a symlinked .env and awkward characters kept; cancelled, empty, multi-line and mistaken values refused)
# test-set-secret.sh — scripts/set-secret.sh against a fake .env. A fake osascript
# stands in for the dialog, so nothing opens on the screen.
#
#   skills/exobrain-tests/unit/test-set-secret.sh            # run all
#   skills/exobrain-tests/unit/test-set-secret.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_FAILED=0
FILTER="${1:-}"
REPO_DIR="$(cd "$(dirname "$0")/../../.." && pwd)"
SET="$REPO_DIR/scripts/set-secret.sh"
RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'
CANARY="sk-CANARY-7f3"

run_test() {
    local name="$1" output; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-52s${RESET} " "$name"
    TEST_DIR="$(mktemp -d)"; E="$TEST_DIR/.env"
    if output=$("$@" 2>&1); then printf "${GREEN}PASS${RESET}\n"
    else TESTS_FAILED=$((TESTS_FAILED + 1)); printf "${RED}FAIL${RESET}\n"; sed 's/^/    /' <<< "$output"; fi
    rm -rf "$TEST_DIR"
}
eq() { [[ "$1" == "$2" ]] || { echo "want: $2"; echo "got:  $1"; return 1; }; }

# from_file <value> — save <value> as TOKEN through --file; the output lands in OUT.
from_file() { printf '%s' "$1" > "$TEST_DIR/v"; OUT="$("$SET" TOKEN --file "$TEST_DIR/v" --env-file "$E" 2>&1)"; }

# fake_dialog <body> — an osascript and a Darwin uname on PATH.
fake_dialog() {
    mkdir -p "$TEST_DIR/bin"
    printf '#!/bin/sh\ncat >/dev/null\n%s\n' "$1" > "$TEST_DIR/bin/osascript"
    printf '#!/bin/sh\necho Darwin\n' > "$TEST_DIR/bin/uname"
    chmod +x "$TEST_DIR/bin/"*
}

test_replaces_in_place() {
    printf '# head\nA=1\nTOKEN=old\nTOKEN_B=2\n' > "$E"
    from_file "$CANARY" || { echo "$OUT"; return 1; }
    eq "$(cat "$E")" "$(printf '# head\nA=1\nTOKEN=%s\nTOKEN_B=2' "$CANARY")" || return 1
    [[ "$OUT" != *"$CANARY"* ]] || { echo "printed the value"; return 1; }
}
test_appends_and_shortens() {
    printf 'A=1\nTOKEN=%s' "$(printf 'x%.0s' $(seq 500))" > "$E"
    from_file new || return 1
    eq "$(cat "$E")" "$(printf 'A=1\nTOKEN=new')" || return 1
    printf 'A=1' > "$E"; from_file new; eq "$(cat "$E")" "$(printf 'A=1\nTOKEN=new')"
}
test_awkward_characters_survive_source() {
    local v="a'b \"c\" \$HOME \`id\` #x; \\n|&"
    from_file "$v" || { echo "$OUT"; return 1; }
    eq "$(bash -c '. "$1"; printf %s "$TOKEN"' _ "$E")" "$v" || return 1
    eq "$(PYTHONPATH="$REPO_DIR/scripts" python3 -c 'import envfile, sys; print(envfile.load(sys.argv[1])["TOKEN"])' "$E")" "$v"
}
test_export_and_duplicate_lines_leave_one() {
    printf 'export TOKEN=old\nA=1\nTOKEN=older\nTOKEN_B=2\n' > "$E"
    from_file new || return 1
    eq "$(cat "$E")" "$(printf 'TOKEN=new\nA=1\nTOKEN_B=2')"
}
test_new_file_is_private() {
    from_file x || return 1
    eq "$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$E")" 0o600
}
test_symlinked_env_kept() {
    printf 'A=1\n' > "$TEST_DIR/main.env"; ln -s "$TEST_DIR/main.env" "$E"
    from_file new || return 1
    [[ -L "$E" ]] || { echo "the symlink was replaced"; return 1; }
    eq "$(tail -1 "$TEST_DIR/main.env")" "TOKEN=new"
}
test_refuses_empty_and_multiline() {
    printf 'TOKEN=old\n' > "$E"
    from_file "" && { echo "took an empty value"; return 1; }
    from_file "$CANARY"$'\n'"two" && { echo "took two lines"; return 1; }
    [[ "$OUT" != *"$CANARY"* ]] || { echo "printed the value"; return 1; }
    eq "$(cat "$E")" "TOKEN=old"
}
test_a_value_given_as_an_argument_is_refused_unprinted() {
    local out; out="$("$SET" "TOKEN=$CANARY" --env-file "$E" 2>&1)" && { echo "accepted"; return 1; }
    [[ "$out" != *"$CANARY"* ]] || { echo "printed the value"; return 1; }
}
test_dialog_value_saved() {
    fake_dialog "echo $CANARY"
    local out; out="$(PATH="$TEST_DIR/bin:$PATH" "$SET" ONE TWO --env-file "$E" 2>&1 </dev/null)" || { echo "$out"; return 1; }
    eq "$(cat "$E")" "$(printf 'ONE=%s\nTWO=%s' "$CANARY" "$CANARY")" || return 1
    [[ "$out" != *"$CANARY"* ]] || { echo "printed the value"; return 1; }
}
test_dialog_cancelled() {
    fake_dialog "exit 1"; printf 'TOKEN=old\n' > "$E"
    PATH="$TEST_DIR/bin:$PATH" "$SET" TOKEN --env-file "$E" </dev/null && { echo "exit 0"; return 1; }
    eq "$(cat "$E")" "TOKEN=old"
}
test_no_prompt_names_the_command() {
    fake_dialog "echo x"; printf '#!/bin/sh\necho Linux\n' > "$TEST_DIR/bin/uname"
    local out rc=0; out="$(PATH="$TEST_DIR/bin:$PATH" "$SET" TOKEN --env-file "$E" 2>&1 </dev/null)" || rc=$?
    eq "$rc" 2 && [[ "$out" == *"scripts/set-secret.sh TOKEN"* ]] || { echo "$out"; return 1; }
}

run_test "replaces the line, keeps the rest"           test_replaces_in_place
run_test "appends; a shorter value leaves no tail"     test_appends_and_shortens
run_test "awkward characters survive source"           test_awkward_characters_survive_source
run_test "export and duplicate lines leave one"        test_export_and_duplicate_lines_leave_one
run_test "a new .env is private"                       test_new_file_is_private
run_test "a symlinked .env stays a symlink"            test_symlinked_env_kept
run_test "empty and multi-line values refused"         test_refuses_empty_and_multiline
run_test "a value as an argument: refused, unprinted"  test_a_value_given_as_an_argument_is_refused_unprinted
run_test "dialog: values saved, not printed"           test_dialog_value_saved
run_test "dialog: cancel writes nothing"               test_dialog_cancelled
run_test "no prompt: names the terminal command"       test_no_prompt_names_the_command

echo
if (( TESTS_FAILED )); then printf "${RED}%d of %d failed${RESET}\n" "$TESTS_FAILED" "$TESTS_RUN"; exit 1; fi
printf "${GREEN}all %d passed${RESET}\n" "$TESTS_RUN"
