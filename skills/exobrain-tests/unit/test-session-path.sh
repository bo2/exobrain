#!/usr/bin/env bash
# covers: scripts/session-path.sh (the checkout's scripts/ directories, the root's first and then scopes deepest first; another checkout's scripts/, relative and missing entries dropped; the login shell's PATH without ~/.zshrc, ahead of a bare PATH; a harness's leading entry kept first; the claude env file; the codex project config; zsh commands that split words and pass unmatched globs, per agent) + scripts/zsh/ (the user's own startup files still read; zsh scripts unchanged)
# test-session-path.sh — scripts/session-path.sh composes a session's PATH from a
# fake checkout under a fake HOME, so neither the real profile nor the real repo
# is read.
#
#   skills/exobrain-tests/unit/test-session-path.sh            # run all
#   skills/exobrain-tests/unit/test-session-path.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-52s${RESET} " "$name"
    TEST_DIR="$(cd "$(mktemp -d)" && pwd -P)"
    trap 'rm -rf "$TEST_DIR"' RETURN
    local output
    if output=$("$@" 2>&1); then
        TESTS_PASSED=$((TESTS_PASSED + 1)); printf "${GREEN}PASS${RESET}\n"
    else
        TESTS_FAILED=$((TESTS_FAILED + 1)); FAILURES+=("$name"); printf "${RED}FAIL${RESET}\n"
        echo "$output" | sed 's/^/    /'
    fi
}

has()     { [[ ":$1:" == *":$2:"* ]] || { echo "missing $2 in $1"; return 1; }; }
has_not() { [[ ":$1:" != *":$2:"* ]] || { echo "unexpected $2 in $1"; return 1; }; }

# The system's bare PATH, plus jq's directory where the system has none: the script
# reads the connected scopes with jq.
BARE=/usr/bin:/bin
PATH="$BARE" command -v jq >/dev/null 2>&1 || BARE="$BARE:$(dirname "$(command -v jq)")"

need_zsh() { [[ -x /bin/zsh ]] || { echo "no /bin/zsh: skipped"; return 1; }; }

# make_checkout <dir> — a fake exobrain checkout connected to groups/acme/people/alex,
# with scripts/ at the root, the group and the person, and none at local/.
make_checkout() {
    local c="$1" s
    mkdir -p "$c/scripts" "$c/groups/acme/scripts" "$c/groups/acme/people/alex/scripts" "$c/local"
    cp "$REPO_DIR/scripts/session-path.sh" "$REPO_DIR/scripts/skills-registry.sh" "$c/scripts/"
    : > "$c/scripts/connect-agent.sh"
    for s in . groups/acme groups/acme/people/alex local; do : > "$c/$s/AGENTS.md"; done
    printf '{"connected_scopes":["groups/acme/people/alex"]}\n' > "$c/.exobrain.json"
    mkdir -p "$TEST_DIR/home"
}

# sp <checkout> <PATH> [args…] — run the script under a fake HOME and zsh login shell.
sp() {
    local c="$1" p="$2"; shift 2
    env -i HOME="$TEST_DIR/home" SHELL=/bin/zsh PATH="$p" ${CLAUDE_ENV_FILE:+CLAUDE_ENV_FILE="$CLAUDE_ENV_FILE"} \
        /bin/bash "$c/scripts/session-path.sh" "$@"
}

# profile_adds <dir> — the fake HOME's login profile puts <dir> on PATH.
profile_adds() { mkdir -p "$1"; printf 'export PATH="%s:$PATH"\n' "$1" > "$TEST_DIR/home/.zprofile"; }

test_own_scripts_root_first_then_deepest_scope() {
    local c="$TEST_DIR/inst"; make_checkout "$c"
    local p; p="$(sp "$c" "$BARE")"
    local want="$c/scripts:$c/groups/acme/people/alex/scripts:$c/groups/acme/scripts:"
    [[ "$p" == "$want"* ]] || { echo "got $p"; return 1; }
    has_not "$p" "$c/local/scripts"
}

# A login shell that is missing or silent leaves the order as it is.
test_no_login_path_keeps_the_scripts_first() {
    local c="$TEST_DIR/inst" p; make_checkout "$c"
    printf '#!/bin/bash\nexit 1\n' > "$TEST_DIR/silent"; chmod +x "$TEST_DIR/silent"
    p="$(env -i HOME="$TEST_DIR/home" SHELL="$TEST_DIR/silent" PATH="$BARE" /bin/bash "$c/scripts/session-path.sh")"
    [[ "$p" == "$c/scripts:"* ]] || { echo "got $p"; return 1; }
}

test_other_checkouts_relative_and_missing_dropped() {
    local c="$TEST_DIR/inst" o="$TEST_DIR/other"; make_checkout "$c"; make_checkout "$o"
    mkdir -p "$o/skills/harness/stubs"
    local p; p="$(sp "$c" "$BARE:$o/scripts:$o/groups/acme/scripts:$o/skills/harness/stubs:relative/bin:/nope/bin:/usr/bin")"
    has_not "$p" "$o/scripts" && has_not "$p" "$o/groups/acme/scripts" && has_not "$p" relative/bin \
        && has_not "$p" /nope/bin && has "$p" /usr/bin || return 1
    has "$p" "$o/skills/harness/stubs" || { echo "a checkout's directory that is no scripts/ was dropped"; return 1; }
    [[ "$(tr ':' '\n' <<<"$p" | grep -cx /usr/bin)" == 1 ]] || { echo "/usr/bin repeated: $p"; return 1; }
}

test_login_shell_path_without_zshrc() {
    need_zsh || return 0
    local c="$TEST_DIR/inst"; make_checkout "$c"
    profile_adds "$TEST_DIR/tools/profile"; mkdir -p "$TEST_DIR/tools/rc"
    printf 'export PATH="%s:$PATH"\n' "$TEST_DIR/tools/rc" > "$TEST_DIR/home/.zshrc"
    local p; p="$(sp "$c" "$BARE")"
    has "$p" "$TEST_DIR/tools/profile" && has_not "$p" "$TEST_DIR/tools/rc"
}

test_profile_entries_ahead_of_a_bare_path() {
    need_zsh || return 0
    local c="$TEST_DIR/inst"; make_checkout "$c"; profile_adds "$TEST_DIR/tools/profile"
    local p; p="$(sp "$c" "$BARE")"
    [[ "$p" == *":$TEST_DIR/tools/profile:"*":/usr/bin:"* ]] || { echo "the profile's entry is not ahead of /usr/bin: $p"; return 1; }
}

test_a_full_path_keeps_its_order() {
    need_zsh || return 0
    local c="$TEST_DIR/inst"; make_checkout "$c"; profile_adds "$TEST_DIR/tools/profile"
    local p; p="$(sp "$c" "/usr/bin:/bin:/usr/sbin:/sbin:$TEST_DIR/tools/profile")"
    [[ "$p" == *":/usr/bin:"*":$TEST_DIR/tools/profile" ]] || { echo "the agent's own order changed: $p"; return 1; }
}

# A harness shadows commands by putting its stubs first on the agent's PATH; the
# profile's entries must not come ahead of them.
test_a_leading_entry_of_the_starter_stays_first() {
    need_zsh || return 0
    local c="$TEST_DIR/inst"; make_checkout "$c"; profile_adds "$TEST_DIR/tools/profile"
    mkdir -p "$c/skills/harness/stubs"
    local p; p="$(sp "$c" "$c/skills/harness/stubs:$BARE")"
    [[ "$p" == "$c/skills/harness/stubs:$c/scripts:"*":$TEST_DIR/tools/profile:"*":/usr/bin:"* ]] \
        || { echo "the leading entry lost its place: $p"; return 1; }
}

test_claude_mode_writes_the_env_file() {
    local c="$TEST_DIR/inst"; make_checkout "$c"
    local f="$TEST_DIR/env"; : > "$f"
    CLAUDE_ENV_FILE="$f" sp "$c" "$BARE" claude >/dev/null
    local got; got="$(env -i /bin/bash -c "source '$f'; printf %s \"\$PATH\"")"
    [[ "$got" == "$c/scripts:"* ]] || { echo "env file sets PATH to $got"; return 1; }
}

test_claude_mode_without_env_file_is_silent() {
    local c="$TEST_DIR/inst"; make_checkout "$c"
    local out; out="$(sp "$c" "$BARE" claude)" || { echo "non-zero exit"; return 1; }
    [[ -z "$out" ]] || { echo "printed: $out"; return 1; }
}

test_codex_mode_freezes_no_session_entries() {
    local c="$TEST_DIR/inst"; make_checkout "$c"; mkdir -p "$TEST_DIR/session-only"
    sp "$c" "$TEST_DIR/session-only:$BARE" codex >/dev/null
    local cfg; cfg="$(cat "$c/.codex/config.toml")"
    [[ "$cfg" == *"[shell_environment_policy]"* ]] || { echo "$cfg"; return 1; }
    [[ "$cfg" == *"PATH = \"$c/scripts:$c/groups/acme/people/alex/scripts:"* ]] || { echo "$cfg"; return 1; }
    [[ "$cfg" != *session-only* ]] || { echo "the session's own PATH was frozen in: $cfg"; return 1; }
    sp "$c" "$BARE" codex >/dev/null
    [[ "$(cat "$c/.codex/config.toml")" == "$cfg" ]] || { echo "a second run changed the file"; return 1; }
}

test_codex_config_not_ours_is_left_alone() {
    local c="$TEST_DIR/inst" out; make_checkout "$c"
    mkdir -p "$c/.codex"; printf 'model = "x"\n' > "$c/.codex/config.toml"
    out="$(sp "$c" "$BARE" codex 2>&1)"
    [[ "$(cat "$c/.codex/config.toml")" == 'model = "x"' ]] || { echo "a hand-written config was overwritten"; return 1; }
    [[ "$out" == *"left alone"* ]] || { echo "the skip is not named: $out"; return 1; }
}

# BASHISMS splits a variable and globs for nothing; AS_BASH is what bash prints.
BASHISMS='v="a b"; for x in $v; do echo "[$x]"; done; echo nope-*.xyz'
AS_BASH=$'[a]\n[b]\nnope-*.xyz'

test_claude_env_file_makes_zsh_read_like_bash() {
    need_zsh || return 0
    local c="$TEST_DIR/inst"; make_checkout "$c"
    local f="$TEST_DIR/env" sh got; : > "$f"
    CLAUDE_ENV_FILE="$f" sp "$c" "$BARE" claude >/dev/null
    for sh in /bin/zsh /bin/bash; do
        got="$(cd "$TEST_DIR" && HOME="$TEST_DIR/home" "$sh" -c "source '$f' && eval '$BASHISMS'" 2>&1)"
        [[ "$got" == "$AS_BASH" ]] || { echo "$sh: $got"; return 1; }
    done
}

# zd <args…> — zsh as Codex starts it, under the fake HOME.
zd() { (cd "$TEST_DIR" && env -i HOME="$TEST_DIR/home" PATH=/usr/bin:/bin ZDOTDIR="$REPO_DIR/scripts/zsh" /bin/zsh "$@" 2>&1); }

test_codex_zdotdir_makes_zsh_read_like_bash() {
    need_zsh || return 0
    local c="$TEST_DIR/inst" got; make_checkout "$c"
    sp "$c" "$BARE" codex >/dev/null
    ! grep -q ZDOTDIR "$c/.codex/config.toml" || { echo "ZDOTDIR names a directory the checkout lacks"; return 1; }
    cp -R "$REPO_DIR/scripts/zsh" "$c/scripts/"; sp "$c" "$BARE" codex >/dev/null
    grep -qF "ZDOTDIR = \"$c/scripts/zsh\"" "$c/.codex/config.toml" || { cat "$c/.codex/config.toml"; return 1; }
    got="$(zd -lc "$BASHISMS")"; [[ "$got" == "$AS_BASH" ]] || { echo "-lc: $got"; return 1; }
    # Codex's snapshot wrapper execs a second zsh -c.
    got="$(zd -lc "exec /bin/zsh -c '$BASHISMS'")"
    [[ "$got" == "$AS_BASH" ]] || { echo "after exec: $got"; return 1; }
}

test_zdotdir_keeps_the_users_own_zsh() {
    need_zsh || return 0
    local h="$TEST_DIR/home" got; mkdir -p "$h/dots"
    printf 'echo env:${ZDOTDIR-unset}\n' > "$h/.zshenv"
    echo 'echo profile' > "$h/.zprofile"; echo 'echo login' > "$h/.zlogin"
    got="$(zd -lc 'echo cmd')"
    [[ "$got" == $'env:unset\nprofile\nlogin\ncmd' ]] || { echo "startup files: $got"; return 1; }
    printf 'export ZDOTDIR="$HOME/dots"\n' > "$h/.zshenv"; echo 'echo dots-profile' > "$h/dots/.zprofile"
    got="$(zd -lc "$BASHISMS")"
    [[ "$got" == "dots-profile"$'\n'"$AS_BASH" ]] || { echo "a ZDOTDIR of the user's own: $got"; return 1; }
    rm "$h/.zshenv"
    printf 'v="a b"; for x in $v; do echo "[$x]"; done; echo "${ZDOTDIR-unset}"\n' > "$TEST_DIR/s.zsh"
    got="$(zd -c '/bin/zsh ./s.zsh')"
    [[ "$got" == $'[a b]\nunset' ]] || { echo "a zsh script changed: $got"; return 1; }
}

echo ""; echo -e "${BOLD}session-path.sh${RESET}"; echo ""
run_test "own scripts: root first, then deepest scope"     test_own_scripts_root_first_then_deepest_scope
run_test "no login PATH: scripts still first"              test_no_login_path_keeps_the_scripts_first
run_test "other checkouts, relative, missing dropped"      test_other_checkouts_relative_and_missing_dropped
run_test "login shell PATH, ~/.zshrc not read"             test_login_shell_path_without_zshrc
run_test "profile entries ahead of a bare PATH"            test_profile_entries_ahead_of_a_bare_path
run_test "a full PATH keeps its order"                     test_a_full_path_keeps_its_order
run_test "a starter's leading entry stays first"           test_a_leading_entry_of_the_starter_stays_first
run_test "claude mode writes the env file"                 test_claude_mode_writes_the_env_file
run_test "claude mode without env file is silent"          test_claude_mode_without_env_file_is_silent
run_test "codex mode freezes no session entries"           test_codex_mode_freezes_no_session_entries
run_test "codex config not ours is left alone"             test_codex_config_not_ours_is_left_alone
run_test "claude env file: zsh reads like bash"            test_claude_env_file_makes_zsh_read_like_bash
run_test "codex ZDOTDIR: zsh reads like bash"              test_codex_zdotdir_makes_zsh_read_like_bash
run_test "ZDOTDIR keeps the user's own zsh"                test_zdotdir_keeps_the_users_own_zsh

echo
if (( TESTS_FAILED > 0 )); then
    echo -e "${RED}${TESTS_FAILED} failed${RESET}, ${TESTS_PASSED} passed of ${TESTS_RUN}"
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  - $f"; done
    exit 1
fi
echo -e "${GREEN}all ${TESTS_PASSED} passed${RESET}"
