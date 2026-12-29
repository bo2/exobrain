#!/usr/bin/env bash
# covers: scripts/land.sh (the one-command land from a worktree, its gates — the verification gate by kind of change and the domain conflict gate included — and resume paths, --detach, and --sweep)
# shards: 5
# test-land.sh — tests for land.sh: the one-command land from a worktree
# onto the default branch, and its --sweep over pending worktrees. Exercises the
# framework script in <repo>/scripts/ of whichever instance this suite is
# installed in.
#
#   skills/exobrain-tests/unit/test-land.sh            # run all
#   skills/exobrain-tests/unit/test-land.sh <pattern>  # filter by name
#
# Each test builds a bare "origin", a main checkout cloned from it, and worktrees
# off that, all in a temp dir; the gates (validate-exobrain.sh,
# authoring-review.sh, the unit suite) are stubs that record being called, and
# `gh` is a fake on PATH that keeps PR state in a file and squash-merges into the
# bare origin the way the forge would. No network, no credentials, nothing
# touches the real repo.

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"          # .../exobrain-tests/unit
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"        # repo root: unit→exobrain-tests→skills→root
SCRIPTS_DIR="$REPO_DIR/scripts"                       # framework scripts under test

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'

TEST_NO=0
run_test() {
    TEST_NO=$((TEST_NO + 1))   # UNIT_SHARD=<k>/<n>: this part runs every n-th test from the k-th
    [[ -z "${UNIT_SHARD:-}" ]] || (( (TEST_NO - 1) % ${UNIT_SHARD#*/} == ${UNIT_SHARD%/*} - 1 )) || return 0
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
assert_file()         { [[ -e "$1" ]] || { echo "ASSERT_FILE${2:+ ($2)}: $1 missing"; return 1; }; }
assert_no_file()      { [[ ! -e "$1" ]] || { echo "ASSERT_NO_FILE${2:+ ($2)}: $1 unexpectedly exists"; return 1; }; }

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

ORIGIN=""; MAIN=""; FAKE_BIN=""; REC=""

git_id() { git -C "$1" config user.email t@t.test; git -C "$1" config user.name tester; }

# setup_repo [--no-remote] — bare origin + main checkout on `main`, carrying the
# real land.sh, stub gates (validator, authoring review, unit suite), a
# timeline-tracked domain and a plain one. Sets ORIGIN/MAIN.
setup_repo() {
    local no_remote=0; [[ "${1:-}" == "--no-remote" ]] && no_remote=1
    local seed="$TEST_DIR/seed"
    mkdir -p "$seed/scripts" "$seed/skills/exobrain-tests/unit" "$seed/workspaces/2026/01/01-tracked" "$seed/knowledge/plain" "$seed/people/p"
    cp "$SCRIPTS_DIR/land.sh" "$SCRIPTS_DIR/changed-paths.sh" "$SCRIPTS_DIR/skills-registry.sh" "$seed/scripts/"
    REC="$TEST_DIR/calls"; : > "$REC"
    cat > "$seed/scripts/validate-exobrain.sh" <<EOF
#!/usr/bin/env bash
echo validate >> "$REC"; [[ -z "\${LATE_HOOK:-}" ]] || bash "\$LATE_HOOK"; exit "\${FAKE_VALIDATE_EXIT:-0}"
EOF
    cat > "$seed/scripts/exobrain-healthcheck.sh" <<EOF
#!/usr/bin/env bash
echo "healthcheck \$*" >> "$REC"
[[ "\${FAKE_CONNECTION_EXIT:-0}" == "0" ]] || echo "claude: not connected — run: scripts/connect-agent.sh claude"
exit "\${FAKE_CONNECTION_EXIT:-0}"
EOF
    cat > "$seed/scripts/authoring-review.sh" <<EOF
#!/usr/bin/env bash
if [[ "\${EXOBRAIN_SKIP_AUTHORING_REVIEW:-}" == "1" ]]; then [[ "\$*" == *--required* ]] && exit 3; exit 0; fi
echo "review \$*" >> "$REC"
if [[ "\${FAKE_REVIEW_EXIT:-0}" == "1" ]]; then
    echo "Authoring review flagged possible issues in the changed files:" >&2
    echo "  knowledge/plain/x.md — a session echo" >&2
    echo "For a deeper reader-lens pass, run the audit skill." >&2
fi
exit "\${FAKE_REVIEW_EXIT:-0}"
EOF
    cat > "$seed/skills/exobrain-tests/unit/run.sh" <<EOF
#!/usr/bin/env bash
echo unit >> "$REC"; echo "unit-args \$*" >> "$REC"; exit "\${FAKE_UNIT_EXIT:-0}"
EOF
    chmod +x "$seed/scripts/"*.sh "$seed/skills/exobrain-tests/unit/run.sh"
    printf '# Exobrain\n' > "$seed/AGENTS.md"
    # A domain keeps no timeline, also when its README carries the flag; a workspace does.
    mkdir -p "$seed/knowledge/flagged"
    printf -- '---\nname: flagged\ntimeline: true\n---\n# Flagged\n' > "$seed/knowledge/flagged/README.md"
    printf -- '---\nstatus: active\ntimeline: true\n---\n# Tracked work\n' > "$seed/workspaces/2026/01/01-tracked/README.md"
    printf -- '---\nname: plain\nsummary: Plain facts kept current.\n---\n# Plain\n\nBody.\n' > "$seed/knowledge/plain/README.md"
    printf '# p\n' > "$seed/people/p/AGENTS.md"
    # Skills of each tier and a tool doc, for the gate's kinds of change: a root optional
    # and always skill, an unlisted one, and a person-scope always skill.
    mkdir -p "$seed/skills/opt" "$seed/skills/alw" "$seed/skills/hid" "$seed/people/p/skills/s" "$seed/tools"
    printf '{"skills":[{"name":"opt","owner":"m","tier":"optional","force":true},{"name":"alw","owner":"m","tier":"always","force":true},{"name":"hid","owner":"m","tier":"unlisted","force":true}]}\n' > "$seed/skills.json"
    printf '{"skills":[{"name":"s","owner":"p","tier":"always"}]}\n' > "$seed/people/p/skills.json"
    printf -- '---\nname: %s\nsummary: "Does the %s thing."\n---\n# %s\n\nBody.\n' opt opt opt > "$seed/skills/opt/SKILL.md"
    printf -- '---\nname: %s\nsummary: "Does the %s thing."\n---\n# %s\n\nBody.\n' alw alw alw > "$seed/skills/alw/SKILL.md"
    printf -- '---\nname: %s\nsummary: "Does the %s thing."\n---\n# %s\n\nBody.\n' hid hid hid > "$seed/skills/hid/SKILL.md"
    printf -- '---\nname: s\n---\n# s\n' > "$seed/people/p/skills/s/SKILL.md"
    printf '# t\n\nReads the t service. More on it below.\n\n## Setup\n\nRun it.\n' > "$seed/tools/t.md"
    printf '.exobrain.json\ntmp/\n' > "$seed/.gitignore"
    git -C "$seed" init -q -b main; git_id "$seed"
    git -C "$seed" add -A; git -C "$seed" commit -q -m "Seed"

    if (( no_remote )); then
        MAIN="$seed"; ORIGIN=""
    else
        ORIGIN="$TEST_DIR/origin.git"
        git clone -q --bare "$seed" "$ORIGIN"
        git -C "$ORIGIN" symbolic-ref HEAD refs/heads/main
        MAIN="$TEST_DIR/main"
        git clone -q "$ORIGIN" "$MAIN"; git_id "$MAIN"
    fi
    printf '{"person":"tester-person"}\n' > "$MAIN/.exobrain.json"
    setup_fake_gh
}

# setup_fake_gh — a `gh` on PATH: `pr list --head <b>` reports every PR of that head
# branch from a state file (number, state, and the head commit it was opened at), `pr create` records one, `pr review` appends a review body to
# pr-review-<n> and `pr view` prints them back (or, asked for mergeStateStatus, the
# next line of merge-states, the last line repeating), `pr merge --squash` squash-merges
# the branch into the bare origin's main (refusing on conflict, as the forge would,
# and refusing the next N merges when refuse-merges holds N).
setup_fake_gh() {
    FAKE_BIN="$TEST_DIR/bin"; mkdir -p "$FAKE_BIN"
    local state="$TEST_DIR/prs"; : > "$state"
    cat > "$FAKE_BIN/gh" <<EOF
#!/usr/bin/env bash
set -uo pipefail
STATE="$state"; ORIGIN="$ORIGIN"; SCRATCH="$TEST_DIR/gh-scratch"
echo "gh \$*" >> "$REC"
sub="\${1:-} \${2:-}"; shift 2 || true
move_main() {
    rm -rf "\$SCRATCH"; git clone -q "\$ORIGIN" "\$SCRATCH"
    git -C "\$SCRATCH" config user.email other@t.test; git -C "\$SCRATCH" config user.name other
    git -C "\$SCRATCH" checkout -q main; mkdir -p "\$SCRATCH/knowledge/plain"
    echo "\$1" > "\$SCRATCH/knowledge/plain/\$1.md"
    git -C "\$SCRATCH" add -A && git -C "\$SCRATCH" commit -q -m "Change \$1" && git -C "\$SCRATCH" push -q origin main
}
# A default branch that never rests: another change lands each time the PRs are listed.
if [[ -f "$TEST_DIR/move-main-always" && "\$sub" == "pr list" ]]; then
    k=\$(( \$(cat "$TEST_DIR/moves" 2>/dev/null || echo 0) + 1 )); echo "\$k" > "$TEST_DIR/moves"
    move_main "move-\$k"
fi
case "\$sub" in
  "pr list")
    head=""; while [[ \$# -gt 0 ]]; do case "\$1" in --head) head="\$2"; shift 2;; *) shift;; esac; done
    awk -v b="\$head" '\$2==b {print \$1" "\$3" "\$4}' "\$STATE" | sort -rn ;;
  "pr create")
    head=""; title=""; body=""
    while [[ \$# -gt 0 ]]; do case "\$1" in --head) head="\$2"; shift 2;; --title) title="\$2"; shift 2;; --body) body="\$2"; shift 2;; --base) shift 2;; *) shift;; esac; done
    git -C "\$ORIGIN" rev-parse --verify --quiet "refs/heads/\$head" >/dev/null || { echo "gh: branch \$head not on origin" >&2; exit 1; }
    n=\$(( \$(wc -l < "\$STATE") + 1 ))
    printf '%s %s OPEN %s %s\n' "\$n" "\$head" "\$(git -C "\$ORIGIN" rev-parse "refs/heads/\$head")" "\$title" >> "\$STATE"
    printf '%s\n' "\$body" > "$TEST_DIR/pr-body-\$n"
    # Another change lands on main while this PR is open: the flag file is consumed.
    if [[ -f "$TEST_DIR/move-main-on-create" ]]; then rm -f "$TEST_DIR/move-main-on-create"; move_main other; fi
    echo "https://forge.test/pr/\$n" ;;
  "pr review")
    n="\$1"; body=""
    while [[ \$# -gt 0 ]]; do case "\$1" in --body) body="\$2"; shift 2;; *) shift;; esac; done
    printf '%s\n' "\$body" >> "$TEST_DIR/pr-review-\$n" ;;
  "pr view")
    if [[ " \$* " == *" mergeStateStatus "* ]]; then
        states="$TEST_DIR/merge-states"
        [[ -s "\$states" ]] || exit 0
        head -1 "\$states"
        (( \$(wc -l < "\$states") < 2 )) || { tail -n +2 "\$states" > "\$states.new"; mv "\$states.new" "\$states"; }
        exit 0
    fi
    [[ ! -f "$TEST_DIR/pr-review-\$1" ]] || cat "$TEST_DIR/pr-review-\$1" ;;
  "api -X")
    # A PR edit: the body (and the title, when given) replaced.
    if [[ "\$1" == PATCH ]]; then
        [[ ! -f "$TEST_DIR/refuse-edit" ]] || { echo "gh: HTTP 502" >&2; exit 1; }
        n="\${2##*/}"; shift 2
        while [[ \$# -gt 0 ]]; do case "\$2" in
            body=*) printf '%s\n' "\${2#body=}" > "$TEST_DIR/pr-body-\$n" ;;
            title=*) awk -v n="\$n" -v t="\${2#title=}" '\$1==n { print \$1, \$2, \$3, \$4, t; next } { print }' "\$STATE" > "\$STATE.t" && mv "\$STATE.t" "\$STATE" ;;
        esac; shift 2; done
        exit 0
    fi
    # A commit status: the rest of the call, one line per post.
    printf '%s\n' "\$*" >> "$TEST_DIR/statuses" ;;
  "pr merge")
    n="\$1"; line="\$(awk -v n="\$n" '\$1==n' "\$STATE")"
    [[ -n "\$line" ]] || { echo "gh: no PR \$n" >&2; exit 1; }
    refuse="$TEST_DIR/refuse-merges"
    if [[ -s "\$refuse" ]] && (( \$(cat "\$refuse") > 0 )); then
        echo \$(( \$(cat "\$refuse") - 1 )) > "\$refuse"
        echo "X Pull request #\$n is not mergeable: the base branch policy prohibits the merge." >&2; exit 1
    fi
    head="\$(echo "\$line" | awk '{print \$2}')"; title="\$(echo "\$line" | cut -d' ' -f5-)"
    rm -rf "\$SCRATCH"; git clone -q "\$ORIGIN" "\$SCRATCH"
    git -C "\$SCRATCH" config user.email gh@t.test; git -C "\$SCRATCH" config user.name gh
    git -C "\$SCRATCH" checkout -q main
    if ! git -C "\$SCRATCH" merge --squash "origin/\$head" >/dev/null 2>&1; then
        echo "X Pull request #\$n is not mergeable: the merge commit cannot be cleanly created." >&2; exit 1
    fi
    git -C "\$SCRATCH" commit -q -m "\$title (#\$n)" && git -C "\$SCRATCH" push -q origin main
    # The PR's head is the branch's head as merged, as on the forge.
    oid="\$(git -C "\$ORIGIN" rev-parse "refs/heads/\$head")"
    sed -i.bak "s/^\$n \$head OPEN [0-9a-f]*/\$n \$head MERGED \$oid/" "\$STATE" ;;
  *) echo "fake gh: unsupported: \$sub \$*" >&2; exit 1 ;;
esac
EOF
    chmod +x "$FAKE_BIN/gh"
}

# stub_sleep — a `sleep` on the fake PATH that records its argument and returns at once.
stub_sleep() {
    printf '#!/usr/bin/env bash\necho "sleep $1" >> "%s"\n' "$REC" > "$FAKE_BIN/sleep"
    chmod +x "$FAKE_BIN/sleep"
}

# add_worktree <branch> — a worktree off main, path printed.
add_worktree() {
    local path="$TEST_DIR/wt-$1"
    git -C "$MAIN" worktree add -q -b "$1" "$path" main
    git_id "$path"
    echo "$path"
}

# commit_in <worktree> <file> <content> <message>
commit_in() {
    mkdir -p "$(dirname "$1/$2")"; printf '%s\n' "$3" > "$1/$2"
    git -C "$1" add -A; git -C "$1" commit -q -m "$4"
}

# run_land <worktree> [args…] — run land.sh from inside the worktree with the fake gh,
# carrying a default PR description (a file outside the worktree); a test's own
# --context, later on the line, replaces it. run_land_bare passes none.
run_land() {
    local wt="$1"; shift
    [[ -f "$TEST_DIR/default-context.md" ]] \
        || printf 'Default TL;DR: what changed and why.\n\n## What changed\n\nThe default change.\n' > "$TEST_DIR/default-context.md"
    (cd "$wt" && PATH="$FAKE_BIN:$PATH" scripts/land.sh --context "$TEST_DIR/default-context.md" "$@")
}
run_land_bare() {
    local wt="$1"; shift
    (cd "$wt" && PATH="$FAKE_BIN:$PATH" scripts/land.sh "$@")
}

# sweep [env…] — run --sweep from the main checkout with the fake gh.
sweep() { (cd "$MAIN" && PATH="$FAKE_BIN:$PATH" env "$@" scripts/land.sh --sweep); }

# write_run <worktree> <run name> <tree> [jq filter] — record a behavioral run under the
# worktree's tmp/test-runs, as the behavior suite does: by default one that qualifies
# (every case met, an agent-driven case from the suite's cases/ passed, so it covers the
# root specs; claude, no scope wired). The filter edits it into the variant a test needs.
write_run() {
    local dir="$1/tmp/test-runs/$2"; mkdir -p "$dir"
    jq -n --arg tree "$3" '{
        cases: [{name: "claude/some-case", verdict: "PASS", passes: 1, errors: 0, total: 1, threshold: "all", profile: "action",
                 dir: "skills/exobrain-tests/behavior/cases/some-case",
                 covers: ["AGENTS.md", "AGENTS.*.md", "CLAUDE.md", "CLAUDE.*.md", "CODEX.md", "CODEX.*.md"]}],
        all_met: true, tree: $tree, source: "head", agents: ["claude"], scopes: [], harness_error: false
    } | '"${4:-.}" > "$dir/summary.json"
}

head_tree() { git -C "$1" rev-parse 'HEAD^{tree}'; }

# working_tree <worktree> — the tree `behavior/run.sh --working-tree` records: the
# working state staged into a fresh index.
working_tree() {
    local idx; idx="$(mktemp)"; rm -f "$idx"
    GIT_INDEX_FILE="$idx" git -C "$1" add -A && GIT_INDEX_FILE="$idx" git -C "$1" write-tree
    rm -f "$idx"
}

# age_files <days> <path…> — backdate mtimes.
age_files() {
    local d="$1"; shift
    touch -t "$(date -v-"${d}"d +%Y%m%d%H%M 2>/dev/null || date -d "$d days ago" +%Y%m%d%H%M)" "$@"
}

# wait_for_log <file> <text> — a detached land finishes on its own time.
wait_for_log() {
    local i
    for i in $(seq 1 100); do
        grep -q "$2" "$1" 2>/dev/null && return 0
        python3 -c 'import time; time.sleep(0.1)'
    done
    echo "timed out waiting for '$2' in $1:"; cat "$1" 2>/dev/null; return 1
}

origin_log()  { git -C "$ORIGIN" log --format=%s main; }
main_log()    { git -C "$MAIN" log --format=%s main; }
origin_has_branch() { git -C "$ORIGIN" rev-parse --verify --quiet "refs/heads/$1" >/dev/null; }
claim_of() { echo "$MAIN/.git/worktrees/wt-$1/land-requested"; }

# ---------------------------------------------------------------------------
# Tests — landing one worktree
# ---------------------------------------------------------------------------

test_lands_committed_branch() {
    setup_repo
    local wt; wt="$(add_worktree feat-a)"
    commit_in "$wt" knowledge/plain/note.md "a fact" "Record a plain fact"
    local head; head="$(git -C "$wt" rev-parse HEAD)"
    local out; out="$(run_land "$wt")" || { echo "$out"; return 1; }
    assert_contains "$out" "landed feat-a as PR 1" || return 1
    assert_contains "$(cat "$REC")" "healthcheck --connection" "the connection was checked" || return 1
    assert_contains "$(cat "$TEST_DIR/statuses")" "POST repos/" "a status was posted" || return 1
    assert_contains "$(cat "$TEST_DIR/statuses")" "/statuses/$head -f state=success -f context=exobrain/land" "on the head commit, under the land's context" || return 1
    # The status goes on before the merge: a forge requiring it refuses the merge without it.
    [[ "$(grep -n 'gh api' "$REC" | tail -1 | cut -d: -f1)" -lt "$(grep -n 'gh pr merge' "$REC" | cut -d: -f1)" ]] || { echo "status posted after the merge"; return 1; }
    assert_eq "Record a plain fact (#1)" "$(origin_log | head -1)" "origin main" || return 1
    assert_eq "$(origin_log | head -1)" "$(main_log | head -1)" "main pulled" || return 1
    assert_no_file "$wt" "worktree removed" || return 1
    git -C "$MAIN" rev-parse --verify --quiet refs/heads/feat-a >/dev/null && { echo "local branch survived"; return 1; }
    origin_has_branch feat-a && { echo "remote branch survived"; return 1; }
    assert_contains "$(cat "$REC")" "validate" "validator ran" || return 1
    assert_contains "$(cat "$REC")" "review origin/main --required" "authoring review ran against the land's base, failing closed" || return 1
    assert_not_contains "$(cat "$REC")" "unit" "no machinery, no unit suite" || return 1
    assert_no_file "$MAIN/.git/exobrain-land.lock" "lock released"
}

# A branch name reused after its PR merged: the forge still lists that PR under the
# name, and reading it as this change's would skip the push and merge, then remove
# the worktree with the change still unlanded.
test_merged_pr_of_an_earlier_branch_of_the_same_name_is_not_this_one() {
    setup_repo
    local wt; wt="$(add_worktree feat-again)"
    printf '1 feat-again MERGED 0000000000000000000000000000000000000000 An earlier change\n' > "$TEST_DIR/prs"
    commit_in "$wt" knowledge/plain/x.md "x" "Add x again"
    local out; out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "already merged" || return 1
    assert_eq "Add x again (#2)" "$(origin_log | head -1)" "a new PR carried the change" || return 1
    assert_no_file "$wt" "worktree removed after a real land"
}

test_commits_dirty_work_with_message() {
    setup_repo
    local wt; wt="$(add_worktree feat-b)"
    printf 'x\n' > "$wt/knowledge/plain/x.md"
    run_land "$wt" -m "Add x to plain" >/dev/null || return 1
    assert_eq "Add x to plain (#1)" "$(origin_log | head -1)"
}

test_dirty_work_without_message_is_usage_error() {
    setup_repo
    local wt; wt="$(add_worktree feat-c)"
    printf 'x\n' > "$wt/knowledge/plain/x.md"
    local out; out="$(run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 2 "$rc" "exit code" || return 1
    assert_contains "$out" "pass -m" || return 1
    origin_has_branch feat-c && { echo "pushed despite usage error"; return 1; }
    assert_file "$wt" "worktree kept"
}

test_refuses_default_branch_and_main_checkout() {
    setup_repo
    printf 'x\n' > "$MAIN/knowledge/plain/x.md"
    local out; out="$(cd "$MAIN" && PATH="$FAKE_BIN:$PATH" scripts/land.sh -m "Oops" 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "default branch" || return 1
    assert_eq "Seed" "$(origin_log | head -1)" "origin untouched"
}

test_nothing_to_land_is_a_noop() {
    setup_repo
    local wt; wt="$(add_worktree feat-d)"
    local out; out="$(run_land "$wt")" || return 1
    assert_contains "$out" "nothing to land" || return 1
    assert_file "$wt" "worktree kept" || return 1
    assert_not_contains "$(cat "$REC")" "gh" "no forge calls"
}

test_machinery_gate_blocks_until_verified() {
    setup_repo
    local wt; wt="$(add_worktree feat-e)"
    commit_in "$wt" scripts/new-tool.sh "#!/bin/sh" "Add a tool"
    local out; out="$(run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 3 "$rc" "exit code" || return 1
    assert_contains "$out" "scripts/new-tool.sh" || return 1
    assert_contains "$out" "--machinery-verified" "failure message names the flag" || return 1
    assert_contains "$out" "step 3" "points at the skill step" || return 1
    assert_contains "$out" "runs the unit suite" "says the script runs the unit suite itself" || return 1
    assert_not_contains "$(cat "$REC")" "unit" "refusal is cheap: no unit suite before the flag" || return 1
    origin_has_branch feat-e && { echo "pushed despite gate"; return 1; }
    assert_no_file "$(claim_of feat-e)" "not claimed for the sweep" || return 1
    run_land "$wt" --machinery-verified >/dev/null || return 1
    assert_eq 1 "$(grep -c '^unit$' "$REC")" "unit suite ran once with the flag" || return 1
    assert_contains "$(cat "$REC")" "unit-args --affected" "only the harnesses the change reaches" || return 1
    assert_eq "Add a tool (#1)" "$(origin_log | head -1)"
}

test_machinery_unit_suite_failure_stops_before_push() {
    setup_repo
    local wt; wt="$(add_worktree feat-e2)"
    commit_in "$wt" scripts/tool.sh "#!/bin/sh" "Add a tool"
    local out; out="$(FAKE_UNIT_EXIT=1 run_land "$wt" --machinery-verified 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "unit suite failed" || return 1
    origin_has_branch feat-e2 && { echo "pushed despite unit failure"; return 1; }
    local order; order="$(grep -nE '^(validate|review|unit)' "$REC" | cut -d: -f2 | tr '\n' ' ')"
    [[ "$order" == validate*review*unit* ]] || { echo "the cheap gates run before the suite, got: $order"; return 1; }
    assert_file "$wt" "worktree kept"
}

# A review finding stops the land before the unit suite runs.
test_machinery_review_finding_stops_before_unit_suite() {
    setup_repo
    local wt; wt="$(add_worktree feat-e3)"
    commit_in "$wt" scripts/tool.sh "#!/bin/sh" "Add a tool"
    local out; out="$(FAKE_REVIEW_EXIT=1 run_land "$wt" --machinery-verified 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "authoring review flagged" || return 1
    assert_not_contains "$(cat "$REC")" "unit" "no unit suite before a clean review" || return 1
    origin_has_branch feat-e3 && { echo "pushed despite the finding"; return 1; }
    assert_file "$wt" "worktree kept"
}

test_person_scope_docs_are_not_gated() {
    setup_repo
    local wt; wt="$(add_worktree feat-f)"
    commit_in "$wt" people/p/tools/t.md "# t" "Add a person tool doc"
    run_land "$wt" >/dev/null || return 1
    assert_not_contains "$(cat "$REC")" "unit" "no unit suite for a person-scope doc" || return 1
    assert_eq "Add a person tool doc (#1)" "$(origin_log | head -1)"
}

test_spec_change_needs_a_covering_run() {
    setup_repo
    local wt; wt="$(add_worktree feat-spec)"
    commit_in "$wt" AGENTS.md "# Exobrain, reworded" "Reword the root spec"
    local out; out="$(run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 3 "$rc" "exit code" || return 1
    assert_contains "$out" "AGENTS.md — needs a passing run since its last edit" || return 1
    assert_contains "$out" "behavior/run.sh --working-tree" "names the command" || return 1
    assert_not_contains "$out" "--machinery-verified" "a spec gap offers no flag" || return 1
    out="$(run_land "$wt" --machinery-verified 2>&1)"; rc=$?
    assert_eq 3 "$rc" "the author's word does not clear a spec" || return 1
    origin_has_branch feat-spec && { echo "pushed despite the gate"; return 1; }
    assert_not_contains "$(cat "$REC")" "unit" "no unit suite for a spec-only change" || return 1
    write_run "$wt" 20260101-000000 "$(head_tree "$wt")"
    out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_eq "Reword the root spec (#1)" "$(origin_log | head -1)" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "## 🧪 Behavioral verification" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "| ✅ | Behavioral run | the runs that cover the change are below |" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "| ✅ | 20260101-000000 | claude | global | claude/some-case | 1/1 |"
}

test_a_run_before_a_later_spec_edit_does_not_count() {
    setup_repo
    local wt; wt="$(add_worktree feat-late)"
    commit_in "$wt" AGENTS.md "# Exobrain v2" "Reword the root spec"
    write_run "$wt" r1 "$(head_tree "$wt")"
    commit_in "$wt" AGENTS.md "# Exobrain v3" "Reword it again"
    run_land "$wt" >/dev/null 2>&1; local rc=$?
    assert_eq 3 "$rc" "the run tested an older spec" || return 1
    commit_in "$wt" workspaces/2026/01/01-tracked/x.md "x" "Record a fact"
    write_run "$wt" r2 "$(git -C "$wt" rev-parse 'HEAD~1^{tree}')"
    run_land "$wt" >/dev/null || { echo "a later non-spec edit voided the run"; return 1; }
    assert_eq "Reword the root spec (#1)" "$(origin_log | head -1)"
}

test_runs_that_do_not_count() {
    setup_repo
    local wt tree f; wt="$(add_worktree feat-weak)"
    commit_in "$wt" AGENTS.md "# Exobrain v2" "Reword the root spec"
    tree="$(head_tree "$wt")"
    for f in '.all_met = false' '.harness_error = true' 'del(.tree)' 'del(.harness_error)' \
             '.cases[0].name = "claude/smoke"' '.cases[0].profile = "static"' \
             '.cases[0].verdict = "INFO"' '.tree = "0000000000000000000000000000000000000000"'; do
        rm -rf "$wt/tmp/test-runs"; write_run "$wt" r "$tree" "$f"
        run_land "$wt" >/dev/null 2>&1
        assert_eq 3 "$?" "a run with $f does not count" || return 1
    done
    origin_has_branch feat-weak && { echo "pushed on a run that does not count"; return 1; }
    return 0
}

# person_case — a jq filter: the run's case sits beside the person scope's always skill.
person_case='.cases[0].dir = "people/p/skills/s/tests/behavior/c" | .cases[0].covers = ["people/p/skills/s/SKILL.md"]'

test_person_scope_spec_needs_its_scope_wired() {
    setup_repo
    local wt; wt="$(add_worktree feat-pspec)"
    commit_in "$wt" people/p/skills/s/SKILL.md "# s, reworded" "Reword a person skill"
    write_run "$wt" guest "$(head_tree "$wt")" "$person_case"
    local out; out="$(run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 3 "$rc" "an unwired run never loaded the skill" || return 1
    assert_contains "$out" "people/p/skills/s/SKILL.md — needs a passing run since its last edit, wired to people/p" || return 1
    write_run "$wt" wired "$(head_tree "$wt")" "$person_case"' | .scopes = ["people/p/hosts/h"]'
    run_land "$wt" >/dev/null || { echo "a run wired below the scope loads it"; return 1; }
    assert_eq "Reword a person skill (#1)" "$(origin_log | head -1)"
}

test_a_sibling_scope_does_not_cover() {
    setup_repo
    local wt; wt="$(add_worktree feat-sib)"
    commit_in "$wt" people/p/AGENTS.md "# p, reworded" "Reword a person spec"
    write_run "$wt" r "$(head_tree "$wt")" '.scopes = ["people/pq"]'
    run_land "$wt" >/dev/null 2>&1
    assert_eq 3 "$?" "people/pq is not in people/p's chain"
}

test_sidecar_needs_its_agent() {
    setup_repo
    local wt; wt="$(add_worktree feat-codex)"
    commit_in "$wt" CODEX.md "# Codex notes" "Add a Codex sidecar"
    write_run "$wt" claude-only "$(head_tree "$wt")"
    local out; out="$(run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 3 "$rc" "claude never loads CODEX.md" || return 1
    assert_contains "$out" "CODEX.md — needs a passing run since its last edit with codex" || return 1
    write_run "$wt" both "$(head_tree "$wt")" '.agents = ["claude", "codex"]'
    run_land "$wt" >/dev/null || return 1
    assert_eq "Add a Codex sidecar (#1)" "$(origin_log | head -1)"
}

test_openclaw_sidecar_needs_the_flag() {
    setup_repo
    local wt; wt="$(add_worktree feat-oc)"
    commit_in "$wt" people/p/OPENCLAW.md "# OpenClaw notes" "Add an OpenClaw sidecar"
    local out; out="$(run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 3 "$rc" "exit code" || return 1
    assert_contains "$out" "people/p/OPENCLAW.md" || return 1
    assert_contains "$out" "--machinery-verified" || return 1
    run_land "$wt" --machinery-verified >/dev/null || return 1
    assert_eq "Add an OpenClaw sidecar (#1)" "$(origin_log | head -1)"
}

test_uncommitted_spec_matches_a_working_tree_run() {
    setup_repo
    local wt; wt="$(add_worktree feat-dirty-spec)"
    printf '# Exobrain, uncommitted\n' > "$wt/AGENTS.md"
    write_run "$wt" r "$(working_tree "$wt")" '.source = "working-tree"'
    run_land "$wt" -m "Reword the root spec" >/dev/null || return 1
    assert_eq "Reword the root spec (#1)" "$(origin_log | head -1)" || return 1
    assert_eq "" "$(git -C "$MAIN" status --porcelain)" "the staging area was never touched"
}

test_timeline_row_for_tracked_workspace_only() {
    setup_repo
    local wt; wt="$(add_worktree feat-g)"
    commit_in "$wt" workspaces/2026/01/01-tracked/fact.md "f" "Record a tracked fact"
    commit_in "$wt" knowledge/flagged/fact.md "f" "Record a plain fact"
    run_land "$wt" --timeline "Two facts recorded" >/dev/null || return 1
    git -C "$MAIN" pull -q --ff-only
    local tl="$MAIN/workspaces/2026/01/01-tracked/TIMELINE.md"
    assert_file "$tl" || return 1
    assert_contains "$(cat "$tl")" "| Date | Author | Summary |" "header" || return 1
    assert_contains "$(cat "$tl")" "| $(date +%F) | tester-person | Two facts recorded |" "row" || return 1
    assert_eq 1 "$(grep -c "Two facts recorded" "$tl")" "one row" || return 1
    assert_no_file "$MAIN/knowledge/flagged/TIMELINE.md" "a domain has no timeline, even with the flag in its README"
}

# A merge of trunk into the branch (a conflict resolved before the land) is not the
# change: the timeline row and the PR title take the newest non-merge commit's subject.
test_timeline_and_title_skip_a_merge_commit() {
    setup_repo
    local wt; wt="$(add_worktree feat-m)"
    commit_in "$wt" workspaces/2026/01/01-tracked/fact.md "f" "Record a tracked fact"
    commit_in "$MAIN" knowledge/plain/other.md "o" "Record a plain fact"
    git -C "$MAIN" push -q origin main
    git -C "$wt" merge -q --no-edit main
    assert_contains "$(git -C "$wt" log -1 --format=%s)" "Merge branch" "the branch tip is a merge commit" || return 1
    local out; out="$(run_land "$wt")" || { echo "$out"; return 1; }
    git -C "$MAIN" pull -q --ff-only
    assert_contains "$(cat "$MAIN/workspaces/2026/01/01-tracked/TIMELINE.md")" "| tester-person | Record a tracked fact |" "the row names the change" || return 1
    assert_not_contains "$(cat "$MAIN/workspaces/2026/01/01-tracked/TIMELINE.md")" "Merge branch" || return 1
    assert_contains "$(cat "$TEST_DIR/prs")" "Record a tracked fact" "so does the PR title" || return 1
    assert_not_contains "$(cat "$TEST_DIR/prs")" "Merge branch"
}

# A commit message with a body, or a "|" in it, still gives one well-formed row, in a new
# TIMELINE.md and in one that is there.
test_timeline_row_is_one_line() {
    setup_repo
    local wt tl="$MAIN/workspaces/2026/01/01-tracked/TIMELINE.md" n; 
    for n in 1 2; do
        wt="$(add_worktree feat-body-$n)"
        printf 'f%s\n' "$n" > "$wt/workspaces/2026/01/01-tracked/fact$n.md"
        EXOBRAIN_AUTHOR=alex run_land "$wt" -m "Record a|b $n"$'\n\n'"The body, at length." >/dev/null || return 1
        git -C "$MAIN" pull -q --ff-only
        assert_contains "$(cat "$tl")" "| alex | Record a\\|b $n |" "row $n" || return 1
    done
    ! grep -q 'The body' "$tl" || { cat "$tl"; echo "the body is in the table"; return 1; }
    assert_eq 2 "$(grep -c '^| 20' "$tl")" "two rows" || return 1
    ! grep -vE '^(# Timeline||\|.*\|)$' "$tl" || { echo "a line outside the table"; return 1; }
}
test_timeline_summary_defaults_to_commit_subject() {
    setup_repo
    local wt; wt="$(add_worktree feat-h)"
    printf 'f\n' > "$wt/workspaces/2026/01/01-tracked/fact.md"
    EXOBRAIN_AUTHOR=alex run_land "$wt" -m "Record via message" >/dev/null || return 1
    git -C "$MAIN" pull -q --ff-only
    assert_contains "$(cat "$MAIN/workspaces/2026/01/01-tracked/TIMELINE.md")" "| alex | Record via message |"
}

test_review_failure_stops_before_push() {
    setup_repo
    local wt; wt="$(add_worktree feat-i)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out; out="$(FAKE_REVIEW_EXIT=1 run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "authoring review" || return 1
    origin_has_branch feat-i && { echo "pushed despite review failure"; return 1; }
    assert_eq "Change x" "$(git -C "$wt" log -1 --format=%s)" "commit kept locally"
}

test_validation_failure_stops_before_push() {
    setup_repo
    local wt; wt="$(add_worktree feat-j)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    FAKE_VALIDATE_EXIT=1 run_land "$wt" >/dev/null 2>&1 && { echo "expected failure"; return 1; }
    origin_has_branch feat-j && { echo "pushed despite validation failure"; return 1; }
    assert_not_contains "$(cat "$REC")" "review" "review not reached"
}

test_unconnected_checkout_stops_before_any_gate() {
    setup_repo
    local wt; wt="$(add_worktree feat-conn)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out; out="$(FAKE_CONNECTION_EXIT=1 run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "claude: not connected" "the healthcheck's problem is shown" || return 1
    assert_contains "$out" "no soundly connected agent" || return 1
    assert_not_contains "$(cat "$REC")" "validate" "no gate reached" || return 1
    origin_has_branch feat-conn && { echo "pushed from an unconnected checkout"; return 1; }
    return 0
}

test_review_that_did_not_answer_stops_the_land() {
    setup_repo
    local wt; wt="$(add_worktree feat-noreview)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out rc
    out="$(FAKE_REVIEW_EXIT=3 run_land "$wt" 2>&1)"; rc=$?
    assert_eq 1 "$rc" "no engine: exit code" || return 1
    assert_contains "$out" "the authoring review did not run" || return 1
    out="$(EXOBRAIN_SKIP_AUTHORING_REVIEW=1 run_land "$wt" 2>&1)"; rc=$?
    assert_eq 1 "$rc" "skipped review: exit code" || return 1
    assert_contains "$out" "EXOBRAIN_SKIP_AUTHORING_REVIEW=1" || return 1
    origin_has_branch feat-noreview && { echo "pushed without a review"; return 1; }
    assert_not_contains "$(cat "$REC")" "gh api" "no status posted"
}

# stub_conflicts — give the seed a scripts/domain-conflicts.py that records its
# arguments and answers as FAKE_CONFLICTS_EXIT says. Call before add_worktree.
stub_conflicts() {
    cat > "$MAIN/scripts/domain-conflicts.py" <<EOF
#!/usr/bin/env bash
echo "conflicts \$*" >> "$REC"
case "\${FAKE_CONFLICTS_EXIT:-0}" in
    0) echo "domain-conflicts: \${FAKE_CONFLICTS_SAYS:-no conflict found: 1 pages read against every domain (2 calls)}" ;;
    1) echo "domain-conflicts: 1 conflict between what this change adds and what the pages say"
       echo "1. [0123456789abcdef] plain"; echo "   Which name is current?" ;;
    3) echo "domain-conflicts: the read did not answer in full: a call was lost" ;;
    5) echo "domain-conflicts: nothing was read: this machine has no agent CLI the read calls" ;;
esac
exit "\${FAKE_CONFLICTS_EXIT:-0}"
EOF
    chmod +x "$MAIN/scripts/domain-conflicts.py"
    git -C "$MAIN" add -A; git -C "$MAIN" commit -q -m "Add the conflict gate"; git -C "$MAIN" push -q origin main
}

test_a_domain_conflict_stops_the_land_until_settled() {
    setup_repo; stub_conflicts
    local wt; wt="$(add_worktree feat-conflict)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out rc
    out="$(FAKE_CONFLICTS_EXIT=1 run_land "$wt" 2>&1)"; rc=$?
    assert_eq 1 "$rc" "a conflict: exit code" || return 1
    assert_contains "$out" "Which name is current?" "the question is printed" || return 1
    assert_contains "$out" "settle each conflict in the pages" || return 1
    origin_has_branch feat-conflict && { echo "pushed despite a conflict"; return 1; }
    # the read comes after the authoring review and is given the base and the worktree
    [[ "$(grep -n '^review' "$REC" | head -1 | cut -d: -f1)" -lt "$(grep -n '^conflicts' "$REC" | head -1 | cut -d: -f1)" ]] \
        || { echo "the conflict read ran before the authoring review"; return 1; }
    assert_contains "$(grep '^conflicts' "$REC" | head -1)" "conflicts origin/main --root " || return 1
    assert_contains "$(grep '^conflicts' "$REC" | head -1)" "/wt-feat-conflict" || return 1
    # unattended, the same conflict stops the land too
    out="$(FAKE_CONFLICTS_EXIT=1 EXOBRAIN_LAND_DETACHED=1 run_land "$wt" 2>&1)"; rc=$?
    assert_eq 1 "$rc" "a conflict, unattended: exit code" || return 1
    origin_has_branch feat-conflict && { echo "an unattended land pushed despite a conflict"; return 1; }
    # settled by word: the flag reaches the read, and the reason lands in the PR body
    run_land "$wt" --conflict-settled "0123456789abcdef: a past value kept as history" >/dev/null \
        || { echo "a settled finding should land"; return 1; }
    assert_contains "$(grep '^conflicts' "$REC" | tail -1)" "--settled 0123456789abcdef: a past value kept as history" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "0123456789abcdef: a past value kept as history" "the reason is in the PR body" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "| ✅ | Domain conflicts |" || return 1
}

test_a_settled_conflict_is_kept_by_the_claim() {
    setup_repo; stub_conflicts
    local wt; wt="$(add_worktree feat-claim)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    FAKE_VALIDATE_EXIT=1 run_land "$wt" --conflict-settled "0123456789abcdef: a reading error" >/dev/null 2>&1 \
        && { echo "the validator should have stopped the first land"; return 1; }
    run_land "$wt" >/dev/null || { echo "the resumed land should pass"; return 1; }
    assert_contains "$(grep '^conflicts' "$REC" | tail -1)" "--settled 0123456789abcdef: a reading error" "the resumed land repeats the flag" || return 1
}

# The sweep lands each worktree on its own claim: one worktree's settled finding
# never reaches the read of the next.
test_sweep_keeps_a_settled_conflict_to_its_own_worktree() {
    setup_repo; stub_conflicts
    local wt1 wt2; wt1="$(add_worktree feat-s1)"; wt2="$(add_worktree feat-s2)"
    commit_in "$wt1" knowledge/plain/x.md "x" "Change x"
    commit_in "$wt2" knowledge/plain/y.md "y" "Change y"
    FAKE_VALIDATE_EXIT=1 run_land "$wt1" --conflict-settled "0123456789abcdef: a reading error" >/dev/null 2>&1 \
        && { echo "the validator should have stopped the first land"; return 1; }
    FAKE_VALIDATE_EXIT=1 run_land "$wt2" >/dev/null 2>&1 && { echo "the validator should have stopped the second land"; return 1; }
    : > "$REC"
    sweep EXOBRAIN_LAND_QUIET_MINUTES=0 >/dev/null 2>&1 || { echo "the sweep should land both"; return 1; }
    assert_eq 1 "$(grep '^conflicts' "$REC" | grep -c -- '--settled')" "one read was told of the settled finding" || return 1
    assert_contains "$(grep '^conflicts' "$REC" | grep -- '--settled')" "/wt-feat-s1" "the read of the worktree that settled it"
}

test_a_conflict_read_that_did_not_answer_stops_the_land() {
    setup_repo; stub_conflicts
    local wt; wt="$(add_worktree feat-noread)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out rc
    out="$(FAKE_CONFLICTS_EXIT=3 run_land "$wt" 2>&1)"; rc=$?
    assert_eq 1 "$rc" "a read that did not answer: exit code" || return 1
    assert_contains "$out" "the domain conflict read did not answer" || return 1
    origin_has_branch feat-noread && { echo "pushed without the read"; return 1; }
    out="$(FAKE_CONFLICTS_EXIT=4 run_land "$wt" 2>&1)"; rc=$?
    assert_eq 1 "$rc" "a read that could not start: exit code" || return 1
    assert_contains "$out" "could not start" || return 1
}

test_a_machine_with_no_reader_lands_and_says_so() {
    setup_repo; stub_conflicts
    local wt; wt="$(add_worktree feat-nocli)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out
    out="$(FAKE_CONFLICTS_EXIT=5 run_land "$wt" 2>&1)" || { echo "$out"; echo "no agent CLI should not stop the land"; return 1; }
    assert_contains "$out" "lands without the conflict read" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "| ➖ | Domain conflicts | not run" || return 1
    # nothing of a domain changed: the row says the read was not required
    local wt2; wt2="$(add_worktree feat-nodomain)"
    commit_in "$wt2" notes.md "x" "Add a note"
    FAKE_CONFLICTS_SAYS="nothing to read: the change adds or changes no page under knowledge/" run_land "$wt2" >/dev/null || { echo "a land with no domain page should pass"; return 1; }
    assert_contains "$(cat "$TEST_DIR/pr-body-2")" "| ➖ | Domain conflicts | not required" || return 1
    # a checkout without the script lands, and says so
    git -C "$MAIN" pull -q; git -C "$MAIN" rm -q scripts/domain-conflicts.py; git -C "$MAIN" commit -q -m "Drop the gate"; git -C "$MAIN" push -q origin main
    local wt3; wt3="$(add_worktree feat-nogate)"
    commit_in "$wt3" knowledge/plain/y.md "y" "Change y"
    run_land "$wt3" >/dev/null || { echo "a checkout without the gate should land"; return 1; }
    assert_contains "$(cat "$TEST_DIR/pr-body-3")" "| ➖ | Domain conflicts | not run — this checkout has no" || return 1
}

test_resumes_after_pr_merged_but_main_not_updated() {
    setup_repo
    local wt; wt="$(add_worktree feat-k)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    # Simulate a run killed after the merge: branch pushed, PR merged on the forge.
    git -C "$wt" push -q -u origin feat-k
    (cd "$wt" && PATH="$FAKE_BIN:$PATH" gh pr create --base main --head feat-k --title "Change x" --body "" >/dev/null)
    (cd "$wt" && PATH="$FAKE_BIN:$PATH" gh pr merge 1 --squash)
    assert_eq "Seed" "$(main_log | head -1)" "main behind" || return 1
    local out; out="$(run_land "$wt")" || { echo "$out"; return 1; }
    assert_contains "$out" "already merged" || return 1
    assert_eq "Change x (#1)" "$(main_log | head -1)" "main updated" || return 1
    assert_no_file "$wt" "worktree removed" || return 1
    origin_has_branch feat-k && { echo "remote branch survived"; return 1; }
    return 0
}

# The same resume on a later day, in a domain with a timeline: no second row, no second PR.
test_a_merged_land_resumed_another_day_opens_no_pr() {
    setup_repo
    local wt out; wt="$(add_worktree feat-day)"
    commit_in "$wt" workspaces/2026/01/01-tracked/x.md "x" "Change x"
    printf '# Timeline\n\n| Date | Author | Summary |\n|------|--------|---------|\n| 2020-01-01 | alex | Change x |\n' > "$wt/workspaces/2026/01/01-tracked/TIMELINE.md"
    git -C "$wt" add -A; git -C "$wt" commit -q -m "Timeline row"
    git -C "$wt" push -q -u origin feat-day
    (cd "$wt" && PATH="$FAKE_BIN:$PATH" gh pr create --base main --head feat-day --title "Change x" --body "" >/dev/null)
    (cd "$wt" && PATH="$FAKE_BIN:$PATH" gh pr merge 1 --squash)
    out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "already merged" || return 1
    assert_eq "Change x (#1)" "$(origin_log | head -1)" "no second PR" || return 1
    assert_eq 1 "$(grep -c 'Change x' "$MAIN/workspaces/2026/01/01-tracked/TIMELINE.md")" "one row"
}

test_pr_title_is_the_first_commit_unless_given() {
    setup_repo
    local wt; wt="$(add_worktree feat-t)"
    commit_in "$wt" knowledge/plain/x.md "x" "Add the feature"
    commit_in "$wt" knowledge/plain/y.md "y" "Fix a typo in it"
    run_land "$wt" >/dev/null || return 1
    assert_eq "Add the feature (#1)" "$(origin_log | head -1)" "first subject titles the PR" || return 1
    wt="$(add_worktree feat-u)"
    commit_in "$wt" knowledge/plain/z.md "z" "Draft"
    run_land "$wt" --title "The real title" >/dev/null || return 1
    assert_eq "The real title (#2)" "$(origin_log | head -1)" "--title wins"
}

test_resumes_after_push_without_pr() {
    setup_repo
    local wt; wt="$(add_worktree feat-l)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    git -C "$wt" push -q -u origin feat-l
    run_land "$wt" >/dev/null || return 1
    assert_eq "Change x (#1)" "$(origin_log | head -1)" || return 1
    assert_eq 1 "$(grep -c "gh pr create" "$REC")" "one PR created"
}

test_non_conflicting_divergence_lands() {
    setup_repo
    local wt; wt="$(add_worktree feat-m)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    # The default branch moves on elsewhere while the branch waits.
    commit_in "$MAIN" knowledge/plain/y.md "y" "Change y"; git -C "$MAIN" push -q origin main
    run_land "$wt" >/dev/null || return 1
    assert_eq "Change x (#1)" "$(origin_log | head -1)" || return 1
    assert_file "$MAIN/knowledge/plain/x.md" || return 1
    assert_file "$MAIN/knowledge/plain/y.md"
}

# The sync before the gates runs in the worktree with hooks off: the post-merge hook
# relinks the agents, which belongs to a pull into the main checkout. A merge refused
# with the branch up to date is tried once more.
test_sync_runs_no_hooks_and_a_refused_merge_is_retried() {
    setup_repo
    local wt; wt="$(add_worktree feat-r)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    commit_in "$MAIN" knowledge/plain/y.md "y" "Change y"; git -C "$MAIN" push -q origin main
    printf '#!/usr/bin/env bash\necho post-merge-hook >> "%s"\n' "$REC" > "$MAIN/.git/hooks/post-merge"
    chmod +x "$MAIN/.git/hooks/post-merge"
    echo 1 > "$TEST_DIR/refuse-merges"
    local out; out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "main has moved: merging origin/main into feat-r before the gates" || return 1
    assert_contains "$out" "merge refused; retrying" "the retry path ran" || return 1
    assert_eq "Change x (#1)" "$(origin_log | head -1)" || return 1
    assert_eq 1 "$(grep 'context=exobrain/land ' "$TEST_DIR/statuses" | sort -u | wc -l | tr -d ' ')" "one head judged and marked" || return 1
    assert_eq 1 "$(grep -c post-merge-hook "$REC")" "only the main checkout's pull ran the hook"
}

# The gates judge what will merge: main moved since the branch forked, so the branch
# takes main in before any gate runs.
test_gates_read_the_branch_synced_with_main() {
    setup_repo
    local wt; wt="$(add_worktree feat-sync)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    commit_in "$MAIN" knowledge/plain/y.md "y" "Change y"; git -C "$MAIN" push -q origin main
    local out sync gate; out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    sync="$(grep -n "before the gates" <<< "$out" | head -1 | cut -d: -f1)"
    gate="$(grep -n "validate-exobrain.sh" <<< "$out" | head -1 | cut -d: -f1)"
    [[ -n "$sync" && -n "$gate" ]] && (( sync < gate )) || { echo "no sync before the first gate"; echo "$out"; return 1; }
    assert_not_contains "$out" "merge refused" || return 1
    assert_file "$MAIN/knowledge/plain/x.md" || return 1
    assert_file "$MAIN/knowledge/plain/y.md"
}

# Another change lands on main after this land's gates and before its merge: the land
# takes it in and runs every gate again.
test_main_moving_during_the_land_gates_again() {
    setup_repo
    local wt; wt="$(add_worktree feat-moved)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    touch "$TEST_DIR/move-main-on-create"
    local out; out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "main moved while this land ran: reading the change again as it will merge" || return 1
    assert_eq 2 "$(grep -c "validate-exobrain.sh" <<< "$out")" "the validator ran on each head" || return 1
    assert_eq 2 "$(grep -c "land: authoring-review.sh" <<< "$out")" "the review ran on each head" || return 1
    assert_contains "$out" "landed feat-moved as PR 1" || return 1
    assert_eq 1 "$(wc -l < "$TEST_DIR/prs" | tr -d ' ')" "one PR for the branch" || return 1
    assert_eq 2 "$(grep 'context=exobrain/land ' "$TEST_DIR/statuses" | sort -u | wc -l | tr -d ' ')" "a status for each head" || return 1
    assert_eq 1 "$(grep -c '| Validator |' "$TEST_DIR/pr-body-1")" "the gates table holds the last pass alone" || return 1
    assert_file "$MAIN/knowledge/plain/x.md" || return 1
    assert_file "$MAIN/knowledge/plain/other.md"
}

# A default branch that moves every time stops the land instead of looping.
test_main_that_keeps_moving_stops_the_land() {
    setup_repo
    local wt; wt="$(add_worktree feat-busy)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    touch "$TEST_DIR/move-main-always"
    local out rc=0; out="$(run_land "$wt" 2>&1)" || rc=$?
    assert_contains "$out" "main kept moving while this land ran (gated again 3 times)" || { echo "$out"; return 1; }
    [[ "$rc" != 0 ]] || { echo "a land that never settled reported success"; return 1; }
    assert_eq "" "$(awk '$3=="MERGED"' "$TEST_DIR/prs")" "nothing merged" || return 1
    assert_file "$wt" "worktree kept"
}

# A forge that requires status checks reports the PR BLOCKED until they pass and
# refuses a merge asked for meanwhile; the land polls until the state clears.
test_waits_for_required_checks_then_merges() {
    setup_repo; stub_sleep
    local wt; wt="$(add_worktree feat-w)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    printf 'UNKNOWN\nBLOCKED\nCLEAN\n' > "$TEST_DIR/merge-states"
    local out; out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "waiting for PR 1's required checks" || return 1
    assert_eq 2 "$(grep -c '^sleep ' "$REC")" "polled until the state cleared" || return 1
    assert_eq "Change x (#1)" "$(origin_log | head -1)"
}

# Still BLOCKED at the cap: a check or a review is outstanding, which syncing the
# branch cannot fix, so the land fails naming it instead of retrying.
test_blocked_past_the_cap_fails_without_syncing() {
    setup_repo; stub_sleep
    local wt; wt="$(add_worktree feat-x)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    echo BLOCKED > "$TEST_DIR/merge-states"; echo 1 > "$TEST_DIR/refuse-merges"
    local out; out="$(EXOBRAIN_LAND_CHECKS_WAIT_SECONDS=30 run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "blocked on a required check or review" || return 1
    assert_not_contains "$out" "merging origin/main" "no branch sync" || return 1
    assert_eq 2 "$(grep -c '^sleep ' "$REC")" "bounded by the cap" || return 1
    assert_eq "Seed" "$(origin_log | head -1)" "nothing merged" || return 1
    assert_file "$(claim_of feat-x)" "still claimed for the sweep"
}

test_conflict_fails_cleanly_and_keeps_the_branch() {
    setup_repo
    local wt; wt="$(add_worktree feat-n)"
    commit_in "$wt" knowledge/plain/same.md "branch version" "Change same"
    commit_in "$MAIN" knowledge/plain/same.md "main version" "Change same on main"; git -C "$MAIN" push -q origin main
    local out; out="$(run_land "$wt" 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "conflict with" || return 1
    assert_file "$wt" "worktree kept" || return 1
    assert_eq "" "$(git -C "$wt" status --porcelain)" "no merge left in progress" || return 1
    assert_eq "Change same on main" "$(origin_log | head -1)" "default branch untouched" || return 1
    assert_file "$(claim_of feat-n)" "still claimed for the sweep"
}

test_no_remote_fast_forwards_locally() {
    setup_repo --no-remote
    local wt; wt="$(add_worktree feat-o)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out; out="$(run_land "$wt")" || { echo "$out"; return 1; }
    assert_contains "$out" "(local)" || return 1
    assert_eq "Change x" "$(main_log | head -1)" || return 1
    assert_no_file "$wt" "worktree removed" || return 1
    assert_not_contains "$(cat "$REC")" "gh" "no forge calls"
}

test_dry_run_changes_nothing() {
    setup_repo
    local wt; wt="$(add_worktree feat-p)"
    commit_in "$wt" workspaces/2026/01/01-tracked/x.md "x" "Change x"
    local out; out="$(run_land "$wt" --dry-run)" || { echo "$out"; return 1; }
    assert_contains "$out" "would: git" || return 1
    assert_no_file "$wt/workspaces/2026/01/01-tracked/TIMELINE.md" || return 1
    assert_file "$wt" "worktree kept" || return 1
    assert_no_file "$(claim_of feat-p)" "no claim in a dry run" || return 1
    origin_has_branch feat-p && { echo "pushed in dry run"; return 1; }
    assert_not_contains "$(cat "$REC")" "gh pr create" "no PR opened" || return 1
    assert_not_contains "$(cat "$REC")" "gh api" "no status posted" || return 1
    assert_not_contains "$(cat "$REC")" "gh pr merge" "no merge"
}

test_option_without_its_value_is_a_usage_error() {
    setup_repo
    local wt; wt="$(add_worktree feat-v)"
    local out; out="$(run_land "$wt" -m 2>&1)"; local rc=$?
    assert_eq 2 "$rc" "exit code" || return 1
    assert_contains "$out" "-m needs a value"
}

test_context_file_lands_in_the_pr_body() {
    setup_repo
    local wt; wt="$(add_worktree feat-w)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    mkdir -p "$wt/tmp"; printf '# Title\n\nChange x so that y reads right.\n\n## Uncertain\n\nUnsure about y.\n' > "$wt/tmp/context.md"
    printf 'tmp/\n' >> "$wt/.git/info/exclude" 2>/dev/null || printf 'tmp/\n' >> "$MAIN/.git/info/exclude"
    run_land "$wt" --context tmp/context.md >/dev/null || return 1
    local body; body="$(cat "$TEST_DIR/pr-body-1")"
    assert_eq "## 📌 TL;DR" "$(head -1 <<< "$body")" "the TL;DR opens the body" || return 1
    assert_eq "Change x so that y reads right." "$(sed -n 3p <<< "$body")" "its text follows, the title dropped" || return 1
    assert_not_contains "$body" "- Change x" "the forge lists the commits, not the body" || return 1
    assert_contains "$body" "## Uncertain"$'\n\n'"Unsure about y." || return 1
    assert_contains "$body" "## 🚦 Gates"$'\n\n'"| | Gate | Result |" || return 1
    assert_contains "$body" "| ✅ | Agent connection | \`scripts/exobrain-healthcheck.sh\` --connection |" || return 1
    assert_contains "$body" "| ➖ | Mount isolation | not run — no mount declared |" || return 1
    assert_contains "$body" "| ✅ | Validator | \`scripts/validate-exobrain.sh\` |" || return 1
    assert_contains "$body" "| ✅ | Authoring review | \`scripts/authoring-review.sh\` |" || return 1
    assert_contains "$body" "| ➖ | Behavioral run | not required — nothing a session reads unprompted changed |" || return 1
    assert_contains "$body" "| ➖ | Unit suite | not run — no shared machinery changed |" || return 1
    # The TL;DR first, then the description's sections, then the gates.
    local lead_at ctx_at gates_at
    lead_at="$(grep -n 'Change x so that' <<< "$body" | head -1 | cut -d: -f1)"
    ctx_at="$(grep -n '^## Uncertain' <<< "$body" | cut -d: -f1)"
    gates_at="$(grep -n '^## 🚦 Gates' <<< "$body" | cut -d: -f1)"
    (( lead_at < ctx_at && ctx_at < gates_at )) || { echo "order: TL;DR $lead_at, sections $ctx_at, gates $gates_at"; return 1; }
}

# open_first <worktree> <branch> — push the branch and open its PR outside the land.
open_first() {
    git -C "$1" push -q -u origin "$2"
    (cd "$1" && PATH="$FAKE_BIN:$PATH" gh pr create --base main --head "$2" --title "Title written first" --body "Written first." >/dev/null)
}

# A PR opened before the land — a draft someone reviewed first — merges with the land's
# description, under the title it had; --title still wins.
test_an_open_pr_gets_the_lands_description() {
    setup_repo
    local wt; wt="$(add_worktree feat-dr)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    open_first "$wt" feat-dr
    local out; out="$(run_land "$wt" --dry-run)" || { echo "$out"; return 1; }
    assert_contains "$out" "| Default TL;DR: what changed and why." "a dry run prints it" || return 1
    assert_eq "Written first." "$(cat "$TEST_DIR/pr-body-1")" "and changes nothing" || return 1
    run_land "$wt" >/dev/null || return 1
    local body; body="$(cat "$TEST_DIR/pr-body-1")"
    assert_eq "## 📌 TL;DR" "$(head -1 <<< "$body")" "the land's description" || return 1
    assert_contains "$body" "## 🚦 Gates" || return 1
    assert_not_contains "$body" "Written first." "the old one is replaced" || return 1
    assert_eq 1 "$(grep -c 'gh pr create' "$REC")" "no second PR" || return 1
    assert_eq "Title written first (#1)" "$(origin_log | head -1)" "its title stands" || return 1
    [[ "$(grep -n 'gh api -X PATCH' "$REC" | cut -d: -f1)" -lt "$(grep -n 'gh pr merge' "$REC" | cut -d: -f1)" ]] || { echo "updated after the merge"; return 1; }
    wt="$(add_worktree feat-dt)"
    commit_in "$wt" knowledge/plain/y.md "y" "Change y"
    open_first "$wt" feat-dt
    run_land "$wt" --title "The real title" >/dev/null || return 1
    assert_eq "The real title (#2)" "$(origin_log | head -1)" "--title wins"
}

test_a_failed_description_update_stops_before_the_merge() {
    setup_repo
    local wt; wt="$(add_worktree feat-df)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    open_first "$wt" feat-df
    touch "$TEST_DIR/refuse-edit"
    local out; out="$(run_land "$wt" 2>&1)" && { echo "landed without its description"; return 1; }
    assert_contains "$out" "updating the description of PR 1 failed" || return 1
    assert_not_contains "$(cat "$REC")" "gh pr merge" "not merged" || return 1
    rm -f "$TEST_DIR/refuse-edit"
    run_land "$wt" >/dev/null || { echo "the re-run did not land"; return 1; }
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "## 🚦 Gates"
}

# The sweep has no description to give, so a PR's own one stays.
test_sweep_without_a_description_keeps_an_open_prs_own() {
    setup_repo
    local wt; wt="$(add_worktree feat-do)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    open_first "$wt" feat-do
    sweep EXOBRAIN_LAND_QUIET_MINUTES=0 >/dev/null 2>&1 || return 1
    assert_eq "Title written first (#1)" "$(origin_log | head -1)" || return 1
    assert_eq "Written first." "$(cat "$TEST_DIR/pr-body-1")"
}

# An author's own "## TL;DR" heading is not doubled, nor taken for a section.
test_authors_tldr_heading_is_not_doubled() {
    setup_repo
    local wt; wt="$(add_worktree feat-tl)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    mkdir -p "$TEST_DIR/ctx"; printf '## TL;DR\n\n**TL;DR:** Plain words.\n\n## What changed\n\nA line.\n' > "$TEST_DIR/ctx/tldr.md"
    run_land "$wt" --context "$TEST_DIR/ctx/tldr.md" >/dev/null || return 1
    local body; body="$(cat "$TEST_DIR/pr-body-1")"
    assert_eq 1 "$(grep -c 'TL;DR' <<< "$body")" "one TL;DR heading, no label" || return 1
    assert_eq "Plain words." "$(sed -n 3p <<< "$body")"
}

# Paths the body names in backticks link to the forge at the PR's head; anything else,
# and fenced code, stays as written. The origin reads as a forge address while git
# still reaches the bare repo underneath it.
test_body_paths_link_to_the_forge() {
    setup_repo
    git -C "$MAIN" remote set-url origin "https://forge.test/o/r.git"
    git -C "$MAIN" config url."$ORIGIN".insteadOf "https://forge.test/o/r.git"
    local wt; wt="$(add_worktree feat-ln)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    mkdir -p "$TEST_DIR/ctx"
    printf 'Plain words.\n\n## 🛠️ What changed\n\n`knowledge/plain/x.md` and `knowledge/plain/`, not `no/such.md`.\n\n```\n`knowledge/plain/x.md`\n```\n' > "$TEST_DIR/ctx/links.md"
    run_land "$wt" --context "$TEST_DIR/ctx/links.md" >/dev/null || return 1
    local body head; body="$(cat "$TEST_DIR/pr-body-1")"
    head="$(awk '$1==1 {print $4}' "$TEST_DIR/prs")"
    assert_contains "$body" "[\`knowledge/plain/x.md\`](https://forge.test/o/r/blob/$head/knowledge/plain/x.md) and [\`knowledge/plain/\`](https://forge.test/o/r/tree/$head/knowledge/plain), not \`no/such.md\`." || return 1
    assert_contains "$body" '```'$'\n''`knowledge/plain/x.md`'$'\n''```' "fenced code stays as written" || return 1
    assert_contains "$body" "| ✅ | Validator | [\`scripts/validate-exobrain.sh\`](https://forge.test/o/r/blob/$head/scripts/validate-exobrain.sh) |" "the gates link too"
}

test_land_without_a_description_is_refused() {
    setup_repo
    local wt; wt="$(add_worktree feat-nc)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out rc i; out="$(run_land_bare "$wt" 2>&1)"; rc=$?
    assert_eq 2 "$rc" "exit code" || return 1
    assert_contains "$out" "no --context file was passed" || return 1
    assert_contains "$out" "a TL;DR of at most 80 words first" || return 1
    assert_no_file "$(claim_of feat-nc)" "nothing claimed" || return 1
    origin_has_branch feat-nc && { echo "pushed without a description"; return 1; }
    # A file with no lead, a long lead, or no section after it is refused too.
    mkdir -p "$TEST_DIR/ctx"
    printf '## What changed\n\nOnly sections.\n' > "$TEST_DIR/ctx/no-lead.md"
    out="$(run_land_bare "$wt" --context "$TEST_DIR/ctx/no-lead.md" 2>&1)"; rc=$?
    assert_eq 2 "$rc" "no lead" || return 1
    assert_contains "$out" "no TL;DR" || return 1
    { for i in $(seq 1 81); do printf 'word '; done; printf '\n\n## What changed\n\nLong.\n'; } > "$TEST_DIR/ctx/long-tldr.md"
    out="$(run_land_bare "$wt" --context "$TEST_DIR/ctx/long-tldr.md" 2>&1)"; rc=$?
    assert_eq 2 "$rc" "a long TL;DR" || return 1
    assert_contains "$out" "the TL;DR runs 81 words, over 80" || return 1
    printf 'Only a TL;DR.\n' > "$TEST_DIR/ctx/no-sections.md"
    out="$(run_land_bare "$wt" --context "$TEST_DIR/ctx/no-sections.md" 2>&1)"; rc=$?
    assert_eq 2 "$rc" "no sections" || return 1
    assert_contains "$out" "no \`## \` section" || return 1
    out="$(run_land_bare "$wt" --context "$TEST_DIR/ctx/absent.md" 2>&1)"; rc=$?
    assert_eq 2 "$rc" "a missing file" || return 1
    assert_contains "$out" "empty or missing" || return 1
    out="$(run_land_bare "$wt" --detach 2>&1)"; rc=$?
    assert_eq 2 "$rc" "a detached land is refused in the foreground" || return 1
    assert_contains "$out" "no --context file was passed"
}

# No remote, no PR: nothing would carry a description, so none is asked for.
test_no_remote_needs_no_description() {
    setup_repo --no-remote
    local wt; wt="$(add_worktree feat-nr)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out; out="$(run_land_bare "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "landed feat-nr onto main (local)"
}

# The claim records the description, so a land the sweep resumes still carries it.
test_sweep_resumes_a_claimed_land_with_its_description() {
    setup_repo
    local wt; wt="$(add_worktree feat-rs)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    mkdir -p "$wt/tmp"; printf 'Resumed words.\n\n## What changed\n\nA line.\n' > "$wt/tmp/context.md"
    FAKE_VALIDATE_EXIT=1 run_land "$wt" --context tmp/context.md >/dev/null 2>&1 && { echo "the land should stop at the validator"; return 1; }
    assert_contains "$(grep '^context: /' "$(claim_of feat-rs)")" "/wt-feat-rs/tmp/context.md" "the claim names the file, resolved" || return 1
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed" || return 1
    assert_eq "Resumed words." "$(sed -n 3p "$TEST_DIR/pr-body-1")"
}

test_sweep_lands_an_unclaimed_worktree_without_a_description() {
    setup_repo
    local wt; wt="$(add_worktree feat-orph)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "No description: the sweep landed this worktree unclaimed" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "## 🚦 Gates" "the gates are still recorded"
}

# A dry run prints the body the PR would carry.
test_dry_run_prints_the_pr_body() {
    setup_repo
    local wt; wt="$(add_worktree feat-db)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    local out; out="$(run_land "$wt" --dry-run 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "    | ## 📌 TL;DR" || return 1
    assert_contains "$out" "    | ## 🚦 Gates"
}

# A body over the forge's limit is cut, and says so.
test_an_oversized_body_is_cut() {
    setup_repo
    local wt; wt="$(add_worktree feat-big)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    mkdir -p "$TEST_DIR/ctx"
    { printf 'Plain words.\n\n## What changed\n\n'; head -c 70000 /dev/zero | tr '\0' 'a'; printf '\n'; } > "$TEST_DIR/ctx/big.md"
    local out; out="$(run_land "$wt" --context "$TEST_DIR/ctx/big.md" 2>&1)" || { echo "$out" | cut -c1-400; return 1; }
    assert_contains "$(cut -c1-300 <<< "$out")$(grep 'cutting it' <<< "$out")" "cutting it to the forge's limit" || return 1
    local body; body="$(cat "$TEST_DIR/pr-body-1")"
    (( ${#body} < 65536 )) || { echo "the body is ${#body} characters"; return 1; }
    assert_eq "[cut to the forge's body limit]" "$(tail -1 <<< "$body")"
}

# ---------------------------------------------------------------------------
# Tests — detached lands
# ---------------------------------------------------------------------------

test_detach_commits_returns_and_lands_in_the_background() {
    setup_repo
    local wt; wt="$(add_worktree dt-a)"
    printf 'f\n' > "$wt/workspaces/2026/01/01-tracked/fact.md"
    local out; out="$(run_land "$wt" --detach -m "Record a fact")" || { echo "$out"; return 1; }
    assert_contains "$out" "committed on dt-a" || return 1
    assert_contains "$out" "started in the background" || return 1
    local logf="$MAIN/.git/land-logs/dt-a.log"
    wait_for_log "$logf" "landed dt-a as PR 1" || return 1
    assert_eq "Record a fact (#1)" "$(origin_log | head -1)" || return 1
    # The timeline row folds into the commit --detach made, not a second one.
    local head; head="$(awk '$1==1 {print $4}' "$TEST_DIR/prs")"
    assert_eq 1 "$(git -C "$ORIGIN" rev-list --count "$head" ^main~1)" "one commit on the branch"
}

test_detach_refuses_unverified_machinery_in_the_foreground() {
    setup_repo
    local wt; wt="$(add_worktree dt-b)"
    commit_in "$wt" scripts/tool.sh "#!/bin/sh" "Add a tool"
    local out; out="$(run_land "$wt" --detach 2>&1)"; local rc=$?
    assert_eq 3 "$rc" "exit code" || return 1
    assert_contains "$out" "--machinery-verified" || return 1
    assert_no_file "$MAIN/.git/land-logs/dt-b.log" "nothing was started"
}

test_detached_land_posts_findings_as_a_pr_review() {
    setup_repo
    local wt; wt="$(add_worktree dt-c)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    FAKE_REVIEW_EXIT=1 run_land "$wt" --detach >/dev/null || return 1
    wait_for_log "$MAIN/.git/land-logs/dt-c.log" "landed dt-c as PR 1" || return 1
    local review; review="$(cat "$TEST_DIR/pr-review-1")"
    assert_contains "$review" "## Authoring review (unattended land, not blocking)" || return 1
    assert_contains "$review" "a session echo" || return 1
    assert_not_contains "$review" "For a deeper" "the trailer is trimmed" || return 1
    assert_contains "$(cat "$REC")" "gh pr review 1 --comment" "a comment review, not an approval" || return 1
    assert_not_contains "$(cat "$TEST_DIR/pr-body-1")" "a session echo" "the findings stay out of the PR body" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "| ⚠️ | Authoring review | findings — an unattended land, so they are posted as a review on this PR |" "the gates name where they went"
}

test_detached_land_still_blocks_on_the_proof_gate() {
    setup_repo
    local wt; wt="$(add_worktree dt-d)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    FAKE_REVIEW_EXIT=2 run_land "$wt" --detach >/dev/null || return 1
    wait_for_log "$MAIN/.git/land-logs/dt-d.log" "authoring review flagged" || return 1
    origin_has_branch dt-d && { echo "pushed despite the proof gate"; return 1; }
    assert_file "$(claim_of dt-d)" "still claimed for the sweep"
}

# ---------------------------------------------------------------------------
# Tests — the verification gate by kind of change
# ---------------------------------------------------------------------------

# commit_edit <worktree> <file> <sed expression> <message> — edit a tracked file in place.
commit_edit() {
    sed -e "$3" "$1/$2" > "$1/$2.new" && mv "$1/$2.new" "$1/$2"
    git -C "$1" add -A; git -C "$1" commit -q -m "$4"
}

# What reads on demand lands on the review alone: an optional or unlisted skill's
# body, a tool doc past its opening sentence, a domain README past its summary.
test_on_demand_bodies_land_on_the_review_alone() {
    setup_repo
    local wt; wt="$(add_worktree feat-bodies)"
    commit_edit "$wt" skills/opt/SKILL.md 's/^Body\.$/Body, reworded./' "Reword an optional skill's body"
    commit_edit "$wt" skills/hid/SKILL.md 's/^summary: .*/summary: "Does another thing."/' "Reword an unlisted skill's summary"
    commit_edit "$wt" tools/t.md 's/^Run it\.$/Run it twice./' "Reword a tool doc's setup"
    commit_edit "$wt" knowledge/plain/README.md 's/^Body\.$/Body, reworded./' "Reword a domain body"
    local out; out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$(cat "$REC")" "review" "the authoring review ran" || return 1
    assert_not_contains "$(cat "$REC")" "unit" "a SKILL.md is not machinery" || return 1
    assert_not_contains "$(cat "$TEST_DIR/pr-body-1")" "Behavioral verification" "nothing needed a run"
}

# What auto-loads needs a covering run: an always-tier skill's body, and each changed
# index row — an optional skill's summary, a tool doc's opening sentence, a domain's
# summary. The refusal names each, and offers --untested only when a row is among them.
test_auto_loaded_text_needs_a_run() {
    setup_repo
    local wt out rc
    wt="$(add_worktree feat-alw)"
    commit_edit "$wt" skills/alw/SKILL.md 's/^Body\.$/Body, reworded./' "Reword an always skill"
    out="$(run_land "$wt" 2>&1)"; rc=$?
    assert_eq 3 "$rc" "an always-tier body auto-loads" || return 1
    assert_contains "$out" "skills/alw/SKILL.md — needs a passing run" || return 1
    assert_not_contains "$out" "--untested" "no stand-in is offered for a rule" || return 1
    wt="$(add_worktree feat-rows)"
    commit_edit "$wt" skills/opt/SKILL.md 's/^summary: .*/summary: "Does a new thing."/' "Reword an optional skill's summary"
    commit_edit "$wt" tools/t.md 's/^Reads the t service\./Reads and writes the t service./' "Reword a tool's purpose"
    commit_edit "$wt" knowledge/plain/README.md 's/^summary: .*/summary: Plain facts, kept current./' "Reword a domain summary"
    out="$(run_land "$wt" 2>&1)"; rc=$?
    assert_eq 3 "$rc" "changed index rows auto-load" || return 1
    assert_contains "$out" "skills/opt/SKILL.md (its index row) — needs a passing run" || return 1
    assert_contains "$out" "tools/t.md (its index row)" || return 1
    assert_contains "$out" "knowledge/plain/README.md (its index row)" || return 1
    assert_contains "$out" "--untested" "a row gap offers the stand-in" || return 1
    origin_has_branch feat-rows && { echo "pushed despite the gate"; return 1; }
    return 0
}

# A tool doc's second sentence never reaches its row, so editing it reads on demand.
test_a_tool_docs_later_sentence_is_not_its_row() {
    setup_repo
    local wt; wt="$(add_worktree feat-tool2)"
    commit_edit "$wt" tools/t.md 's/More on it below\./More on it further down./' "Reword a tool's second sentence"
    run_land "$wt" >/dev/null || { echo "the row did not change"; return 1; }
    assert_eq "Reword a tool's second sentence (#1)" "$(origin_log | head -1)"
}

# A run vouches only for what a passing case of it covers: the specs beside the case,
# or a path its meta.json covers names.
test_a_run_covers_only_what_its_cases_cover() {
    setup_repo
    local wt out rc
    wt="$(add_worktree feat-covers)"
    commit_in "$wt" AGENTS.md "# Exobrain, reworded" "Reword the root spec"
    commit_edit "$wt" tools/t.md 's/^Reads the t service\./Reads and writes the t service./' "Reword a tool's purpose"
    write_run "$wt" scope-case "$(head_tree "$wt")" '.cases[0].dir = "people/p/tests/behavior/c" | .cases[0].covers = ["people/p/AGENTS.md"]'
    out="$(run_land "$wt" 2>&1)"; rc=$?
    assert_eq 3 "$rc" "a person-scope case does not cover the root spec" || return 1
    assert_contains "$out" "AGENTS.md — needs a passing run" || return 1
    write_run "$wt" failing "$(head_tree "$wt")" '.cases += [{name: "claude/tool-case", verdict: "FAIL", passes: 0, errors: 0, total: 1, threshold: "all", profile: "action", covers: ["tools/*.md"]}] | .all_met = false'
    write_run "$wt" root "$(head_tree "$wt")"
    out="$(run_land "$wt" 2>&1)"; rc=$?
    assert_eq 3 "$rc" "neither a root case nor a failing run covers the tool doc" || return 1
    assert_not_contains "$out" "AGENTS.md — needs" "the root case covers the root spec" || return 1
    assert_contains "$out" "tools/t.md (its index row)" || return 1
    write_run "$wt" named "$(head_tree "$wt")" '.cases[0].covers = ["people/p/AGENTS.md", "tools/*.md"]'
    out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "| root | claude |" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "| named | claude |"
}

# A run covers a spec as long as its words stand: a reflow or a repointed link since
# the run does not void it, a changed word does.
test_a_run_survives_whitespace_and_link_target_edits() {
    setup_repo
    local wt out rc
    wt="$(add_worktree feat-hash)"
    printf '# Exobrain\n\nKeep it [tight](a.md) and\nshort.\n' > "$wt/AGENTS.md"
    git -C "$wt" commit -qam "Reword the root spec"
    write_run "$wt" r "$(head_tree "$wt")"
    printf '# Exobrain\n\n\nKeep it   [tight](b/c.md) and short.\n' > "$wt/AGENTS.md"
    git -C "$wt" commit -qam "Reflow it and repoint the link"
    out="$(run_land "$wt" --dry-run 2>&1)" || { echo "a whitespace or link-target edit voided the run: $out"; return 1; }
    printf '# Exobrain\n\nKeep it [tight](b/c.md) and brief.\n' > "$wt/AGENTS.md"
    git -C "$wt" commit -qam "Change a word"
    out="$(run_land "$wt" 2>&1)"; rc=$?
    assert_eq 3 "$rc" "a changed word voids the run" || return 1
    printf '# Exobrain\n\n[Keep it tight](b/c.md) and brief.\n' > "$wt/AGENTS.md"
    git -C "$wt" commit -qam "Change the link text"
    run_land "$wt" >/dev/null 2>&1; rc=$?
    assert_eq 3 "$rc" "changed link text voids the run"
}

# A spec another change lands on the default branch meanwhile is not this change's:
# it leaves the run standing for the spec this change edits.
test_an_unrelated_spec_landing_on_trunk_does_not_void_a_run() {
    setup_repo
    local wt other; wt="$(add_worktree feat-mine)"
    commit_in "$wt" AGENTS.md "# Exobrain, mine" "Reword the root spec"
    write_run "$wt" r "$(head_tree "$wt")"
    other="$(add_worktree feat-other)"
    commit_in "$other" people/p/AGENTS.md "# p, theirs" "Reword a person spec"
    git -C "$other" push -q origin feat-other:main 2>/dev/null || { echo "could not land the other change"; return 1; }
    git -C "$wt" fetch -q origin main && git -C "$wt" merge -q --no-edit origin/main || { echo "merge failed"; return 1; }
    run_land "$wt" >/dev/null || { echo "a spec landed elsewhere voided the run"; return 1; }
    assert_eq "Reword the root spec (#1)" "$(origin_log | head -1)"
}

# --untested stands in for a changed index row, with its reason in the PR body, and
# never for a rule; a claim carries it to the sweep.
test_untested_stands_in_for_an_index_row_only() {
    setup_repo
    local wt out rc
    wt="$(add_worktree feat-untested-rule)"
    commit_in "$wt" AGENTS.md "# Exobrain, reworded" "Reword the root spec"
    out="$(run_land "$wt" --untested "no case reaches it" 2>&1)"; rc=$?
    assert_eq 3 "$rc" "--untested does not cover a spec" || return 1
    assert_contains "$out" "AGENTS.md — needs a passing run" || return 1
    out="$(run_land "$wt" --untested 2>&1)"; rc=$?
    assert_eq 2 "$rc" "--untested needs a reason" || return 1
    wt="$(add_worktree feat-untested-row)"
    commit_edit "$wt" skills/opt/SKILL.md 's/^summary: .*/summary: "Does a new thing."/' "Reword an optional skill's summary"
    out="$(run_land "$wt" --untested "routing is unchanged; the row only names the thing" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "## 🧪 Behavioral verification" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "| ➖ | not run | — | — | \`skills/opt/SKILL.md\`: routing is unchanged; the row only names the thing | — |"
}

test_sweep_honors_a_claimed_untested_reason() {
    setup_repo
    local claimed bare
    claimed="$(add_worktree sw-untested)"
    commit_edit "$claimed" skills/opt/SKILL.md 's/^summary: .*/summary: "Does a new thing."/' "Reword a summary"
    printf 'untested: no case reaches it\n' > "$(claim_of sw-untested)"
    bare="$(add_worktree sw-row)"
    commit_edit "$bare" tools/t.md 's/^Reads the t service\./Reads and writes the t service./' "Reword a tool's purpose"
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed, 0 skipped, 1 awaiting verification, 0 stale, 0 failed" || return 1
    assert_no_file "$claimed" "the claimed stand-in landed" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-body-1")" "\`skills/opt/SKILL.md\`: no case reaches it" || return 1
    assert_file "$bare" "a row with no run and no claim waits"
}

# The land's pushes carry the mark the pre-push hook lets a gated change through on.
# COMPAT 0001 (remove after 2027-03-13) — the value asserted below is the old one; once land.sh sends `land`, assert that.
test_the_lands_pushes_carry_the_land_mark() {
    setup_repo
    local wt; wt="$(add_worktree feat-mark)"
    printf '#!/usr/bin/env bash\necho "land=${EXOBRAIN_LAND:-}" >> "%s"\n' "$REC" > "$MAIN/.git/hooks/pre-push"
    chmod +x "$MAIN/.git/hooks/pre-push"
    commit_in "$wt" knowledge/plain/x.md "x" "Record x"
    run_land "$wt" >/dev/null || return 1
    assert_contains "$(cat "$REC")" "land=persist"
}

# ---------------------------------------------------------------------------
# Tests — sweep
# ---------------------------------------------------------------------------

test_sweep_lands_claimed_and_quiet_skips_fresh_and_dirty() {
    setup_repo
    local claimed fresh dirty
    claimed="$(add_worktree sw-claimed)"; commit_in "$claimed" knowledge/plain/a.md a "Change a"
    touch "$(claim_of sw-claimed)"
    fresh="$(add_worktree sw-fresh)";     commit_in "$fresh" knowledge/plain/b.md b "Change b"
    dirty="$(add_worktree sw-dirty)";     commit_in "$dirty" knowledge/plain/c.md c "Change c"; printf 'wip\n' > "$dirty/knowledge/plain/wip.md"
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=60)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed, 2 skipped, 0 awaiting verification, 0 stale, 0 failed" || return 1
    assert_no_file "$claimed" "claimed worktree landed" || return 1
    assert_file "$fresh" "fresh worktree left alone" || return 1
    assert_file "$dirty" "dirty worktree left alone" || return 1
    assert_eq "Change a (#1)" "$(origin_log | head -1)" || return 1
    # With no quiet period the fresh one lands too; the dirty one never does.
    out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed, 1 skipped, 0 awaiting verification, 0 stale, 0 failed" || return 1
    assert_no_file "$fresh" || return 1
    assert_file "$dirty"
}

# A gate that reads its input must not eat the sweep's list of worktrees.
test_sweep_survives_a_gate_that_reads_stdin() {
    setup_repo
    printf '#!/usr/bin/env bash\ncat >/dev/null\nexit 0\n' > "$MAIN/scripts/validate-exobrain.sh"
    git -C "$MAIN" add -A; git -C "$MAIN" commit -q -m "Validator reads stdin"; git -C "$MAIN" push -q origin main
    local n out
    for n in 1 2 3; do commit_in "$(add_worktree sw-in-$n)" knowledge/plain/$n.md a "Change $n"; done
    out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 3 landed, 0 skipped"
}

# A foreground land that a gate stopped leaves a claim and a session fixing what it named.
# The sweep takes neither its half-done files nor a commit it has just made.
test_sweep_leaves_a_stopped_foreground_land_to_its_session() {
    setup_repo
    local wt out; wt="$(add_worktree sw-stopped)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    FAKE_REVIEW_EXIT=1 run_land "$wt" >/dev/null 2>&1 && { echo "the review should stop the land"; return 1; }
    printf 'half done\n' > "$wt/knowledge/plain/half.md"
    out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 0 landed, 1 skipped" "a dirty claimed worktree" || return 1
    assert_eq "half done" "$(cat "$wt/knowledge/plain/half.md")" || return 1
    rm "$wt/knowledge/plain/half.md"
    out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=60 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 0 landed, 1 skipped" "a clean one committed to just now" || return 1
    out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed" "abandoned, it lands after the quiet period"
}

# Work that arrives in the worktree while its land runs is in no commit the gates read.
# The validator stub makes it, standing in for a session that went on working.
test_work_done_during_a_land_is_kept() {
    setup_repo
    local wt out rc
    wt="$(add_worktree feat-during)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    printf '#!/usr/bin/env bash\necho late > knowledge/plain/late.md\n' > "$TEST_DIR/late.sh"
    out="$(LATE_HOOK="$TEST_DIR/late.sh" run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_eq "Change x (#1)" "$(origin_log | head -1)" "the judged commit landed" || return 1
    assert_eq "late" "$(cat "$wt/knowledge/plain/late.md" 2>/dev/null)" "the late file is still there" || return 1
    assert_contains "$out" "changed while its land ran" || return 1
    wt="$(add_worktree feat-late)"
    commit_in "$wt" knowledge/plain/y.md "y" "Change y"
    printf '#!/usr/bin/env bash\necho late > knowledge/plain/z.md; git add -A; git commit -qm "Change z"\n' > "$TEST_DIR/late.sh"
    out="$(LATE_HOOK="$TEST_DIR/late.sh" run_land "$wt" 2>&1)"; rc=$?
    assert_eq 1 "$rc" "a commit the gates did not read stops the land" || return 1
    assert_contains "$out" "committed to while its gates ran" || return 1
    origin_has_branch feat-late && { echo "pushed a commit no gate read"; return 1; }
    return 0
}

test_sweep_honors_a_claim_that_asserted_machinery() {
    setup_repo
    local asserted bare
    asserted="$(add_worktree sw-asserted)"; commit_in "$asserted" scripts/tool.sh "#!/bin/sh" "Add a tool"
    echo machinery-verified > "$(claim_of sw-asserted)"
    bare="$(add_worktree sw-bare)";         commit_in "$bare" scripts/other.sh "#!/bin/sh" "Add another"
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed, 0 skipped, 1 awaiting verification, 0 stale, 0 failed" || return 1
    assert_contains "$out" "skip sw-bare: touches shared machinery" || return 1
    assert_no_file "$asserted" "asserted claim landed" || return 1
    assert_eq 1 "$(grep -c '^unit$' "$REC")" "unit suite ran for the asserted land" || return 1
    assert_file "$bare" "unverified machinery left for an agent" || return 1
    assert_eq "Add a tool (#1)" "$(origin_log | head -1)"
}

test_sweep_lands_a_verified_spec_change() {
    setup_repo
    local done_ wait_
    done_="$(add_worktree sw-verified)"; commit_in "$done_" AGENTS.md "# v2" "Reword the root spec"
    write_run "$done_" r "$(head_tree "$done_")"
    wait_="$(add_worktree sw-unverified)"; commit_in "$wait_" people/p/AGENTS.md "# p v2" "Reword a person spec"
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed, 0 skipped, 1 awaiting verification, 0 stale, 0 failed" || return 1
    assert_no_file "$done_" "the verified spec change landed" || return 1
    assert_file "$wait_" "the unverified one waits"
}

# The flag on the sweep's own command line vouches for nothing; only a claim does.
test_sweep_never_vouches_for_machinery() {
    setup_repo
    local mach; mach="$(add_worktree sw-vouch)"; commit_in "$mach" scripts/tool.sh "#!/bin/sh" "Add a tool"
    local out; out="$(cd "$MAIN" && PATH="$FAKE_BIN:$PATH" EXOBRAIN_LAND_QUIET_MINUTES=0 scripts/land.sh --sweep --machinery-verified 2>&1)"
    assert_contains "$out" "skip sw-vouch: touches shared machinery" || return 1
    assert_file "$mach"
}

test_sweep_fails_on_machinery_that_waited_too_long() {
    setup_repo
    local wt; wt="$(add_worktree sw-old)"
    mkdir -p "$wt/scripts"; printf '#!/bin/sh\n' > "$wt/scripts/old.sh"; git -C "$wt" add -A
    GIT_COMMITTER_DATE="2020-01-01T00:00:00" git -C "$wt" commit -q -m "Add an old tool"
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "a stale worktree fails the sweep" || return 1
    assert_contains "$out" "stale: sw-old has waited" || return 1
    assert_contains "$out" "1 stale, 0 failed" || return 1
    assert_file "$wt" "worktree kept"
}

test_sweep_fails_on_a_stale_dirty_worktree() {
    setup_repo
    local wt; wt="$(add_worktree sw-rot)"
    printf 'wip\n' > "$wt/knowledge/plain/wip.md"; age_files 3 "$wt/knowledge/plain/wip.md"
    local out; out="$(sweep 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "stale: sw-rot has uncommitted changes untouched for 3d" || return 1
    assert_contains "$out" "0 skipped, 0 awaiting verification, 1 stale, 0 failed" || return 1
    assert_file "$wt/knowledge/plain/wip.md" "never touched" || return 1
    # The threshold is configurable.
    out="$(sweep EXOBRAIN_LAND_STALE_DAYS=7 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "1 skipped, 0 awaiting verification, 0 stale"
}

test_swept_land_posts_findings_as_a_pr_review() {
    setup_repo
    local wt; wt="$(add_worktree sw-find)"; commit_in "$wt" knowledge/plain/x.md x "Change x"
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 FAKE_REVIEW_EXIT=1 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "findings go into a review on the PR" || return 1
    assert_contains "$(cat "$TEST_DIR/pr-review-1")" "a session echo"
}

# A land killed after posting its review, then resumed, must not post it again.
test_resumed_land_posts_the_findings_review_once() {
    setup_repo
    local wt; wt="$(add_worktree sw-again)"; commit_in "$wt" knowledge/plain/x.md x "Change x"
    local heading; heading="$(grep '^FINDINGS_HEADING=' "$SCRIPTS_DIR/land.sh" | cut -d'"' -f2)"
    git -C "$wt" push -q -u origin sw-again
    (cd "$wt" && PATH="$FAKE_BIN:$PATH" gh pr create --base main --head sw-again --title "Change x" --body "" >/dev/null)
    (cd "$wt" && PATH="$FAKE_BIN:$PATH" gh pr review 1 --comment --body "$heading"$'\n\nearlier findings')
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 FAKE_REVIEW_EXIT=1 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "landed sw-again as PR 1" || return 1
    assert_eq 1 "$(grep -c 'gh pr review' "$REC")" "no second review posted"
}

test_sweep_reports_a_failed_land_and_continues() {
    setup_repo
    local bad good
    bad="$(add_worktree sw-bad)";   commit_in "$bad" knowledge/plain/same.md "branch" "Change same"
    good="$(add_worktree sw-good)"; commit_in "$good" knowledge/plain/ok.md ok "Change ok"
    commit_in "$MAIN" knowledge/plain/same.md "main" "Main same"; git -C "$MAIN" push -q origin main
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=0 2>&1)"; local rc=$?
    assert_eq 1 "$rc" "exit code" || return 1
    assert_contains "$out" "sweep: 1 landed, 0 skipped, 0 awaiting verification, 0 stale, 1 failed" || return 1
    assert_file "$bad" || return 1
    assert_no_file "$good"
}

# A land may run past any age limit: its lock is its own while the process lives, and goes
# to the next land as soon as it does not.
test_a_running_lands_lock_is_not_taken() {
    setup_repo
    local wt out rc pid lock="$MAIN/.git/exobrain-land.lock"; wt="$(add_worktree feat-lock)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    printf '#!/usr/bin/env bash\nsleep 300 & wait\n' > "$TEST_DIR/land.sh"
    bash "$TEST_DIR/land.sh" & pid=$!
    mkdir -p "$lock"; echo "$pid 1" > "$lock/owner"
    touch -t "$(date -v-2H +%Y%m%d%H%M 2>/dev/null || date -d '2 hours ago' +%Y%m%d%H%M)" "$lock"
    out="$(EXOBRAIN_LAND_LOCK_WAIT_SECONDS=1 run_land "$wt" 2>&1)" && rc=0 || rc=$?
    pkill -P "$pid" 2>/dev/null; kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
    assert_eq 1 "$rc" "the second land waits, then gives up" || return 1
    assert_contains "$out" "another land has held the lock" || return 1
    assert_eq "$pid 1" "$(cat "$lock/owner" 2>/dev/null)" "the lock is still its owner's" || return 1
    out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "taking over a stale lock" "a dead owner's lock is taken at once" || return 1
    assert_eq "" "$(ls -d "$MAIN"/.git/exobrain-*.lock* 2>/dev/null)" "no lock is left behind"
}
test_stale_lock_is_taken_over() {
    setup_repo
    local wt; wt="$(add_worktree feat-q)"
    commit_in "$wt" knowledge/plain/x.md "x" "Change x"
    mkdir -p "$MAIN/.git/exobrain-land.lock"
    touch -t "$(date -v-2H +%Y%m%d%H%M 2>/dev/null || date -d '2 hours ago' +%Y%m%d%H%M)" "$MAIN/.git/exobrain-land.lock"
    local out; out="$(run_land "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "stale lock" || return 1
    assert_eq "Change x (#1)" "$(origin_log | head -1)"
}

# COMPAT 0001 (remove after 2027-03-13) — the names from before the rename: the old
# status context, claim marker, knob prefix, lock and script name each still work.
test_old_names_still_work() {
    setup_repo
    local claimed fresh
    claimed="$(add_worktree old-claimed)"; commit_in "$claimed" knowledge/plain/a.md a "Change a"
    touch "$MAIN/.git/worktrees/wt-old-claimed/persist-requested"
    fresh="$(add_worktree old-fresh)";     commit_in "$fresh" knowledge/plain/b.md b "Change b"
    local head; head="$(git -C "$claimed" rev-parse HEAD)"
    local out; out="$(sweep EXOBRAIN_LAND_QUIET_MINUTES=60 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed, 1 skipped" "a claim under the old name is swept" || return 1
    assert_no_file "$claimed" || return 1
    assert_contains "$(cat "$TEST_DIR/statuses")" "/statuses/$head -f state=success -f context=exobrain/persist" "the status also goes up under the old context" || return 1
    out="$(sweep PERSIST_QUIET_MINUTES=0 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 1 landed, 0 skipped" "the old knob name sets the quiet period" || return 1
    # A new name set beside the old one wins.
    local kept; kept="$(add_worktree old-kept)"; commit_in "$kept" knowledge/plain/c.md c "Change c"
    out="$(sweep PERSIST_QUIET_MINUTES=0 EXOBRAIN_LAND_QUIET_MINUTES=60 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sweep: 0 landed, 1 skipped" "the new knob name wins" || return 1
    # The old-name lock is held for the land, so a stale one is taken over and none is left.
    mkdir -p "$MAIN/.git/exobrain-persist.lock"
    touch -t "$(date -v-2H +%Y%m%d%H%M 2>/dev/null || date -d '2 hours ago' +%Y%m%d%H%M)" "$MAIN/.git/exobrain-persist.lock"
    out="$(run_land "$kept" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "stale lock" || return 1
    assert_no_file "$MAIN/.git/exobrain-persist.lock" "old-name lock released" || return 1
    assert_no_file "$MAIN/.git/exobrain-land.lock" "lock released" || return 1
    # The script's old name reaches the land.
    local wt; wt="$(add_worktree old-script)"; commit_in "$wt" knowledge/plain/d.md d "Change d"
    cp "$SCRIPTS_DIR/persist.sh" "$wt/scripts/persist.sh"; echo scripts/persist.sh >> "$MAIN/.git/info/exclude"
    out="$(cd "$wt" && PATH="$FAKE_BIN:$PATH" scripts/persist.sh --context "$TEST_DIR/default-context.md" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "renamed to scripts/land.sh" || return 1
    assert_contains "$out" "landed old-script as PR" "the old script name lands"
}

# ---------------------------------------------------------------------------

run_test lands_committed_branch                      test_lands_committed_branch
run_test merged_pr_of_an_earlier_branch_of_the_same_name_is_not_this_one test_merged_pr_of_an_earlier_branch_of_the_same_name_is_not_this_one
run_test commits_dirty_work_with_message             test_commits_dirty_work_with_message
run_test dirty_work_without_message_is_usage_error   test_dirty_work_without_message_is_usage_error
run_test refuses_default_branch_and_main_checkout    test_refuses_default_branch_and_main_checkout
run_test nothing_to_land_is_a_noop                   test_nothing_to_land_is_a_noop
run_test machinery_gate_blocks_until_verified        test_machinery_gate_blocks_until_verified
run_test machinery_unit_suite_failure_stops_before_push test_machinery_unit_suite_failure_stops_before_push
run_test machinery_review_finding_stops_before_unit_suite test_machinery_review_finding_stops_before_unit_suite
run_test person_scope_docs_are_not_gated             test_person_scope_docs_are_not_gated
run_test spec_change_needs_a_covering_run            test_spec_change_needs_a_covering_run
run_test a_run_before_a_later_spec_edit_does_not_count test_a_run_before_a_later_spec_edit_does_not_count
run_test runs_that_do_not_count                      test_runs_that_do_not_count
run_test person_scope_spec_needs_its_scope_wired     test_person_scope_spec_needs_its_scope_wired
run_test a_sibling_scope_does_not_cover              test_a_sibling_scope_does_not_cover
run_test sidecar_needs_its_agent                     test_sidecar_needs_its_agent
run_test openclaw_sidecar_needs_the_flag             test_openclaw_sidecar_needs_the_flag
run_test uncommitted_spec_matches_a_working_tree_run test_uncommitted_spec_matches_a_working_tree_run
run_test on_demand_bodies_land_on_the_review_alone   test_on_demand_bodies_land_on_the_review_alone
run_test auto_loaded_text_needs_a_run                test_auto_loaded_text_needs_a_run
run_test a_tool_docs_later_sentence_is_not_its_row   test_a_tool_docs_later_sentence_is_not_its_row
run_test a_run_covers_only_what_its_cases_cover      test_a_run_covers_only_what_its_cases_cover
run_test a_run_survives_whitespace_and_link_target_edits test_a_run_survives_whitespace_and_link_target_edits
run_test an_unrelated_spec_landing_on_trunk_does_not_void_a_run test_an_unrelated_spec_landing_on_trunk_does_not_void_a_run
run_test untested_stands_in_for_an_index_row_only    test_untested_stands_in_for_an_index_row_only
run_test sweep_honors_a_claimed_untested_reason      test_sweep_honors_a_claimed_untested_reason
run_test the_lands_pushes_carry_the_land_mark        test_the_lands_pushes_carry_the_land_mark
run_test old_names_still_work                        test_old_names_still_work
run_test timeline_row_for_tracked_workspace_only        test_timeline_row_for_tracked_workspace_only
run_test timeline_and_title_skip_a_merge_commit      test_timeline_and_title_skip_a_merge_commit
run_test timeline_row_is_one_line                    test_timeline_row_is_one_line
run_test timeline_summary_defaults_to_commit_subject test_timeline_summary_defaults_to_commit_subject
run_test review_failure_stops_before_push            test_review_failure_stops_before_push
run_test validation_failure_stops_before_push        test_validation_failure_stops_before_push
run_test unconnected_checkout_stops_before_any_gate  test_unconnected_checkout_stops_before_any_gate
run_test review_that_did_not_answer_stops_the_land   test_review_that_did_not_answer_stops_the_land
run_test domain_conflict_stops_until_settled         test_a_domain_conflict_stops_the_land_until_settled
run_test settled_conflict_is_kept_by_the_claim       test_a_settled_conflict_is_kept_by_the_claim
run_test sweep_keeps_a_settled_conflict_to_its_own_worktree test_sweep_keeps_a_settled_conflict_to_its_own_worktree
run_test conflict_read_that_did_not_answer_stops     test_a_conflict_read_that_did_not_answer_stops_the_land
run_test machine_with_no_reader_lands_and_says_so    test_a_machine_with_no_reader_lands_and_says_so
run_test resumes_after_pr_merged_but_main_not_updated test_resumes_after_pr_merged_but_main_not_updated
run_test a_merged_land_resumed_another_day_opens_no_pr test_a_merged_land_resumed_another_day_opens_no_pr
run_test pr_title_is_the_first_commit_unless_given  test_pr_title_is_the_first_commit_unless_given
run_test resumes_after_push_without_pr               test_resumes_after_push_without_pr
run_test non_conflicting_divergence_lands            test_non_conflicting_divergence_lands
run_test sync_runs_no_hooks_and_a_refused_merge_is_retried test_sync_runs_no_hooks_and_a_refused_merge_is_retried
run_test gates_read_the_branch_synced_with_main test_gates_read_the_branch_synced_with_main
run_test main_moving_during_the_land_gates_again test_main_moving_during_the_land_gates_again
run_test main_that_keeps_moving_stops_the_land test_main_that_keeps_moving_stops_the_land
run_test waits_for_required_checks_then_merges      test_waits_for_required_checks_then_merges
run_test blocked_past_the_cap_fails_without_syncing  test_blocked_past_the_cap_fails_without_syncing
run_test conflict_fails_cleanly_and_keeps_the_branch test_conflict_fails_cleanly_and_keeps_the_branch
run_test no_remote_fast_forwards_locally             test_no_remote_fast_forwards_locally
run_test dry_run_changes_nothing                     test_dry_run_changes_nothing
run_test option_without_its_value_is_a_usage_error   test_option_without_its_value_is_a_usage_error
run_test context_file_lands_in_the_pr_body           test_context_file_lands_in_the_pr_body
run_test an_open_pr_gets_the_lands_description       test_an_open_pr_gets_the_lands_description
run_test a_failed_description_update_stops_before_the_merge test_a_failed_description_update_stops_before_the_merge
run_test sweep_without_a_description_keeps_an_open_prs_own test_sweep_without_a_description_keeps_an_open_prs_own
run_test authors_tldr_heading_is_not_doubled         test_authors_tldr_heading_is_not_doubled
run_test body_paths_link_to_the_forge                test_body_paths_link_to_the_forge
run_test land_without_a_description_is_refused       test_land_without_a_description_is_refused
run_test no_remote_needs_no_description              test_no_remote_needs_no_description
run_test sweep_resumes_a_claimed_land_with_its_description test_sweep_resumes_a_claimed_land_with_its_description
run_test sweep_lands_an_unclaimed_worktree_without_a_description test_sweep_lands_an_unclaimed_worktree_without_a_description
run_test dry_run_prints_the_pr_body                  test_dry_run_prints_the_pr_body
run_test an_oversized_body_is_cut                    test_an_oversized_body_is_cut
run_test detach_commits_returns_and_lands_in_the_background test_detach_commits_returns_and_lands_in_the_background
run_test detach_refuses_unverified_machinery_in_the_foreground test_detach_refuses_unverified_machinery_in_the_foreground
run_test detached_land_posts_findings_as_a_pr_review test_detached_land_posts_findings_as_a_pr_review
run_test detached_land_still_blocks_on_the_proof_gate test_detached_land_still_blocks_on_the_proof_gate
run_test sweep_lands_claimed_and_quiet_skips_fresh_and_dirty test_sweep_lands_claimed_and_quiet_skips_fresh_and_dirty
run_test sweep_survives_a_gate_that_reads_stdin      test_sweep_survives_a_gate_that_reads_stdin
run_test sweep_leaves_a_stopped_foreground_land      test_sweep_leaves_a_stopped_foreground_land_to_its_session
run_test work_done_during_a_land_is_kept             test_work_done_during_a_land_is_kept
run_test sweep_honors_a_claim_that_asserted_machinery test_sweep_honors_a_claim_that_asserted_machinery
run_test sweep_lands_a_verified_spec_change          test_sweep_lands_a_verified_spec_change
run_test sweep_never_vouches_for_machinery           test_sweep_never_vouches_for_machinery
run_test sweep_fails_on_machinery_that_waited_too_long test_sweep_fails_on_machinery_that_waited_too_long
run_test sweep_fails_on_a_stale_dirty_worktree       test_sweep_fails_on_a_stale_dirty_worktree
run_test swept_land_posts_findings_as_a_pr_review  test_swept_land_posts_findings_as_a_pr_review
run_test resumed_land_posts_the_findings_review_once test_resumed_land_posts_the_findings_review_once
run_test sweep_reports_a_failed_land_and_continues   test_sweep_reports_a_failed_land_and_continues
run_test a_running_lands_lock_is_not_taken           test_a_running_lands_lock_is_not_taken
run_test stale_lock_is_taken_over                    test_stale_lock_is_taken_over

echo ""
if [[ $TESTS_FAILED -gt 0 ]]; then
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" ${FAILURES[*]+"${FAILURES[*]}"}
    exit 1
fi
printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
