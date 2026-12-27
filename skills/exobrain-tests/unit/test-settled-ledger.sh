#!/usr/bin/env bash
# covers: scripts/settled-ledger.py — the settled-ledger entries a domain's curator has not marked as read: an entry with no mark, one the curator verified, a mark by someone who is not the curator, an item that is no entry, the --curator, --domain and --all filters, a domain that does not exist
# test-settled-ledger.sh — tests for scripts/settled-ledger.py. Each test builds a small
# made-up tree (a garden, a workshop) in a temp dir and runs the script with --root on it:
# no real ledger, no agent, no network.
#
#   skills/exobrain-tests/unit/test-settled-ledger.sh            # run all
#   skills/exobrain-tests/unit/test-settled-ledger.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
LEDGER="$REPO_DIR/scripts/settled-ledger.py"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-58s${RESET} " "$name"
    TEST_DIR="$(cd "$(mktemp -d)" && pwd -P)"
    ( set -e; "$@" ) >"$TEST_DIR/.out" 2>&1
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
has()  { grep -qF -- "$2" "$1" || { cat "$1"; die "$1 lacks: $2"; }; }
lacks() { ! grep -qF -- "$2" "$1" || { cat "$1"; die "$1 has: $2"; }; }
eq() { [[ "$1" == "$2" ]] || die "${3:-value}: got '$1', expected '$2'"; }

# Two domains with a ledger each (garden, curated by ana; workshop, by ben) and one without.
make_tree() {
    local r="$TEST_DIR/repo"
    mkdir -p "$r/knowledge/garden/_meta" "$r/knowledge/workshop/_meta" "$r/knowledge/pantry"
    printf -- '---\nname: garden\ncurator: ana\nsummary: The garden.\n---\n\n# Garden\n' >"$r/knowledge/garden/README.md"
    printf -- '---\nname: workshop\ncurator: ben\nsummary: The workshop.\n---\n\n# Workshop\n' >"$r/knowledge/workshop/README.md"
    printf -- '---\nname: pantry\ncurator: ana\nsummary: The pantry.\n---\n\n# Pantry\n' >"$r/knowledge/pantry/README.md"
    cat >"$r/knowledge/garden/_meta/settled.md" <<'MD'
# Settled conflicts

- **2026-12-01, the north bed.** Kept: neither. Removed: "4 m long" (`beds.md`) and "6 m long" (`layout.md`). Why: nothing dates either. By: agent.
- **2026-12-02, the water butt.** Kept: dry twice in 11 weeks. Removed: "rarely runs dry" (`watering.md`). Why: the log. By: agent. Verified: ana, 2026-12-05.
- **2026-12-03, the gate.** Kept: locked at dusk. Removed: "never locked" (`layout.md`). Why: the notice on the gate. By: agent. Verified: ben, 2026-12-06.
MD
    cat >"$r/knowledge/workshop/_meta/settled.md" <<'MD'
# Settled conflicts

- **2026-12-04, the lathe.** Kept: serviced in March. Removed: "serviced in May" (`tools.md`). Why: the invoice. By: ben.
- a note that is no entry
MD
    echo "$r"
}

test_lists_what_the_curator_has_not_verified() {
    local r; r="$(make_tree)"
    python3 "$LEDGER" --root "$r" >"$TEST_DIR/o"; eq "$?" 0 "exit"
    has "$TEST_DIR/o" "garden (curator: ana): 2 of 3 not verified"
    has "$TEST_DIR/o" "2026-12-01, the north bed."
    has "$TEST_DIR/o" 'Removed: "4 m long" (`beds.md`)'
    lacks "$TEST_DIR/o" "the water butt"
    has "$TEST_DIR/o" "workshop (curator: ben): 2 of 2 not verified"
    has "$TEST_DIR/o" "settled-ledger: 4 of 5 entries not verified, in 2 domains"
    lacks "$TEST_DIR/o" "pantry"
}

test_a_mark_by_someone_else_does_not_count() {
    local r; r="$(make_tree)"
    python3 "$LEDGER" --root "$r" >"$TEST_DIR/o"
    has "$TEST_DIR/o" "2026-12-03, the gate. Marked by ben, who is not the curator."
}

test_an_item_that_is_no_entry_is_listed_as_unreadable() {
    local r; r="$(make_tree)"
    python3 "$LEDGER" --root "$r" >"$TEST_DIR/o"
    has "$TEST_DIR/o" "unreadable entry: a note that is no entry"
}

test_all_prints_verified_entries_too() {
    local r; r="$(make_tree)"
    python3 "$LEDGER" --root "$r" --all >"$TEST_DIR/o"
    has "$TEST_DIR/o" "2026-12-02, the water butt. Verified."
    has "$TEST_DIR/o" "garden (curator: ana): 2 of 3 not verified"
}

test_curator_keeps_that_curators_domains() {
    local r; r="$(make_tree)"
    python3 "$LEDGER" --root "$r" --curator ben >"$TEST_DIR/o"
    has "$TEST_DIR/o" "workshop (curator: ben)"
    lacks "$TEST_DIR/o" "garden"
    has "$TEST_DIR/o" "settled-ledger: 2 of 2 entries not verified, in 1 domain"
}

test_domain_keeps_one_domain() {
    local r; r="$(make_tree)"
    python3 "$LEDGER" --root "$r" --domain garden >"$TEST_DIR/o"
    has "$TEST_DIR/o" "garden (curator: ana)"
    lacks "$TEST_DIR/o" "workshop"
}

test_nothing_left_says_so() {
    local r; r="$(make_tree)"
    printf -- '# Settled conflicts\n\n- **2026-12-02, the water butt.** Kept: twice. Removed: "rarely" (`watering.md`). Why: the log. By: agent. Verified: ana, 2026-12-05.\n' >"$r/knowledge/garden/_meta/settled.md"
    python3 "$LEDGER" --root "$r" --domain garden >"$TEST_DIR/o"; eq "$?" 0 "exit"
    eq "$(cat "$TEST_DIR/o")" "settled-ledger: 0 of 1 entries not verified" "output"
}

test_an_entry_in_a_fenced_example_is_not_counted() {
    local r; r="$(make_tree)"
    printf -- '# Settled conflicts\n\n```markdown\n- **2026-12-09, an example.** Kept: a. Removed: "b". Why: c. By: agent.\n```\n' >"$r/knowledge/garden/_meta/settled.md"
    python3 "$LEDGER" --root "$r" --domain garden >"$TEST_DIR/o"
    eq "$(cat "$TEST_DIR/o")" "settled-ledger: 0 of 0 entries not verified" "output"
}

test_a_domain_that_does_not_exist_is_a_usage_error() {
    local r; r="$(make_tree)"
    python3 "$LEDGER" --root "$r" --domain orchard >"$TEST_DIR/o" 2>&1 && die "exit 0 on an unknown domain"
    eq "$(python3 "$LEDGER" --root "$r" --domain orchard >/dev/null 2>&1; echo $?)" 2 "exit"
    has "$TEST_DIR/o" "no domain named orchard"
}

test_it_changes_no_file() {
    local r; r="$(make_tree)"
    local before; before="$(cat "$r"/knowledge/*/_meta/settled.md | shasum)"
    python3 "$LEDGER" --root "$r" --all >/dev/null
    eq "$(cat "$r"/knowledge/*/_meta/settled.md | shasum)" "$before" "ledgers"
}

run_test "lists what the curator has not verified"          test_lists_what_the_curator_has_not_verified
run_test "a mark by someone else does not count"            test_a_mark_by_someone_else_does_not_count
run_test "an item that is no entry is listed as unreadable" test_an_item_that_is_no_entry_is_listed_as_unreadable
run_test "--all prints verified entries too"                test_all_prints_verified_entries_too
run_test "--curator keeps that curator's domains"           test_curator_keeps_that_curators_domains
run_test "--domain keeps one domain"                        test_domain_keeps_one_domain
run_test "nothing left says so"                             test_nothing_left_says_so
run_test "an entry in a fenced example is not counted"      test_an_entry_in_a_fenced_example_is_not_counted
run_test "a domain that does not exist is a usage error"    test_a_domain_that_does_not_exist_is_a_usage_error
run_test "it changes no file"                               test_it_changes_no_file

echo
if [[ $TESTS_FAILED -eq 0 ]]; then
    printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
else
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" "${FAILURES[*]+"${FAILURES[*]}"}"
    exit 1
fi
