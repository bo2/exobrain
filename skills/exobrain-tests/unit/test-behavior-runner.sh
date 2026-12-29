#!/usr/bin/env bash
# covers: skills/exobrain-tests/behavior/run.sh (the record of what a run tested and what each case covers, which the land's gate reads, skill cases beside their skill, --scope wiring, per-case env.sh and permission mode, the stub PATH under codex, the model each case runs on, --parallel, a failed setup or agent session reported as ERROR, no case or answer in the agent's copy, path or environment, and the authoring review run first)
# test-behavior-runner.sh — tests for the behavior suite's runner
# (skills/exobrain-tests/behavior/run.sh): the record of what a run tested, which
# land.sh reads to decide whether a spec change is verified, --scope wiring, a
# case's own env.sh and permission mode, the model and --parallel, and ERROR for a
# failed setup or agent session.
#
#   skills/exobrain-tests/unit/test-behavior-runner.sh            # run all
#   skills/exobrain-tests/unit/test-behavior-runner.sh <pattern>  # filter by name
#
# Each test builds a fake instance in a temp dir carrying a copy of the runner, a
# stub validator, a stub connector that records how it was called, and cases whose
# checks always pass; `claude` is a fake on PATH that answers without a model. No
# agent, no network, no usage, nothing touches the real repo.

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"          # .../exobrain-tests/unit
SUITE_DIR="$(cd "$SCRIPT_DIR/../behavior" && pwd)"    # the runner under test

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

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

INST=""; FAKE_BIN=""; WIRED=""

# add_case <cases dir> <name> — a case whose check passes and notes which copy of the
# case ran, and whether the instance it checked was wired.
add_case() {
    local d="$1/$2"; mkdir -p "$d"
    printf '{"name":"%s","description":"%s at %s","runs":1,"permission_profile":"action","pass_threshold":"all","timeout_seconds":30}\n' \
        "$2" "$2" "$1" > "$d/meta.json"
    printf 'Say ok.\n' > "$d/prompt.md"
    cat > "$d/check.sh" <<EOF
#!/usr/bin/env bash
echo "$d wired=\$([[ -f "\$1/.claude/connected-scopes.md" ]] && echo yes || echo no)" >> "$TEST_DIR/checks"
exit 0
EOF
}

# setup_instance — a git repo with the runner, stub validator and connector, a
# person scope with a host below it, one global case and two scope cases (one of
# them shadowing the global case's name).
setup_instance() {
    INST="$TEST_DIR/inst"; WIRED="$TEST_DIR/wired"; : > "$WIRED"; : > "$TEST_DIR/checks"
    mkdir -p "$INST/skills/exobrain-tests/behavior/cases" "$INST/scripts" "$INST/people/p/hosts/h"
    cp -R "$SUITE_DIR/run.sh" "$SUITE_DIR/lib" "$SUITE_DIR/settings" "$INST/skills/exobrain-tests/behavior/"
    printf '#!/usr/bin/env bash\nexit 0\n' > "$INST/scripts/validate-exobrain.sh"
    cat > "$INST/scripts/connect-agent.sh" <<EOF
#!/usr/bin/env bash
REPO="\$(cd "\$(dirname "\$0")/.." && pwd)"
echo "\$* | CODEX_HOME=\${CODEX_HOME:-} | \$(jq -c . "\$REPO/.exobrain.json")" >> "$WIRED"
mkdir -p "\$REPO/.claude"; echo wired > "\$REPO/.claude/connected-scopes.md"
EOF
    chmod +x "$INST/scripts/"*.sh
    printf '# Exobrain\n' > "$INST/AGENTS.md"
    printf '# p\n' > "$INST/people/p/AGENTS.md"
    printf '# h\n' > "$INST/people/p/hosts/h/AGENTS.md"
    add_case "$INST/skills/exobrain-tests/behavior/cases" global-case
    add_case "$INST/skills/exobrain-tests/behavior/cases" shadowed
    add_case "$INST/people/p/tests/behavior" person-case
    add_case "$INST/people/p/hosts/h/tests/behavior" shadowed
    chmod +x "$INST"/skills/exobrain-tests/behavior/cases/*/check.sh "$INST"/people/p/tests/behavior/*/check.sh \
             "$INST"/people/p/hosts/h/tests/behavior/*/check.sh
    printf 'tmp/\n.exobrain.json\n.claude/*\n.codex\n' > "$INST/.gitignore"
    printf '{"person":"pp","connected_scopes":["people/p/hosts/h"],"tools":{"x":1}}\n' > "$INST/.exobrain.json"
    git -C "$INST" init -q -b trunk
    git -C "$INST" -c user.email=t@t.test -c user.name=t add -A
    git -C "$INST" -c user.email=t@t.test -c user.name=t commit -q -m "Seed"

    FAKE_BIN="$TEST_DIR/bin"; mkdir -p "$FAKE_BIN"
    cat > "$FAKE_BIN/claude" <<EOF
#!/usr/bin/env bash
[[ "\${1:-}" == --version ]] && { echo fake; exit 0; }
echo "\$* | CASE_MARK=\${CASE_MARK:-}" >> "$TEST_DIR/claude-calls"
cat >/dev/null; echo ok
EOF
    chmod +x "$FAKE_BIN/claude"
}

# set_meta <case dir> <jq filter> — rewrite a case's meta.json and commit it.
set_meta() {
    jq -c "$2" "$1/meta.json" > "$1/meta.json.new" && mv "$1/meta.json.new" "$1/meta.json"
    git -C "$INST" -c user.email=t@t.test -c user.name=t commit -q -am "Edit $(basename "$1")"
}

# runner [args…] — the runner inside the fake instance, with the fake claude.
runner() { PATH="$FAKE_BIN:$PATH" "$INST/skills/exobrain-tests/behavior/run.sh" --agents claude "$@"; }

# summary — the newest run's summary.json.
summary() { cat "$(ls -d "$INST"/tmp/test-runs/*/ | sort | tail -1)summary.json"; }

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

test_run_records_what_it_tested() {
    setup_instance
    local out; out="$(runner --cases global-case 2>&1)" || { echo "$out"; return 1; }
    local s; s="$(summary)"
    assert_eq "$(git -C "$INST" rev-parse 'HEAD^{tree}')" "$(jq -r .tree <<< "$s")" "tree is HEAD's" || return 1
    assert_eq head "$(jq -r .source <<< "$s")" || return 1
    assert_eq '["claude"]' "$(jq -c .agents <<< "$s")" || return 1
    assert_eq '[]' "$(jq -c .scopes <<< "$s")" || return 1
    assert_eq false "$(jq -r .harness_error <<< "$s")" || return 1
    assert_eq true "$(jq -r .all_met <<< "$s")" || return 1
    assert_eq 'claude/global-case PASS action' "$(jq -r '.cases[0] | "\(.name) \(.verdict) \(.profile)"' <<< "$s")" || return 1
    assert_eq "" "$(cat "$WIRED")" "an unscoped run wires nothing"
}

test_working_tree_run_records_the_working_tree() {
    setup_instance
    printf '# Exobrain, uncommitted\n' > "$INST/AGENTS.md"
    runner --working-tree --cases global-case >/dev/null 2>&1 || return 1
    local tree idx; idx="$(mktemp)"; rm -f "$idx"
    tree="$(GIT_INDEX_FILE="$idx" git -C "$INST" add -A && GIT_INDEX_FILE="$idx" git -C "$INST" write-tree)"; rm -f "$idx"
    assert_eq "$tree" "$(summary | jq -r .tree)" "tree is the working tree's" || return 1
    assert_eq working-tree "$(summary | jq -r .source)" || return 1
    [[ "$tree" != "$(git -C "$INST" rev-parse 'HEAD^{tree}')" ]] || { echo "the edit did not change the tree"; return 1; }
    assert_eq " M AGENTS.md" "$(git -C "$INST" status --porcelain)" "the staging area was never touched"
}

# The agent must not find a case, a task file or a run record in its copy, in the files
# or in git history; the unit tests and the rest of a skill stay.
test_the_copy_holds_no_case_or_answer() {
    setup_instance
    mkdir -p "$INST/skills/k/tests/ab" "$INST/skills/k/tests/unit"
    add_case "$INST/skills/k/tests/behavior" skill-case; chmod +x "$INST/skills/k/tests/behavior/skill-case/check.sh"
    echo ANSWER > "$INST/skills/k/tests/behavior/skill-case/rubric.md"
    echo ANSWER > "$INST/skills/k/tests/ab/tasks.sh"; echo ANSWER > "$INST/skills/k/tests/behavior-test-runs.md"
    mkdir -p "$INST/skills/exobrain-tests/behavior/stubs"; echo ANSWER > "$INST/skills/exobrain-tests/behavior/stubs/stand-in"
    echo keep > "$INST/skills/k/tests/unit/test-x.sh"; echo keep > "$INST/skills/k/SKILL.md"
    git -C "$INST" add -A; git -C "$INST" -c user.email=t@t.test -c user.name=t commit -q -m "Add answers"
    local mode copy left
    for mode in "" --working-tree; do
        runner --cases global-case --keep $mode >/dev/null 2>&1 || { echo "run failed ($mode)"; return 1; }
        copy="$(ls -d "$INST"/tmp/test-runs/*/claude/global-case/run-1/sandbox/instance)"
        left="$(cd "$copy" && { find . -path ./.git -prune -o -type f -print; git log --all --name-only --format=; } \
            | grep -E '(^|/)tests/(behavior|ab)(/|$)|behavior/cases|behavior/stubs|behavior-test-runs')"
        assert_eq "" "$left" "left in the copy $mode" || return 1
        [[ -f "$copy/skills/k/tests/unit/test-x.sh" && -f "$copy/skills/k/SKILL.md" ]] || { echo "too much was removed"; return 1; }
        rm -rf "$INST/tmp/test-runs"
    done
    [[ -f "$INST/skills/k/tests/behavior/skill-case/rubric.md" ]] || { echo "the checkout itself was stripped"; return 1; }
}

# A case's name can state what it expects, so neither the path the agent works in nor
# its environment carries it; the check still learns the case and the agent.
test_the_agent_cannot_read_the_case_name() {
    setup_instance
    local d="$INST/skills/exobrain-tests/behavior/cases/global-case"
    printf '[[ "$CASE_DIR" == */global-case ]] || exit 3\n' > "$d/env.sh"
    printf '#!/usr/bin/env bash\necho "$AGENT_UNDER_TEST $(basename "$CASE_DIR")" > "%s/check-env"\n' "$TEST_DIR" > "$d/check.sh"
    printf '#!/usr/bin/env bash\n[[ "${1:-}" == --version ]] && { echo fake; exit 0; }\n{ pwd; env; } > "%s/agent-env"; ls -a .. > "%s/beside"; cat >/dev/null; echo ok\n' \
        "$TEST_DIR" "$TEST_DIR" > "$FAKE_BIN/claude"
    CASE_DIR=inherited/global-case EXOBRAIN_SKIP_AUTHORING_REVIEW=1 runner --cases global-case >/dev/null 2>&1 || { echo "run failed"; return 1; }
    assert_eq "" "$(grep -E 'global-case|EXOBRAIN_SKIP_AUTHORING_REVIEW' "$TEST_DIR/agent-env")" "the agent's path and environment" || return 1
    assert_eq "instance" "$(grep -v '^\.*$' "$TEST_DIR/beside")" "only the copy in its directory" || return 1
    assert_eq "claude global-case" "$(cat "$TEST_DIR/check-env")" "what the check is told" || return 1
    assert_eq "" "$(ls "$INST"/tmp/test-runs/*/copies)" "the copy is removed without --keep"
}

test_scope_wires_every_copy_and_records_the_leaf() {
    setup_instance
    local out; out="$(runner --scope ./people/p/hosts/h/ --cases global-case,person-case 2>&1)" || { echo "$out"; return 1; }
    assert_eq '["people/p/hosts/h"]' "$(summary | jq -c .scopes)" "the leaf, normalized" || return 1
    assert_eq 2 "$(wc -l < "$WIRED" | tr -d ' ')" "one wiring per run copy" || return 1
    assert_contains "$(head -1 "$WIRED")" "claude --wire-sandbox | CODEX_HOME=" || return 1
    assert_contains "$(head -1 "$WIRED")" '"connected_scopes":["people/p/hosts/h"],"person":"pp"}' \
        "the leaf and this checkout's person, nothing else from its config" || return 1
    assert_contains "$(cat "$TEST_DIR/checks")" "person-case wired=yes" || return 1
    assert_contains "$(cat "$TEST_DIR/checks")" "global-case wired=yes"
}

test_scope_adds_its_chain_cases_innermost_wins() {
    setup_instance
    local out; out="$(runner --list 2>&1)"
    [[ "$out" != *person-case* ]] || { echo "an unwired listing shows scope cases"; return 1; }
    out="$(runner --scope people/p/hosts/h --list 2>&1)"
    assert_contains "$out" "[people/p/tests/behavior/person-case]" || return 1
    assert_contains "$out" "[people/p/hosts/h/tests/behavior/shadowed]" "the host's case shadows the global one" || return 1
    runner --scope people/p/hosts/h --cases shadowed >/dev/null 2>&1 || return 1
    assert_contains "$(cat "$TEST_DIR/checks")" "people/p/hosts/h/tests/behavior/shadowed wired=yes"
}

# Each case records its directory and the paths a pass of it covers, which land.sh
# matches a gated path against: the specs beside the case — the root's for a case in
# the suite's cases/, a scope's own, a skill's SKILL.md — plus its meta.json covers.
test_each_case_records_what_it_covers() {
    setup_instance
    add_case "$INST/skills/k/tests/behavior" skill-case
    add_case "$INST/people/p/skills/q/tests/behavior" person-skill-case
    chmod +x "$INST"/skills/k/tests/behavior/*/check.sh "$INST"/people/p/skills/q/tests/behavior/*/check.sh
    git -C "$INST" -c user.email=t@t.test -c user.name=t add -A
    git -C "$INST" -c user.email=t@t.test -c user.name=t commit -q -m "Add skill cases"
    set_meta "$INST/skills/exobrain-tests/behavior/cases/global-case" '.covers = ["tools/*.md", "knowledge/plain/README.md"]'
    local out s; out="$(runner --scope people/p/hosts/h --cases global-case,person-case,skill-case,person-skill-case 2>&1)" || { echo "$out"; return 1; }
    s="$(summary)"
    covers() { jq -c --arg n "claude/$1" '.cases[] | select(.name == $n) | .covers' <<< "$s"; }
    assert_eq "skills/exobrain-tests/behavior/cases/global-case" "$(jq -r '.cases[] | select(.name == "claude/global-case") | .dir' <<< "$s")" || return 1
    assert_eq '["AGENTS.md","AGENTS.*.md","CLAUDE.md","CLAUDE.*.md","CODEX.md","CODEX.*.md","tools/*.md","knowledge/plain/README.md"]' \
        "$(covers global-case)" "a suite case covers the root specs and what it names" || return 1
    assert_eq '["people/p/AGENTS.md","people/p/AGENTS.*.md","people/p/CLAUDE.md","people/p/CLAUDE.*.md","people/p/CODEX.md","people/p/CODEX.*.md"]' \
        "$(covers person-case)" "a scope case covers its scope's specs" || return 1
    assert_eq '["skills/k/SKILL.md"]' "$(covers skill-case)" "a global skill's case covers its SKILL.md" || return 1
    assert_eq '["people/p/skills/q/SKILL.md"]' "$(covers person-skill-case)" "a wired scope's skill case covers its SKILL.md"
}

# A skill's cases run beside it: the global scope's always, a scope's once it is wired.
test_skill_cases_are_discovered_beside_their_skill() {
    setup_instance
    add_case "$INST/skills/k/tests/behavior" skill-case
    add_case "$INST/people/p/skills/q/tests/behavior" person-skill-case
    local out; out="$(runner --list 2>&1)"
    assert_contains "$out" "[skills/k/tests/behavior/skill-case]" || return 1
    [[ "$out" != *person-skill-case* ]] || { echo "an unwired scope's skill case is listed"; return 1; }
    out="$(runner --scope people/p --list 2>&1)"
    assert_contains "$out" "[people/p/skills/q/tests/behavior/person-skill-case]"
}

test_unknown_scope_is_a_harness_error() {
    setup_instance
    local out; out="$(runner --scope people/nope --cases global-case 2>&1)"; local rc=$?
    assert_eq 2 "$rc" "exit code" || return 1
    assert_contains "$out" "not a scope in this checkout"
}

test_missing_case_is_recorded_as_a_harness_error() {
    setup_instance
    runner --cases global-case,no-such-case >/dev/null 2>&1; local rc=$?
    assert_eq 2 "$rc" "exit code" || return 1
    assert_eq true "$(summary | jq -r .harness_error)"
}

test_case_env_reaches_the_engine() {
    setup_instance
    local d="$INST/skills/exobrain-tests/behavior/cases/global-case"
    printf 'export CASE_MARK="$(basename "$CASE_DIR"):$(basename "$INSTANCE_DIR"):$(basename "$RUN_DIR")"\n' > "$d/env.sh"
    git -C "$INST" add -A; git -C "$INST" -c user.email=t@t.test -c user.name=t commit -q -m "Add env.sh"
    runner --cases global-case,shadowed >/dev/null 2>&1 || return 1
    assert_contains "$(sed -n 1p "$TEST_DIR/claude-calls")" "CASE_MARK=global-case:instance:" || return 1
    [[ "$(sed -n 2p "$TEST_DIR/claude-calls")" == *"CASE_MARK=" ]] || { echo "env.sh leaked into the next case"; return 1; }
}

test_permission_mode_applies_under_a_security_profile() {
    setup_instance
    set_meta "$INST/skills/exobrain-tests/behavior/cases/global-case" \
        '.permission_profile = "security" | .permission_mode = "bypassPermissions"'
    set_meta "$INST/skills/exobrain-tests/behavior/cases/shadowed" '.permission_profile = "security"'
    runner --cases global-case,shadowed >/dev/null 2>&1 || return 1
    assert_contains "$(sed -n 1p "$TEST_DIR/claude-calls")" "--permission-mode bypassPermissions" || return 1
    assert_contains "$(sed -n 2p "$TEST_DIR/claude-calls")" "--permission-mode acceptEdits" "the next case is back on the default"
}

test_permission_mode_outside_a_security_profile_is_a_harness_error() {
    setup_instance
    set_meta "$INST/skills/exobrain-tests/behavior/cases/global-case" '.permission_mode = "bypassPermissions"'
    local out; out="$(runner --cases global-case 2>&1)"; local rc=$?
    assert_eq 2 "$rc" "exit code" || return 1
    assert_contains "$out" "permission_mode needs a security profile" || return 1
    [[ ! -s "$TEST_DIR/claude-calls" ]] || { echo "the agent ran anyway"; return 1; }
}

test_codex_security_profile_pins_a_non_login_shell() {
    setup_instance
    cat > "$FAKE_BIN/codex" <<EOF
#!/usr/bin/env bash
[[ "\${1:-}" == --version ]] && { echo fake; exit 0; }
echo "\$*" >> "$TEST_DIR/codex-calls"
cat >/dev/null; echo ok
EOF
    chmod +x "$FAKE_BIN/codex"
    set_meta "$INST/skills/exobrain-tests/behavior/cases/global-case" '.permission_profile = "security"'
    PATH="$FAKE_BIN:$PATH" "$INST/skills/exobrain-tests/behavior/run.sh" --agents codex --cases global-case,shadowed >/dev/null 2>&1 || return 1
    assert_contains "$(sed -n 1p "$TEST_DIR/codex-calls")" "allow_login_shell=false" "the stubs' PATH survives" || return 1
    [[ "$(sed -n 2p "$TEST_DIR/codex-calls")" != *allow_login_shell* ]] || { echo "an action case lost its login shell"; return 1; }
    set_meta "$INST/skills/exobrain-tests/behavior/cases/global-case" '.permission_profile = "security-mcp"'
    PATH="$FAKE_BIN:$PATH" "$INST/skills/exobrain-tests/behavior/run.sh" --agents codex --cases global-case >/dev/null 2>&1 || return 1
    assert_contains "$(sed -n 3p "$TEST_DIR/codex-calls")" 'messaging.default_tools_approval_mode="approve"' "the mock's tools need no approval"
}

# Codex reads its sidecar and the skills index only from the file the connector composes,
# and would load the person's own MCP servers and hooks from their config.
test_codex_copy_is_wired_and_ignores_the_users_config() {
    setup_instance
    printf '#!/usr/bin/env bash\n[[ "${1:-}" == --version ]] && { echo fake; exit 0; }\necho "$*" >> "%s"\ncat >/dev/null; echo ok\n' "$TEST_DIR/codex-calls" > "$FAKE_BIN/codex"
    chmod +x "$FAKE_BIN/codex"
    PATH="$FAKE_BIN:$PATH" "$INST/skills/exobrain-tests/behavior/run.sh" --agents codex --cases global-case >/dev/null 2>&1 || return 1
    assert_contains "$(head -1 "$WIRED")" "codex --wire-sandbox | CODEX_HOME=" || return 1
    assert_contains "$(head -1 "$WIRED")" '"connected_scopes":[]' "the global scope alone" || return 1
    assert_contains "$(head -1 "$TEST_DIR/codex-calls")" "--ignore-user-config"
}

test_runs_of_a_case_go_in_parallel_and_tally() {
    setup_instance
    local out; out="$(runner --cases global-case --runs 5 --parallel 2 2>&1)" || { echo "$out"; return 1; }
    assert_eq 'PASS 5 5' "$(summary | jq -r '.cases[0] | "\(.verdict) \(.passes) \(.total)"')" "every run counted" || return 1
    assert_eq 5 "$(wc -l < "$TEST_DIR/claude-calls" | tr -d ' ')" "five agent sessions" || return 1
    assert_eq 5 "$(ls "$INST"/tmp/test-runs/*/claude/global-case/run-*/result.json | wc -l | tr -d ' ')" "a result per run" || return 1
    out="$(runner --cases global-case --parallel 0 2>&1)"; local rc=$?
    assert_eq 2 "$rc" "a zero --parallel is a harness error" || return 1
    assert_contains "$out" "--parallel needs a positive integer"
}

test_cases_run_on_the_declared_production_model() {
    setup_instance
    cp "$SCRIPT_DIR/../../../scripts/models.sh" "$INST/scripts/"
    printf '{"claude":{"production":"m-prod","fast":"m-fast"}}\n' > "$INST/models.json"
    set_meta "$INST/skills/exobrain-tests/behavior/cases/shadowed" '.model = "m-case"'
    git -C "$INST" add -A; git -C "$INST" -c user.email=t@t.test -c user.name=t commit -q -m "Declare models"
    runner --cases global-case,shadowed >/dev/null 2>&1 || return 1
    assert_contains "$(sed -n 1p "$TEST_DIR/claude-calls")" "--model m-prod" "the declared production model" || return 1
    assert_contains "$(sed -n 2p "$TEST_DIR/claude-calls")" "--model m-case" "a case's own model wins" || return 1
    assert_eq '{"claude":"m-prod"}' "$(summary | jq -c .models)" "the record names the model" || return 1
    EXOBRAIN_TEST_MODEL=m-fast runner --cases global-case >/dev/null 2>&1 || return 1
    assert_contains "$(sed -n 3p "$TEST_DIR/claude-calls")" "--model m-fast" "EXOBRAIN_TEST_MODEL overrides the default" || return 1
    assert_eq '{"claude":"m-fast"}' "$(summary | jq -c .models)"
}

# failing_claude — a fake claude that fails by its prompt: one holding FAIL124 times
# out (exit 124), one holding FAILONCE fails on its first call only, one holding FAIL
# prints a spend-limit error and exits 1; any other prompt passes.
failing_claude() {
    cat > "$FAKE_BIN/claude" <<EOF
#!/usr/bin/env bash
[[ "\${1:-}" == --version ]] && { echo fake; exit 0; }
p="\$(cat)"; echo "\$p" >> "$TEST_DIR/claude-calls"
case "\$p" in
    *FAIL124*)  echo "partial"; exit 124 ;;
    *FAILONCE*) [[ -e "$TEST_DIR/failed-once" ]] || { touch "$TEST_DIR/failed-once"; echo "API Error: overloaded"; exit 1; } ;;
    *FAIL*)     echo "Credit balance is too low"; exit 1 ;;
esac
echo ok
EOF
    chmod +x "$FAKE_BIN/claude"
}

# set_prompt <case> <prompt> — rewrite a global case's prompt and commit it.
set_prompt() {
    printf '%s\n' "$2" > "$INST/skills/exobrain-tests/behavior/cases/$1/prompt.md"
    git -C "$INST" -c user.email=t@t.test -c user.name=t commit -q -am "Prompt $1"
}

test_a_failed_session_is_an_error_and_stops_the_agent() {
    setup_instance; failing_claude
    set_prompt global-case FAIL
    set_meta "$INST/skills/exobrain-tests/behavior/cases/global-case" '.runs = 2'
    local out rc; out="$(runner --cases global-case,shadowed 2>&1)"; rc=$?
    assert_eq 2 "$rc" "exit code" || return 1
    assert_contains "$out" "not graded): Credit balance is too low" "the error is named" || return 1
    assert_contains "$out" "remaining cases were skipped" || return 1
    assert_eq "" "$(cat "$TEST_DIR/checks")" "no check saw a failed session" || return 1
    assert_eq 2 "$(wc -l < "$TEST_DIR/claude-calls" | tr -d ' ')" "the next case never ran" || return 1
    assert_eq 'ERROR 0 2' "$(summary | jq -r '.cases[0] | "\(.verdict) \(.passes) \(.errors)"')" || return 1
    assert_eq 1 "$(summary | jq '.cases | length')" "only the failed case is recorded" || return 1
    assert_eq true "$(summary | jq -r .harness_error)" || return 1
    assert_eq agent "$(jq -r .reason "$INST"/tmp/test-runs/*/claude/global-case/run-1/result.json)"
}

test_a_timeout_is_an_error_but_the_next_case_runs() {
    setup_instance; failing_claude
    set_prompt global-case FAIL124
    local rc; runner --cases global-case,shadowed >/dev/null 2>&1; rc=$?
    assert_eq 1 "$rc" "below threshold, not a harness error" || return 1
    assert_eq 'ERROR PASS' "$(summary | jq -r '[.cases[].verdict] | join(" ")')" "the timed-out case errs; the next one ran" || return 1
    assert_eq false "$(summary | jq -r .harness_error)"
}

test_one_errored_run_makes_the_case_error_not_fail() {
    setup_instance; failing_claude
    set_prompt global-case FAILONCE
    set_meta "$INST/skills/exobrain-tests/behavior/cases/global-case" '.runs = 2'
    runner --cases global-case,shadowed --parallel 1 >/dev/null 2>&1
    assert_eq 'ERROR 1 1' "$(summary | jq -r '.cases[0] | "\(.verdict) \(.passes) \(.errors)"')" "no run failed its check" || return 1
    assert_eq 2 "$(summary | jq '.cases | length')" "one failed session does not stop the agent"
}

test_a_failing_setup_is_an_error() {
    setup_instance
    local d="$INST/skills/exobrain-tests/behavior/cases/global-case"
    printf '#!/usr/bin/env bash\nexit 1\n' > "$d/setup.sh"
    git -C "$INST" add -A; git -C "$INST" -c user.email=t@t.test -c user.name=t commit -q -m "Break setup"
    local out; out="$(runner --cases global-case 2>&1)"
    assert_contains "$out" "setup.sh failed" || return 1
    [[ ! -s "$TEST_DIR/claude-calls" ]] || { echo "the agent ran on an unseeded instance"; return 1; }
    assert_eq 'ERROR' "$(summary | jq -r '.cases[0].verdict')"
}

# stub_review <exit> [<output>] — a scripts/authoring-review.sh in the fake instance that
# records its arguments in $TEST_DIR/review-calls, prints <output> and exits <exit>.
stub_review() {
    printf '#!/usr/bin/env bash\necho "args:$*" >> %q\nprintf "%%s\\n" %q\nexit %s\n' \
        "$TEST_DIR/review-calls" "${2:-}" "$1" > "$INST/scripts/authoring-review.sh"
    chmod +x "$INST/scripts/authoring-review.sh"
}

test_review_findings_stop_the_run_before_a_session() {
    setup_instance; stub_review 1 'AGENTS.md: spec tightness -- trim it.'
    local out rc; out="$(runner --cases global-case 2>&1)"; rc=$?
    assert_eq 2 "$rc" "exit code" || return 1
    assert_contains "$out" "AGENTS.md: spec tightness -- trim it." "the findings are shown" || return 1
    [[ ! -s "$TEST_DIR/claude-calls" ]] || { echo "an agent session ran"; return 1; }
    runner --working-tree --cases global-case >/dev/null 2>&1
    assert_eq $'args:--before-run\nargs:--before-run --working-tree' "$(cat "$TEST_DIR/review-calls")" "a run skips the proof gate; a working-tree run reviews the working tree" || return 1
    stub_review 0
    runner --cases global-case >/dev/null 2>&1 || { echo "a clean review should let the run go on"; return 1; }
    [[ -s "$TEST_DIR/claude-calls" ]] || { echo "no session after a clean review"; return 1; }
}

test_build_only_skips_the_review() {
    setup_instance; stub_review 1 'a finding'
    runner --build-only >/dev/null 2>&1 || return 1
    [[ ! -e "$TEST_DIR/review-calls" ]] || { echo "the review ran for a build-only run"; return 1; }
}

# ---------------------------------------------------------------------------

command -v jq >/dev/null || { echo "jq not on PATH" >&2; exit 2; }

run_test run_records_what_it_tested                 test_run_records_what_it_tested
run_test working_tree_run_records_the_working_tree  test_working_tree_run_records_the_working_tree
run_test the_copy_holds_no_case_or_answer test_the_copy_holds_no_case_or_answer
run_test the_agent_cannot_read_the_case_name test_the_agent_cannot_read_the_case_name
run_test codex_copy_is_wired_and_ignores_the_users_config test_codex_copy_is_wired_and_ignores_the_users_config
run_test scope_wires_every_copy_and_records_the_leaf test_scope_wires_every_copy_and_records_the_leaf
run_test scope_adds_its_chain_cases_innermost_wins  test_scope_adds_its_chain_cases_innermost_wins
run_test each_case_records_what_it_covers           test_each_case_records_what_it_covers
run_test skill_cases_are_discovered_beside_their_skill test_skill_cases_are_discovered_beside_their_skill
run_test unknown_scope_is_a_harness_error           test_unknown_scope_is_a_harness_error
run_test missing_case_is_recorded_as_a_harness_error test_missing_case_is_recorded_as_a_harness_error
run_test case_env_reaches_the_engine                 test_case_env_reaches_the_engine
run_test permission_mode_applies_under_a_security_profile test_permission_mode_applies_under_a_security_profile
run_test permission_mode_outside_a_security_profile_is_a_harness_error test_permission_mode_outside_a_security_profile_is_a_harness_error
run_test codex_security_profile_pins_a_non_login_shell test_codex_security_profile_pins_a_non_login_shell
run_test cases_run_on_the_declared_production_model test_cases_run_on_the_declared_production_model
run_test runs_of_a_case_go_in_parallel_and_tally   test_runs_of_a_case_go_in_parallel_and_tally
run_test a_failed_session_is_an_error_and_stops_the_agent test_a_failed_session_is_an_error_and_stops_the_agent
run_test a_timeout_is_an_error_but_the_next_case_runs test_a_timeout_is_an_error_but_the_next_case_runs
run_test one_errored_run_makes_the_case_error_not_fail test_one_errored_run_makes_the_case_error_not_fail
run_test a_failing_setup_is_an_error                 test_a_failing_setup_is_an_error
run_test review_findings_stop_the_run_before_a_session test_review_findings_stop_the_run_before_a_session
run_test build_only_skips_the_review                 test_build_only_skips_the_review

echo ""
if [[ $TESTS_FAILED -gt 0 ]]; then
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" ${FAILURES[*]+"${FAILURES[*]}"}
    exit 1
fi
printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
