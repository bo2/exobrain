#!/usr/bin/env bash
# covers: the broken-link check in validate-exobrain.sh and scripts/broken-links.py (a relative Markdown link naming no file)
# test-broken-links.sh — the broken-link check in validate-exobrain.sh
# (scripts/broken-links.py): a relative Markdown link whose target is no file of
# the repository is refused wherever it stands, including in a file the branch
# never touched whose target the branch moved or deleted. A link that resolves, a
# URL, an anchor, a link in a fenced block or a code span, a placeholder, a link
# into a git-ignored directory, and a link in a workspace, a _raw/ capture, a test
# fixture, a timeline or a history file all pass.
#
#   skills/exobrain-tests/unit/test-broken-links.sh            # run all
#   skills/exobrain-tests/unit/test-broken-links.sh <pattern>  # filter by name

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
    printf "${DIM}%-58s${RESET} " "$name"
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

# make_repo — a minimal exobrain whose base commit holds two domains that link to
# each other soundly, with origin/main pointing at it.
make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    mkdir -p scripts knowledge/health/technical knowledge/health/_meta knowledge/health/_raw knowledge/billing \
             workspaces/2026/09/audit groups/g/skills/s
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$SCRIPTS_DIR/broken-links.py" scripts/
    printf '# Exobrain\n' > AGENTS.md
    printf '{"scopes":[]}\n' > scopes.json
    printf '{"skills":[]}\n' > skills.json
    printf 'tmp/\n.claude/\n' > .gitignore
    printf '# Workspaces\n' > workspaces/README.md
    printf '# Health\n\n[pipeline](technical/pipeline.md) · [billing](../billing/) · [ledger](../billing/ledger.md#rows)\n' > knowledge/health/README.md
    printf '# Pipeline\n\nBack to [the index](../README.md).\n' > knowledge/health/technical/pipeline.md
    printf '# Billing\n' > knowledge/billing/README.md
    printf '# Ledger\n\n## Rows\n' > knowledge/billing/ledger.md
    git add -A && git commit -qm base
    git update-ref refs/remotes/origin/main HEAD
}

commit_all() { git add -A && git commit -qm change; }
check() { bash scripts/validate-exobrain.sh 2>&1; }

test_sound_tree_passes() {
    make_repo || return 1
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "broken link"
}

test_link_to_a_missing_file_is_refused() {
    make_repo || return 1
    printf '# Notes\n\nSee [the runbook](runbook.md) and [costs](../billing/costs.md).\n' > knowledge/health/notes.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "broken link" || return 1
    assert_contains "$out" "knowledge/health/notes.md:3 -> runbook.md" || return 1
    assert_contains "$out" "knowledge/health/notes.md:3 -> ../billing/costs.md"
}

test_moved_target_breaks_an_untouched_file() {
    make_repo || return 1
    mkdir -p knowledge/billing/technical
    git mv knowledge/billing/ledger.md knowledge/billing/technical/ledger.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/README.md:3 -> ../billing/ledger.md#rows" "the file holding the link is not in the diff"
}

test_deleted_target_breaks_an_untouched_file() {
    make_repo || return 1
    git rm -q knowledge/health/technical/pipeline.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/README.md:3 -> technical/pipeline.md"
}

test_link_written_from_the_wrong_directory_is_refused() {
    make_repo || return 1
    printf '# Raw\n' > knowledge/health/_raw/slack.md
    printf '# Sources\n\n- [`_raw/slack.md`](_raw/slack.md)\n- [`_raw/slack.md`](../_raw/slack.md)\n' > knowledge/health/_meta/sources.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/_meta/sources.md:3 -> _raw/slack.md" || return 1
    assert_not_contains "$out" "sources.md:4" "the same file linked from the right depth passes"
}

test_line_number_suffix_is_refused() {
    make_repo || return 1
    printf 'See [ledger.md:12](../billing/ledger.md:12).\n' > knowledge/health/notes.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/notes.md:1 -> ../billing/ledger.md:12"
}

test_what_is_not_a_repository_path_passes() {
    make_repo || return 1
    cat > knowledge/health/notes.md <<'MD'
# Notes

[site](https://example.com/a.md) · [mail](mailto:a@example.com) · [here](#notes) · [root](/knowledge/billing/ledger.md)
[placeholder](url) · [more](...) · [spaced](<../billing/ledger.md>) · [titled](../billing/ledger.md "The ledger")
A link form in a span: `[text](missing.md)` and an image form `![alt](charts/none.svg)`.
Generated: [skill](../../.claude/skills/x/SKILL.md) · scratch: [out](../../tmp/report.md)

```markdown
[example](not-there.md)
```

~~~
[example](nor-there.md)
~~~
MD
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "broken link"
}

test_root_relative_link_to_a_missing_file_is_refused() {
    make_repo || return 1
    printf 'See [gone](/knowledge/billing/gone.md).\n' > knowledge/health/notes.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/notes.md:1 -> /knowledge/billing/gone.md"
}

test_files_that_cite_what_was_are_not_read() {
    make_repo || return 1
    mkdir -p knowledge/health/tests/behavior/case tests/behavior/case
    printf -- '---\nstatus: active\ncreated: 2026-09-01\nowner: t\n---\n\n# Audit\n\n[gone](gone.md)\n' > workspaces/2026/09/audit/README.md
    printf '[gone](gone.md)\n' > knowledge/health/_raw/capture.md
    printf '| 2026-09-01 | t | moved [the page](old-page.md) |\n' > knowledge/health/TIMELINE.md
    printf 'Was in [the old page](old-page.md).\n' > knowledge/health/history-technical.md
    printf 'Read [the request](../../../knowledge/inbox/request.md).\n' > tests/behavior/case/prompt.md
    printf 'Read [the request](request.md).\n' > knowledge/health/tests/behavior/case/prompt.md
    printf '# Feed\n\n[card](cards/0001.md)\n' > adopted-feed.md
    mkdir -p seed/feed seed/site/docs seed/skills/create-instance
    printf '# 0001\n\nSee [the old page](../../knowledge/health/old-page.md).\n' > seed/feed/0001-card.md
    printf '# Start\n\nNext: [scopes](/scopes/).\n' > seed/site/docs/start.md
    printf '# Instance\n\nSee [the meta-domain](knowledge/exobrain/).\n' > seed/skills/create-instance/instance-readme.md
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "broken link"
}

test_skill_and_spec_files_are_read() {
    make_repo || return 1
    printf '# Skill\n\nRun per [the guide](references/guide.md).\n' > groups/g/skills/s/SKILL.md
    printf '# Root\n\nSee [the manual](knowledge/manual/).\n' > AGENTS.md
    commit_all
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "groups/g/skills/s/SKILL.md:3 -> references/guide.md" || return 1
    assert_contains "$out" "AGENTS.md:3 -> knowledge/manual/"
}

test_uncommitted_new_target_counts() {
    make_repo || return 1
    printf '# Runbook\n' > knowledge/health/runbook.md
    printf 'See [the runbook](runbook.md).\n' > knowledge/health/notes.md
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "broken link" "a file not yet added is still a file of the checkout"
}

test_target_deleted_on_disk_but_still_staged_is_refused() {
    make_repo || return 1
    rm knowledge/billing/ledger.md
    local out; out="$(check)" && { echo "should fail: $out"; return 1; }
    assert_contains "$out" "knowledge/health/README.md:3 -> ../billing/ledger.md#rows" "the index still lists the file; the working tree does not hold it"
}

test_missing_helper_skips_the_check() {
    make_repo || return 1
    rm scripts/broken-links.py
    printf 'See [gone](gone.md).\n' > knowledge/health/notes.md
    commit_all
    local out; out="$(check)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "broken link"
}

run_test "sound tree passes"                                    test_sound_tree_passes
run_test "link to a missing file is refused"                    test_link_to_a_missing_file_is_refused
run_test "moved target breaks an untouched file"                test_moved_target_breaks_an_untouched_file
run_test "deleted target breaks an untouched file"              test_deleted_target_breaks_an_untouched_file
run_test "link written from the wrong directory is refused"     test_link_written_from_the_wrong_directory_is_refused
run_test "line-number suffix is refused"                        test_line_number_suffix_is_refused
run_test "what is not a repository path passes"                 test_what_is_not_a_repository_path_passes
run_test "root-relative link to a missing file is refused"      test_root_relative_link_to_a_missing_file_is_refused
run_test "files that cite what was are not read"                test_files_that_cite_what_was_are_not_read
run_test "skill and spec files are read"                        test_skill_and_spec_files_are_read
run_test "uncommitted new target counts"                        test_uncommitted_new_target_counts
run_test "target deleted on disk but still staged is refused"   test_target_deleted_on_disk_but_still_staged_is_refused
run_test "missing helper skips the check"                       test_missing_helper_skips_the_check

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
