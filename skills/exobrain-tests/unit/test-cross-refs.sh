#!/usr/bin/env bash
# covers: the added-line reference checks in validate-exobrain.sh and scripts/section-refs.py (a § naming no heading of its file, a knob default beside its name, a merge subject in a timeline row, a link into a dated workspace)
# test-cross-refs.sh — the added-line checks in validate-exobrain.sh that keep a
# markdown file's references current: a `§ Heading` after a file's name that names
# no heading or bold label of that file (scripts/section-refs.py), a knob's numeric
# default beside its EXOBRAIN_* name, a TIMELINE.md row carrying a merge
# commit's subject, and a link from a surface that must stay current into a dated
# workspace. A line already on the default branch is grandfathered.
#
#   skills/exobrain-tests/unit/test-cross-refs.sh            # run all
#   skills/exobrain-tests/unit/test-cross-refs.sh <pattern>  # filter by name
#
# The checks are diff-scoped, so each test builds a real git repo with a base
# commit and a default-branch ref to diff against.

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

assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in output"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' present in output"; echo "$1"; return 1; }; }

# make_repo — a minimal exobrain on a base commit with origin/main pointing at it: a
# domain with headings and bold labels, a root skill, a tracked timeline, a dated
# workspace, and a feed card.
make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts knowledge/health/sub skills/triage/tests workspaces/2026/09/01-audit knowledge/tracked seed/feed
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$SCRIPTS_DIR/section-refs.py" scripts/
    printf '# Exobrain\n\n## Git workflow\n\nRules.\n\n## Security — invariant, preserve exactly\n\nRules.\n' > AGENTS.md
    printf '{"scopes":[]}\n' > scopes.json
    printf '{"skills":[]}\n' > skills.json
    printf '# Health\n\n## Collision avoidance — parallel work\n\nText.\n\n## Isolation\n\n- **Reading the numbers.** Text.\n\n## 4. Prescription is expensive\n\n### 7. Handover\n' > knowledge/health/README.md
    printf '# Notes\n' > knowledge/health/notes.md
    printf -- '---\nname: triage\n---\n# Triage\n\n## Add a case\n' > skills/triage/SKILL.md
    printf '# Workspaces\n' > workspaces/README.md
    printf -- '---\nstatus: active\ncreated: 2026-09-01\nowner: t\n---\n\n# Audit\n' > workspaces/2026/09/01-audit/README.md
    printf '# Timeline\n\n| Date | Author | Summary |\n|------|--------|---------|\n| 2026-01-01 | a | Merge branch main into old |\n' > knowledge/tracked/TIMELINE.md
    printf 'See `README.md` § Gone.\n' > knowledge/health/legacy.md
    git add -A && git commit -qm base
    git update-ref refs/remotes/origin/main HEAD
}

commit_all() { git add -A && git commit -qm change; }
check() { bash scripts/validate-exobrain.sh 2>&1; }

test_dead_section_reference_is_refused() {
    make_repo || return 1
    printf 'See `README.md` § Collisions, [the root](../../AGENTS.md) § Push gates, AGENTS.md § Tooling and the `triage` skill § Remove a case.\n' > knowledge/health/notes.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "section reference names no heading of its file" || return 1
    assert_contains "$out" "knowledge/health/notes.md:1: § Collisions is not a section of knowledge/health/README.md" "a backticked path resolves from the file's directory" || return 1
    assert_contains "$out" "§ Push gates is not a section of AGENTS.md" "a link resolves the same way" || return 1
    assert_contains "$out" "§ Tooling is not a section of AGENTS.md" "a bare path resolves from the repo root" || return 1
    assert_contains "$out" "§ Remove a case is not a section of skills/triage/SKILL.md" "the skill form resolves to its SKILL.md"
}

# The added lines come from git's own diff, whatever tool or filter the git config names.
test_a_configured_diff_tool_hides_nothing() {
    make_repo || return 1
    printf 'More.\nSee `README.md` § Absent.\n' >> knowledge/health/legacy.md
    commit_all
    printf '#!/bin/sh\necho "a side-by-side view"\n' > "$TEST_DIR/view"; chmod +x "$TEST_DIR/view"
    local out
    git config diff.external "$TEST_DIR/view"
    out="$(check)" && { echo "an external diff tool hid it: $out"; return 1; }
    assert_contains "$out" "§ Absent is not a section" || return 1
    git config --unset diff.external
    git config diff.doc.textconv "$TEST_DIR/view"; printf '*.md diff=doc\n' > .git/info/attributes
    out="$(check)" && { echo "a textconv filter hid it: $out"; return 1; }
    assert_contains "$out" "§ Absent is not a section"
}

test_references_that_resolve_pass() {
    make_repo || return 1
    {
        printf 'See `README.md` § Collision avoidance, [the root](../../AGENTS.md) § Git workflow and the `triage` skill § Add a case.\n'
        printf 'Also `knowledge/health/README.md` § Isolation above, `README.md` § Reading the numbers, `README.md` § Handover and `README.md` § 4 is blunt.\n'
        printf 'Root `AGENTS.md` § Security, the `triage` SKILL.md § Add a case.\n'
        printf 'A bare § Nothing stands alone; `missing.md` § Nothing resolves to no file.\n'
    } > knowledge/health/notes.md
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "section reference"
}

test_section_references_are_grandfathered_and_scoped() {
    make_repo || return 1
    printf 'See `README.md` § Gone.\nMore.\n' > knowledge/health/legacy.md
    printf -- '---\nstatus: active\ncreated: 2026-09-01\nowner: t\n---\n\n# Audit\n\nSee `../../../../knowledge/health/README.md` § Gone.\n' > workspaces/2026/09/01-audit/README.md
    printf 'Prompt: `AGENTS.md` § Nowhere.\n' > skills/triage/tests/prompt.md
    printf -- '---\nid: 0001\n---\nMoved `AGENTS.md` § Old heading away.\n' > seed/feed/0001-card.md
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "section reference"
}

test_knob_default_beside_its_name_is_refused() {
    make_repo || return 1
    {
        printf 'The window is `EXOBRAIN_SCRATCH_DAYS` (30) by default.\n'
        printf 'Stale: EXOBRAIN_LAND_STALE_DAYS, 2, days.\n'
        printf 'Quiet: `EXOBRAIN_LAND_QUIET_MINUTES` defaults to 60.\n'
        printf 'Window: `EXOBRAIN_SCRATCH_DAYS` (default 30).\n'
        printf 'Skip with `EXOBRAIN_SKIP_AUTHORING_REVIEW=1`; past `EXOBRAIN_SCRATCH_DAYS` the healthcheck names it, 2 ways.\n'
    } > knowledge/health/notes.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    local n; n="$(grep -c "a knob's default beside its name" <<< "$out")"
    [[ "$n" == 4 ]] || { echo "expected 4 knob findings, got $n"; echo "$out"; return 1; }
    assert_not_contains "$out" "notes.md:5" "a usage and a knob named without its value pass"
}

test_merge_subject_in_a_timeline_row_is_refused() {
    make_repo || return 1
    printf '| 2026-02-02 | b | Merge branch '"'"'main'"'"' into feat |\n| 2026-02-02 | b | Record the merge of two accounts |\n' >> knowledge/tracked/TIMELINE.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "timeline row carries a merge commit's subject" || return 1
    assert_contains "$out" "knowledge/tracked/TIMELINE.md:6" || return 1
    assert_not_contains "$out" "TIMELINE.md:7" "a summary about a merge is a summary" || return 1
    assert_not_contains "$out" "TIMELINE.md:5" "the row already on the base is grandfathered"
}

test_link_into_a_workspace_is_refused() {
    make_repo || return 1
    printf '# Health\n\nFindings: [audit](../../workspaces/2026/09/01-audit/README.md).\n' >> knowledge/health/README.md
    printf 'See [it](../../../workspaces/2026/09/01-audit/README.md#x).\n' > knowledge/health/sub/notes.md
    printf -- '---\nname: triage\n---\n# Triage\n\n## Add a case\n\n[audit](../../workspaces/2026/09/01-audit/README.md)\n' > skills/triage/SKILL.md
    printf '# Exobrain\n\n[audit](workspaces/2026/09/01-audit/README.md)\n' >> AGENTS.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "link into a workspace from a surface that must stay current" || return 1
    assert_contains "$out" "knowledge/health/README.md:" "a domain" || return 1
    assert_contains "$out" "knowledge/health/sub/notes.md:1" "a nested file resolves .. correctly" || return 1
    assert_contains "$out" "skills/triage/SKILL.md:8" "a skill" || return 1
    assert_contains "$out" ": AGENTS.md:" "a root-level file resolves without a directory"
}

test_workspace_guide_links_records_and_old_links_pass() {
    make_repo || return 1
    printf 'Old: [audit](../../workspaces/2026/09/01-audit/README.md).\n' > knowledge/health/notes.md
    commit_all
    git update-ref refs/remotes/origin/main HEAD
    {
        printf 'Old: [audit](../../workspaces/2026/09/01-audit/README.md).\n'
        printf 'How to: [workspaces](../../workspaces/README.md). Provenance: workspaces/2026/09/01-audit.\n'
    } > knowledge/health/notes.md
    printf '| 2026-09-01 | t | [audit](../../workspaces/2026/09/01-audit/README.md) |\n' >> knowledge/tracked/TIMELINE.md
    mkdir -p workspaces/2026/10/01-next
    printf -- '---\nstatus: active\ncreated: 2026-09-01\nowner: t\n---\n\n# Next\n\nContinues [the audit](../../09/01-audit/README.md).\n' > workspaces/2026/10/01-next/README.md
    printf -- '---\nid: 0002\n---\nFrom [the audit](../../workspaces/2026/09/01-audit/README.md).\n' > seed/feed/0002-card.md
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "link into a workspace"
}

run_test "a dead section reference is refused"              test_dead_section_reference_is_refused
run_test "a configured diff tool hides nothing"        test_a_configured_diff_tool_hides_nothing
run_test "references that resolve pass"                      test_references_that_resolve_pass
run_test "grandfathered, workspace, test and feed lines pass" test_section_references_are_grandfathered_and_scoped
run_test "a knob's default beside its name is refused"       test_knob_default_beside_its_name_is_refused
run_test "a merge subject in a timeline row is refused"      test_merge_subject_in_a_timeline_row_is_refused
run_test "a link into a workspace is refused"                test_link_into_a_workspace_is_refused
run_test "guide links, records and old links pass"           test_workspace_guide_links_records_and_old_links_pass

echo ""
printf "Ran %d  ${GREEN}passed %d${RESET}  ${RED}failed %d${RESET}\n" "$TESTS_RUN" "$TESTS_PASSED" "$TESTS_FAILED"
if [[ $TESTS_FAILED -gt 0 ]]; then printf 'Failures: %s\n' ${FAILURES[*]+"${FAILURES[*]}"}; exit 1; fi
exit 0
