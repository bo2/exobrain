#!/usr/bin/env bash
# covers: the index-row check in validate-exobrain.sh (a row for an optional skill, tool doc, domain, or mount hold that a branch writes past the word cap)
# test-index-rows.sh — the index-row check in validate-exobrain.sh. An optional
# skill, a tool doc, a domain, and a mount's held domain each get one row in the
# auto-loaded indexes, cut at a word cap (INDEX_ROW_WORDS in skills-registry.sh);
# the validator refuses a row a branch writes that the cap would cut, and leaves
# alone a row that already overflowed and did not change.
#
#   skills/exobrain-tests/unit/test-index-rows.sh            # run all
#   skills/exobrain-tests/unit/test-index-rows.sh <pattern>  # filter by name
#
# The check is diff-scoped, so each test builds a real git repo with a base
# commit and a default-branch ref to diff against.

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
SCRIPTS_DIR="$REPO_DIR/scripts"
# shellcheck source=../../../scripts/skills-registry.sh
source "$SCRIPTS_DIR/skills-registry.sh"   # for INDEX_ROW_WORDS
CAP="$INDEX_ROW_WORDS"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-56s${RESET} " "$name"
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

# long <n> — one sentence of n words.
long()   { local i out="Starts"; for ((i = 2; i <= $1; i++)); do out+=" word"; done; printf '%s.' "$out"; }
tool()   { printf '# Thing\n\n%s\n\n## At a glance\n- **Reach:** read-only\n' "$1"; }
domain() { printf -- '---\nname: area\ntype: reference\ncurator: alex\nsummary: %s\n---\n\n# Area\n\n%s\n' "$1" "${2:-Body.}"; }
# skill <name> <description> [summary]
skill()  { printf -- '---\nname: %s\n%sdescription: "%s"\n---\n\n# %s\n' "$1" "${3:+summary: \"$3\"
}" "$2" "$1"; }
mounts() { printf '{"mounts":[{"name":"fx","repo":"https://example.com/fx.git","audience":["alex"],"purpose":"Fixture.","holds":{"projects":"%s"}}]}\n' "$1"; }

make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts tools knowledge/area skills/opt skills/core groups/acme/tools groups/acme/skills/grp
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$SCRIPTS_DIR/skills-registry.sh" scripts/
    printf '# Exobrain\n' > AGENTS.md
    printf '# acme\n' > groups/acme/AGENTS.md
    printf '{"scopes":[{"type":"group","collection":"groups"}]}\n' > scopes.json
    printf '{"skills":[{"name":"opt","owner":"alex","tier":"optional"},{"name":"core","owner":"alex","tier":"always"}]}\n' > skills.json
    printf '{"skills":[{"name":"grp","owner":"alex","tier":"unlisted"}]}\n' > groups/acme/skills.json
    tool "A short purpose." > tools/thing.md
    tool "$(long 40)" > tools/example-tool.md
    domain "A short scope." > knowledge/area/README.md
    skill opt "A short description." > skills/opt/SKILL.md
    skill core "A short description." > skills/core/SKILL.md
    skill grp "A short description." > groups/acme/skills/grp/SKILL.md
    mounts "Short." > mounts.json
    git add -A && git commit -qm base
    git update-ref refs/remotes/origin/main HEAD
}

commit_all() { git add -A && git commit -qm "${1:-change}"; }
check() { bash scripts/validate-exobrain.sh 2>&1; }

test_tool_first_sentence_past_the_cap_is_refused() {
    make_repo || return 1
    tool "$(long $((CAP + 5)))" > tools/thing.md; commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "index row would be cut: tools/thing.md — it runs $((CAP + 5)) words and the index holds $CAP" || return 1
    assert_contains "$out" "shorten the doc's first sentence" "names the fix"
}

test_detail_in_the_second_sentence_passes() {
    make_repo || return 1
    tool "$(long 12) $(long 40)" > tools/thing.md
    tool "$(long "$CAP")" > groups/acme/tools/other.md
    tool "$(long 50)" > tools/example-tool.md; commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "index row would be cut" "a row at the cap, and the template, pass"
}

test_domain_summary_past_the_cap_is_refused() {
    make_repo || return 1
    domain "$(long $((CAP + 1)))" > knowledge/area/README.md; commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "index row would be cut: knowledge/area/README.md — it runs $((CAP + 1)) words" || return 1
    assert_contains "$out" 'shorten the first sentence of the README'"'"'s `summary:`'
}

# A row that already overflowed is refused only when the branch rewrites it: an edit
# to the body of its file passes.
test_unchanged_overflow_is_grandfathered() {
    make_repo || return 1
    domain "$(long 40)" > knowledge/area/README.md
    tool "$(long 40)" > tools/thing.md; commit_all
    git update-ref refs/remotes/origin/main HEAD
    domain "$(long 40)" "A new body." > knowledge/area/README.md
    printf '\nMore detail.\n' >> tools/thing.md; commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "index row would be cut" "the rows did not change" || return 1
    domain "$(long 39)" "A new body." > knowledge/area/README.md; commit_all
    out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/area/README.md — it runs 39 words" "a rewritten row is held to the cap"
}

# Only a skill some skills.json makes optional has a row. Its summary is used as
# written, so the whole of it counts; without one the description's first sentence
# is the row.
test_optional_skill_row() {
    make_repo || return 1
    skill opt "$(long 30) Use when asked." > skills/opt/SKILL.md
    skill core "$(long 30) Use when asked." > skills/core/SKILL.md; commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "index row would be cut: skills/opt/SKILL.md — it runs 30 words" || return 1
    assert_contains "$out" 'give the skill a `summary:` frontmatter line that fits' || return 1
    assert_not_contains "$out" "skills/core/SKILL.md" "an always-tier skill has no row" || return 1
    skill opt "$(long 30) Use when asked." "A short row." > skills/opt/SKILL.md; commit_all summary
    out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "index row would be cut" "a summary that fits answers it" || return 1
    skill opt "A short description." "First part. $(long "$CAP")" > skills/opt/SKILL.md; commit_all long-summary
    out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "skills/opt/SKILL.md — it runs $((CAP + 2)) words" "a summary counts whole, not by its first sentence"
}

# A skill its own scope leaves unlisted still has a row once an override anywhere
# makes it optional.
test_override_to_optional_counts() {
    make_repo || return 1
    skill grp "$(long 30)" > groups/acme/skills/grp/SKILL.md; commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "index row would be cut" "an unlisted skill has no row" || return 1
    printf '{"skills":[{"name":"opt","owner":"alex","tier":"optional"},{"name":"grp","from":"groups/acme","tier":"optional"}]}\n' > skills.json
    skill grp "$(long 31)" > groups/acme/skills/grp/SKILL.md; commit_all
    out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "index row would be cut: groups/acme/skills/grp/SKILL.md — it runs 31 words"
}

# A held domain's description in mounts.json is the mounted row: a changed one is
# held to the cap, an unchanged one is not.
test_mount_hold_description() {
    make_repo || return 1
    mounts "$(long $((CAP + 3)))" > mounts.json; commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "index row would be cut: mounts.json — mount 'fx' holds 'projects' with a description that runs $((CAP + 3)) words" || return 1
    git update-ref refs/remotes/origin/main HEAD
    jq '.mounts[0].purpose = "Fixture, renamed."' mounts.json > m.t && mv m.t mounts.json; commit_all
    out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "index row would be cut" "an unchanged description is grandfathered"
}

run_test "tool: first sentence past the cap is refused"    test_tool_first_sentence_past_the_cap_is_refused
run_test "tool: detail in the second sentence passes"      test_detail_in_the_second_sentence_passes
run_test "domain: summary past the cap is refused"         test_domain_summary_past_the_cap_is_refused
run_test "an unchanged overflowing row is grandfathered"   test_unchanged_overflow_is_grandfathered
run_test "skill: optional only, summary counts whole"      test_optional_skill_row
run_test "skill: an override to optional gives it a row"   test_override_to_optional_counts
run_test "mount: a changed hold description is held"       test_mount_hold_description

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
