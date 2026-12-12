#!/usr/bin/env bash
# covers: scripts/code-refs.py (the report of code that knowledge pages name and no local clone tracks)
# test-code-refs.sh — scripts/code-refs.py, the on-demand report of code the domain
# pages cite that no clone under src/ tracks any more. A path a clone tracks (also
# by suffix, or behind its repo prefix) is not reported; a gone path is, with the clone
# dates; a symbol present in its file passes and an absent one is reported; a path in a
# repository with no clone is "not checked"; this repo's own paths, URLs, PR citations,
# globs, placeholders, fenced blocks, _raw/, history files and a line that says the code
# was removed are left out; --domain limits the scan; the exit status is 0 throughout.
#
#   skills/exobrain-tests/unit/test-code-refs.sh            # run all
#   skills/exobrain-tests/unit/test-code-refs.sh <pattern>  # filter by name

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


# make_repo — an exobrain with knowledge domains health and billing, and one clone, svc, under
# src/ holding src/queue/worker.ts (defining runJob and class Mailer { send }).
make_repo() {
    cd "$TEST_DIR" || return 1
    git init -q -b main .
    git config user.email t@example.com; git config user.name t; git config commit.gpgsign false
    mkdir -p scripts knowledge/health knowledge/billing src/svc/src/queue src/svc/conf
    cp "$SCRIPTS_DIR/code-refs.py" scripts/
    printf '/src/\n' > .gitignore
    printf '{"sources":[{"tool":"github","repos":[{"org":"Org","repo":"svc","paths":["."]},{"org":"Org","repo":"ghost","paths":["web/app"]}]}]}\n' > knowledge/health/sources.json
    (cd src/svc && git init -q -b main . && git config user.email t@example.com && git config user.name t \
        && git config commit.gpgsign false \
        && printf 'export function runJob() {}\nclass Mailer { send() {} }\n' > src/queue/worker.ts \
        && printf 'a: 1\n' > conf/app.yaml && git add -A && GIT_COMMITTER_DATE="2026-01-02T00:00:00" git commit -qm init --date="2026-01-02T00:00:00")
    printf '# Health\n' > knowledge/health/README.md
    printf '# Billing\n' > knowledge/billing/README.md
    git add -A && git commit -qm base
}

report() { python3 scripts/code-refs.py "$@" 2>&1; }

test_path_that_exists_is_not_reported() {
    make_repo || return 1
    printf 'The worker is `src/queue/worker.ts`, by suffix `queue/worker.ts` and `svc/src/queue/worker.ts` and `conf/app.yaml`.\n' > knowledge/health/a.md
    git add -A; local out; out="$(report .)" || return 1
    assert_not_contains "$out" "missing path" || return 1
    assert_contains "$out" "found: 4" || return 1
    assert_contains "$out" "svc  2026-01-02" "the clone's last commit date"
}

test_gone_path_is_reported_with_clone_dates() {
    make_repo || return 1
    printf '# A\n\nLine two.\nThe job is in `src/queue/gone.ts`.\n' > knowledge/health/a.md
    git add -A; local out; out="$(report .)" || return 1
    assert_contains "$out" "knowledge/health/a.md:4  missing path  src/queue/gone.ts  (looked in: svc@2026-01-02" || return 1
    assert_contains "$out" "missing: 1"
}

test_symbol_present_and_absent() {
    make_repo || return 1
    cat > knowledge/health/lookups.md <<'MD'
# Lookups

`runJob` in `src/queue/worker.ts` of `Org/svc`.
`Mailer::send()` in `src/queue/worker.ts` of `Org/svc`.
`vanished` in `src/queue/worker.ts` of `Org/svc`.
`Mailer::bounce()` in `src/queue/worker.ts` of `Org/svc`.
MD
    git add -A; local out; out="$(report .)" || return 1
    assert_contains "$out" "knowledge/health/lookups.md:5  symbol not in file  vanished  src/queue/worker.ts" || return 1
    assert_contains "$out" "knowledge/health/lookups.md:6  symbol not in file  Mailer::bounce()" || return 1
    assert_not_contains "$out" "lookups.md:3" || return 1
    assert_not_contains "$out" "lookups.md:4" || return 1
    assert_contains "$out" "symbols missing: 2"
}

test_repo_without_clone_is_not_checked() {
    make_repo || return 1
    cat > knowledge/health/a.md <<'MD'
The page is `web/app/page.php` in `Org/ghost`.
Named by prefix: `ghost/lib/x.php`.
Declared by the domain's sources.json: `web/app/other.php`.
MD
    git add -A; local out; out="$(report .)" || return 1
    assert_not_contains "$out" "missing path" || return 1
    assert_contains "$out" "not checked, no clone: 3" || return 1
    assert_contains "$out" "no clone for: ghost (3)"
}

test_what_is_not_a_code_reference_is_left_out() {
    make_repo || return 1
    cat > knowledge/health/a.md <<'MD'
Own files: `scripts/validate-exobrain.sh`, `knowledge/health/x.md`, `groups/g/a.json`, `tools/x/y.py`.
A URL `https://example.com/a/b.ts`, a host `cdn.example.com/x.js`, a glob `src/**/*.ts`, a placeholder `src/<name>/x.ts`, `src/{a,b}.ts`.
(Source: PR Org/svc#123) and a PR link [Org/svc#5](https://github.com/Org/svc/pull/5).
Bare `worker.ts`, absolute `/etc/x/y.yaml`, home `~/src/x/y.py`, relative `./a/b.ts`, a dir `src/queue/`.
Generated `logs/out.json`.
Removed since: `src/queue/old.ts` was deleted last year.
```
`src/queue/in-fence.ts`
```
MD
    mkdir -p knowledge/health/_raw knowledge/health/_meta
    printf 'Raw `src/queue/raw.ts`.\n' > knowledge/health/_raw/a.md
    printf 'Hist `src/queue/hist.ts`.\n' > knowledge/health/history-2026.md
    printf 'Hist `src/queue/tl.ts`.\n' > knowledge/health/TIMELINE.md
    printf 'Src `src/queue/src.ts`.\n' > knowledge/health/_meta/sources.md
    git add -A; local out; out="$(report .)" || return 1
    assert_not_contains "$out" "missing path" || return 1
    assert_contains "$out" "references checked: 0" || return 1
    assert_contains "$out" "left out, line says the code is gone on purpose: 1"
}

test_exobrain_and_harness_domains_are_not_read() {
    make_repo || return 1
    mkdir -p knowledge/exobrain knowledge/harness-engineering
    printf 'Own `lib/x/y.ts`.\n' > knowledge/exobrain/a.md
    printf 'Own `lib/x/y.ts`.\n' > knowledge/harness-engineering/a.md
    git add -A; local out; out="$(report .)" || return 1
    assert_not_contains "$out" "missing path"
}

test_domain_flag_limits_the_scan() {
    make_repo || return 1
    printf 'Gone `src/a/one.ts`.\n' > knowledge/health/a.md
    printf 'Gone `src/b/two.ts`.\n' > knowledge/billing/a.md
    git add -A
    local all one; all="$(report .)"; one="$(report --domain billing .)"
    assert_contains "$all" "one.ts" || return 1
    assert_contains "$all" "two.ts" || return 1
    assert_not_contains "$one" "one.ts" || return 1
    assert_contains "$one" "two.ts"
}

test_json_and_exit_status() {
    make_repo || return 1
    printf 'Gone `src/a/one.ts`.\n' > knowledge/health/a.md
    git add -A
    local out; out="$(python3 scripts/code-refs.py --json .)" || { echo "exit $?"; return 1; }
    assert_contains "$out" '"kind": "missing path"' || return 1
    assert_contains "$out" '"svc": "2026-01-02"'
}

for t in $(declare -F | awk '{print $3}' | grep '^test_'); do run_test "$t" "$t"; done

echo; echo "$TESTS_PASSED/$TESTS_RUN passed"
[[ $TESTS_FAILED -eq 0 ]]
