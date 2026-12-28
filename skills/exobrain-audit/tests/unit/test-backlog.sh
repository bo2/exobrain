#!/usr/bin/env bash
# covers: skills/exobrain-audit/scripts/backlog.py (the audit's list of what stands in the tree that no check refuses: each section lists a planted defect and leaves a sound case out)
# test-backlog.sh — the audit's backlog listing on a throwaway exobrain. Every section is
# shown both ways: it lists the defect planted for it, and it does not list the sound
# case beside it that a looser rule would.
#
#   skills/exobrain-audit/tests/unit/test-backlog.sh            # run all
#   skills/exobrain-audit/tests/unit/test-backlog.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
BACKLOG="$(cd "$SCRIPT_DIR/../../scripts" && pwd)/backlog.py"
INSTANCE="$(cd "$SCRIPT_DIR/../../../.." && pwd)"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-58s${RESET} " "$name"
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

assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in output"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' present in output"; echo "$1"; return 1; }; }

commit() { git add -A && GIT_AUTHOR_DATE="$1" GIT_COMMITTER_DATE="$1" git commit -qm "$2"; }

# make_repo — an invented instance: a skill with its own scripts and a behavior case, a
# skill whose name is not its directory's, a skill last touched long ago, a person with a
# host, one dated workspace, one feed card. The first commit holds scripts/gone.sh and
# scripts/old-gone.sh; the second deletes both. BASE is the first commit.
make_repo() {
    R="$TEST_DIR/repo"
    mkdir -p "$R" && cd "$R" || return 1
    git init -q -b main .
    git config user.email t@example.com; git config user.name t; git config commit.gpgsign false
    mkdir -p scripts skills/demo/scripts skills/demo/tests/unit skills/demo/tests/behavior/c1 \
        skills/misnamed skills/old people/alex/references people/alex/hosts/laptop workspaces/2026/01/02-w local
    printf 'local/\nlogs/\n' > .gitignore
    echo '{}' > local/state.json
    printf '#!/usr/bin/env bash\n' > scripts/real.sh
    printf '#!/usr/bin/env bash\n' > scripts/gone.sh
    printf '#!/usr/bin/env bash\n' > scripts/old-gone.sh
    printf '#!/usr/bin/env bash\npython3 scripts/test_called.py\n' > scripts/run-all.sh
    echo 'pass' > scripts/test_called.py
    echo 'pass' > skills/demo/scripts/helper.py
    echo 'pass' > skills/demo/scripts/test_helper.py
    printf '#!/usr/bin/env bash\n# covers: skills/demo/scripts/helper.py\n' > skills/demo/tests/unit/test-demo.sh
    mkdir -p skills/exobrain-tests/unit
    printf '#!/usr/bin/env bash\n# covers: scripts/real.sh\n' > skills/exobrain-tests/unit/test-real.sh
    printf '{"name": "c1", "covers": ["skills/demo/SKILL.md", "skills/vanished/SKILL.md"]}\n' > skills/demo/tests/behavior/c1/meta.json
    printf 'x' > skills/demo/pic.png
    cat > skills/demo/SKILL.md <<'MD'
---
name: demo
description: "A demo."
---

# Demo

## Steps

- Its own helper is `scripts/helper.py`, and the root has `scripts/real.sh`.
- It still runs `scripts/gone.sh` first.
- The retired `scripts/old-gone.sh` was removed.
- Another repository's `scripts/never.sh` and `tests/e2e/login.ts` are not this one's.
- Notes are kept in `people/alex/notebook.md`, one per `people/<name>/notebook.md`.
- The guide is `references/guide.md`; state is `local/state.json` and `skills/demo/logs/run.json`.
- See `skills/demo/SKILL.md` § Steps, and `skills/demo/SKILL.md` § Nowhere.
- Run from HOME_ALEX/src/exobrain, or HOME_YOU/src/exobrain on yours.

```bash
TOKEN="$(grep API_KEY .env | cut -d= -f2)"
cp .env.example .env
```
MD
    printf -- '---\nname: other\ndescription: "x"\n---\n\n# Misnamed\n' > skills/misnamed/SKILL.md
    printf -- '---\nname: old\ndescription: "x"\n---\n\n# Old\n' > skills/old/SKILL.md
    cat > skills.json <<'JSON'
{"skills": [{"name": "demo", "tier": "always"}, {"name": "misnamed", "tier": "always"}, {"name": "old", "tier": "optional"}]}
JSON
    echo '# Guide' > people/alex/references/guide.md
    printf '# Laptop\n\nThe checkout is HOME_ALEX/src/exobrain.\n' > people/alex/hosts/laptop/README.md
    # The home paths are put together here, so this harness holds no machine's path itself.
    local u=Users f
    for f in skills/demo/SKILL.md people/alex/hosts/laptop/README.md; do
        sed -i.bak "s#HOME_ALEX#/$u/alex#g; s#HOME_YOU#/$u/you#g" "$f" && rm -f "$f.bak"
    done
    printf '# Notes\n\nThe record is [the workspace](../../workspaces/2026/01/02-w/README.md).\n' > people/alex/notes.md
    printf -- '---\nstatus: resolved\n---\n\n# W\n\nSee [itself](README.md) and `scripts/gone.sh`.\n' > workspaces/2026/01/02-w/README.md
    mkdir -p seed/feed
    printf '# A card\n\nIt added `scripts/gone.sh` and `seed/feed/never-held.md`.\n' > seed/feed/0001-card.md
    commit "2025-01-05T12:00:00" base || return 1
    BASE="$(git rev-parse HEAD)"
    git rm -q scripts/gone.sh scripts/old-gone.sh
    echo '# Demo, touched' >> skills/demo/SKILL.md
    echo '# touched' >> skills/misnamed/SKILL.md
    commit "$(date +%Y-%m-%dT12:00:00)" later
}

backlog() { python3 "$BACKLOG" "$@" "$R" 2>&1; }

test_paths_once_held_and_never_held() {
    make_repo || return 1
    local out; out="$(backlog --only paths)" || { echo "$out"; return 1; }
    local was never
    was="$(sed -n '/once held/,/never held/p' <<< "$out")"
    never="$(sed -n '/never held/,$p' <<< "$out")"
    assert_contains "$was" 'skills/demo/SKILL.md:11  `scripts/gone.sh`' "a deleted script still named" || return 1
    assert_contains "$never" '`people/alex/notebook.md`' "a path under the repository's own directory that never existed" || return 1
    assert_not_contains "$out" "old-gone.sh" "a line that says the thing is gone" || return 1
    assert_not_contains "$out" "helper.py" "a skill's own path" || return 1
    assert_not_contains "$out" "real.sh" "a path from the root" || return 1
    assert_not_contains "$out" "never.sh" "a shared name it never held is another repository's" || return 1
    assert_not_contains "$out" "login.ts" || return 1
    assert_not_contains "$out" "<name>" "a placeholder" || return 1
    assert_not_contains "$out" "guide.md" "a path some directory of the tree holds" || return 1
    assert_not_contains "$out" "state.json" "a path under a directory git ignores" || return 1
    assert_not_contains "$out" "run.json" "a path git ignores" || return 1
    assert_not_contains "$out" "workspaces/2026" "a workspace is not read" || return 1
    assert_not_contains "$out" "seed/feed/" "a feed card is a record, not read"
}

test_section_references_whole_tree() {
    make_repo || return 1
    local out; out="$(backlog --only sections)" || { echo "$out"; return 1; }
    assert_contains "$out" "skipped: no scripts/section-refs.py in this instance" || return 1
    [[ -f "$INSTANCE/scripts/section-refs.py" ]] || return 0
    cp "$INSTANCE/scripts/section-refs.py" scripts/
    out="$(backlog --only sections)" || { echo "$out"; return 1; }
    assert_contains "$out" "§ Nowhere" "a reference to no heading" || return 1
    assert_not_contains "$out" "§ Steps" "a reference to a real heading"
}

test_binaries_links_machine_paths_and_env_reads() {
    make_repo || return 1
    local out; out="$(backlog --only binaries,ws-links,machine,env)" || { echo "$out"; return 1; }
    assert_contains "$out" "tracked binary files (0.0 MB): 1" || return 1
    assert_contains "$out" "skills/demo/pic.png" || return 1
    assert_contains "$out" "into a dated workspace: 1" "the person's page links into a workspace; the workspace's own link is not counted" || return 1
    assert_contains "$out" "   1  people/alex/notes.md" || return 1
    assert_contains "$out" "home path outside a host scope: 1" "the skill's; not the host's own page, not /Users/you" || return 1
    assert_contains "$out" "   1  skills/demo/SKILL.md" || return 1
    assert_contains "$out" "out of an .env file in a command: 1" "the grep; not the copy of .env.example" || return 1
    assert_contains "$out" 'skills/demo/SKILL.md:20  TOKEN="$(grep API_KEY .env'
}

test_skills_named_idle_and_uncovered() {
    make_repo || return 1
    local out; out="$(backlog --only skills)" || { echo "$out"; return 1; }
    local named idle bare
    named="$(sed -n '/frontmatter name differs/,/no commit for 180 days/p' <<< "$out")"
    idle="$(sed -n '/no commit for 180 days/,/always-tier/p' <<< "$out")"
    bare="$(sed -n '/always-tier/,$p' <<< "$out")"
    assert_contains "$named" "skills/misnamed/SKILL.md  name: other" || return 1
    assert_not_contains "$named" "skills/demo/" || return 1
    assert_contains "$idle" "of 3" || return 1
    assert_contains "$idle" "2025-01-05  skills/old" || return 1
    assert_not_contains "$idle" "skills/demo" "a skill committed today is not idle" || return 1
    assert_contains "$bare" "skills/misnamed" "always-tier, no case" || return 1
    assert_not_contains "$bare" "skills/demo" "always-tier with a case beside it" || return 1
    assert_not_contains "$bare" "skills/old" "an optional skill needs none"
}

test_covers_and_unreached_tests() {
    make_repo || return 1
    mkdir -p skills/exobrain-tests/behavior/cases/s1
    printf '{"name": "s1", "covers": ["skills/gone/SKILL.md"]}\n' > skills/exobrain-tests/behavior/cases/s1/meta.json
    printf '#!/usr/bin/env bash\n# covers: scripts/lost.sh\n' > skills/exobrain-tests/unit/test-lost.sh
    git add -A && git commit -qm "suite cases"
    local out; out="$(backlog --only covers,tests)" || { echo "$out"; return 1; }
    assert_contains "$out" "skills/demo/tests/behavior/c1/meta.json  covers skills/vanished/SKILL.md" || return 1
    assert_contains "$out" "skills/exobrain-tests/behavior/cases/s1/meta.json  covers skills/gone/SKILL.md" "a case of the suite itself" || return 1
    assert_contains "$out" "skills/exobrain-tests/unit/test-lost.sh  covers scripts/lost.sh" "a harness of the suite itself" || return 1
    assert_not_contains "$out" "covers skills/demo/SKILL.md" || return 1
    assert_not_contains "$out" "covers skills/demo/scripts/helper.py" "a harness's covers line that holds" || return 1
    assert_contains "$out" "names: 1" "one test file is unreached" || return 1
    assert_contains "$out" "skills/demo/scripts/test_helper.py" || return 1
    assert_not_contains "$out" "test_called.py" "a test another script names" || return 1
    assert_not_contains "$out" "test-demo.sh" "a harness where the unit runner looks" || return 1
    assert_not_contains "$out" "test-real.sh" "a harness in the unit suite's own directory"
}

test_retired_since_a_commit() {
    make_repo || return 1
    local out; out="$(backlog --only retired --since "$BASE")" || { echo "$out"; return 1; }
    assert_contains "$out" "outside workspaces/: 2" || return 1
    assert_contains "$out" "   2  scripts/" || return 1
    assert_contains "$out" "skipped: no scripts/dangling-names.py in this instance" || return 1
    out="$(backlog --only retired --since no-such-ref)" || { echo "$out"; return 1; }
    assert_contains "$out" "skipped: no commit to count from (no-such-ref)" || return 1
    out="$(backlog --only retired)" || { echo "$out"; return 1; }
    assert_contains "$out" "outside workspaces/: 2" "the default counts from the last commit older than 90 days" || return 1
    [[ -f "$INSTANCE/scripts/dangling-names.py" ]] || return 0
    cp "$INSTANCE/scripts/dangling-names.py" scripts/
    out="$(backlog --only retired --since "$BASE")" || { echo "$out"; return 1; }
    assert_contains "$out" "skills/demo/SKILL.md:11 -> scripts/gone.sh" "the line that still names a deleted script"
}

test_local_lists_worktrees_and_missing_dirs() {
    make_repo || return 1
    git worktree add -q "$TEST_DIR/repo--side" -b side || return 1
    local out; out="$(backlog --only local)" || { echo "$out"; return 1; }
    assert_contains "$out" "worktrees besides the main checkout" || return 1
    assert_contains "$out" "repo--side" || return 1
    assert_contains "$out" "tmp/: none" || return 1
    assert_contains "$out" "src/: none"
}

test_writes_nothing_and_refuses_an_unknown_section() {
    make_repo || return 1
    local before; before="$(git status --porcelain --ignored | sort)"
    backlog >/dev/null || { echo "the whole listing failed"; return 1; }
    [[ "$(git status --porcelain --ignored | sort)" == "$before" ]] || { echo "the listing changed the checkout"; return 1; }
    local out; out="$(backlog --only nonsense)" && { echo "an unknown section was accepted"; return 1; }
    assert_contains "$out" "no section nonsense"
}

run_test "paths: once held, never held, and what is left out"    test_paths_once_held_and_never_held
run_test "sections: a § reference to no heading, whole tree"     test_section_references_whole_tree
run_test "binaries, workspace links, home paths, .env reads"     test_binaries_links_machine_paths_and_env_reads
run_test "skills: misnamed, idle, always-tier with no case"      test_skills_named_idle_and_uncovered
run_test "covers a missing path; a test no runner reaches"       test_covers_and_unreached_tests
run_test "retired: counted from a commit, mentions listed"       test_retired_since_a_commit
run_test "local: worktrees, and directories that are absent"     test_local_lists_worktrees_and_missing_dirs
run_test "writes nothing; refuses an unknown section"            test_writes_nothing_and_refuses_an_unknown_section

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
