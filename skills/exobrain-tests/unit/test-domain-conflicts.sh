#!/usr/bin/env bash
# covers: scripts/domain-conflicts.py — when the intake gate reads and when it has nothing to read, what it asks of the change read (the merge base, every domain, no pace), a conflict printed as its question with items that share a line shown as one, findings settled by word and kept settled when a later read renames them, the read kept beside the change and read again when the pages change, a read that did not answer, a machine with no agent CLI
# test-domain-conflicts.sh — tests for scripts/domain-conflicts.py with a stand-in for
# scripts/knowledge-reads.py: the stand-in records its arguments and writes the outbox and
# the run record a test prepared, so no model is called. Each test builds a small made-up
# tree (a garden, a workshop) in a temp dir — no real pages, no agent, no network.
#
#   skills/exobrain-tests/unit/test-domain-conflicts.sh            # run all
#   skills/exobrain-tests/unit/test-domain-conflicts.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"   # unit→exobrain-tests→skills→root
GATE="$REPO_DIR/scripts/domain-conflicts.py"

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

GIT=(git -c user.email=t@example.test -c user.name=test)

# A synthetic instance on `main` with two domains and a stand-in reader, and a branch
# `work` checked out. The stand-in logs its arguments to $TEST_DIR/reader.log and copies
# $TEST_DIR/outbox.json and $TEST_DIR/run.json (when the test wrote them) into --out.
make_repo() {
    local r="$TEST_DIR/repo"
    mkdir -p "$r/knowledge/garden/_meta" "$r/knowledge/workshop" "$r/scripts"
    printf '# Garden\n\nThe greenhouse Fernhill stands by the east wall.\n' >"$r/knowledge/garden/README.md"
    printf '# Workshop\n\nSeed orders for Fernhill are paid each April.\n' >"$r/knowledge/workshop/README.md"
    printf 'tmp/\n' >"$r/.gitignore"
    cat >"$r/scripts/knowledge-reads.py" <<EOF
#!/usr/bin/env python3
import shutil, sys, pathlib
a = sys.argv[1:]
open("$TEST_DIR/reader.log", "a").write(" ".join(a) + "\n")
out = pathlib.Path(a[a.index("--out") + 1]); out.mkdir(parents=True, exist_ok=True)
if "--skip-ids" in a:
    shutil.copy(a[a.index("--skip-ids") + 1], "$TEST_DIR/skip-ids")
for name in ("outbox.json", "run.json"):
    src = pathlib.Path("$TEST_DIR") / name
    if src.exists():
        shutil.copy(src, out / name)
EOF
    git -C "$r" init -q -b main
    "${GIT[@]}" -C "$r" add -A
    "${GIT[@]}" -C "$r" commit -q -m base
    git -C "$r" switch -q -c work
    : >"$TEST_DIR/reader.log"
    echo "$r"
}

# change <repo> <path> <text> — one more commit on the branch.
change() {
    mkdir -p "$(dirname "$1/$2")"; printf '%s\n' "$3" >>"$1/$2"
    "${GIT[@]}" -C "$1" add -A; "${GIT[@]}" -C "$1" commit -q -m "change $2"
}

# reply <run fields as JSON> <items as JSON> — what the stand-in reader leaves.
reply() {
    python3 - "$TEST_DIR" "$1" "$2" <<'PY'
import json, sys
d, run, items = sys.argv[1], json.loads(sys.argv[2]), json.loads(sys.argv[3])
run = dict({"calls": 3, "dollars": 0.42, "lost": 0, "stopped": None, "undecided": 0, "counts": {"skipped_ids": 0}}, **run)
json.dump({"run": run, "items": items}, open(d + "/outbox.json", "w"))
json.dump(run, open(d + "/run.json", "w"))
PY
}

Q1='{"id": "aaaaaaaaaaaaaaaa", "keys": ["k-new", "k-old"], "type": "question", "ask": "everyone", "domain": "garden",
     "question": "Where does Fernhill stand?", "answers": [{"label": "East wall", "change": "The new line goes."}, {"label": "West wall", "change": "The old line goes."}],
     "lines": [{"file": "knowledge/garden/README.md", "line": 4, "text": "Fernhill stands by the west wall."}, {"file": "knowledge/garden/README.md", "line": 3, "text": "The greenhouse Fernhill stands by the east wall."}]}'
Q2='{"id": "bbbbbbbbbbbbbbbb", "keys": ["k-new", "k-other"], "type": "question", "ask": "everyone", "domain": "workshop",
     "question": "Which wall is Fernhill on?", "answers": [{"label": "East", "change": "x"}, {"label": "West", "change": "y"}],
     "lines": [{"file": "knowledge/garden/README.md", "line": 4, "text": "Fernhill stands by the west wall."}, {"file": "knowledge/workshop/README.md", "line": 5, "text": "Fernhill, east wall."}]}'
F3='{"id": "cccccccccccccccc", "keys": ["k-april"], "type": "fix", "ask": "everyone", "domain": "workshop",
     "question": "Change the month seed orders are paid?", "answers": [{"label": "Yes, change it", "change": "May"}, {"label": "No, leave it", "change": "nothing"}],
     "change": {"wrong": [{"file": "knowledge/workshop/README.md", "line": 3, "text": "Seed orders for Fernhill are paid each April."}], "correction": "May", "ground": "paper",
                "settled_by": [{"file": "knowledge/workshop/README.md", "line": 4, "text": "Seed orders are paid each May (invoice 12)."}]}}'

gate() { (cd "$1" && shift && KNOWLEDGE_READS_CLAUDE_BIN=true python3 "$GATE" "$@"); }

test_nothing_to_read_calls_no_reader() {
    local r; r="$(make_repo)"
    change "$r" notes.md "a note outside the knowledge folder"
    gate "$r" main >"$TEST_DIR/o" || die "no domain page changed: should pass"
    has "$TEST_DIR/o" "nothing to read: the change adds or changes no page under knowledge/"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 0 "reader calls"
    # a change the read takes no line of (a raw capture): the reader says so with no call
    change "$r" knowledge/garden/_raw/scan.md "a capture"
    reply '{"calls": 0, "dollars": 0}' '[]'
    gate "$r" main >"$TEST_DIR/o" || die "a raw capture alone: should pass"
    has "$TEST_DIR/o" "nothing to read: no line changed on a page the read takes"
}

test_a_page_whose_name_git_quotes_is_read() {
    local r; r="$(make_repo)"
    change "$r" "knowledge/garden/café plan.md" "Fernhill stands by the west wall."
    reply '{}' '[]'
    gate "$r" main >"$TEST_DIR/o" || die "no conflict: should pass"
    lacks "$TEST_DIR/o" "nothing to read"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 1 "reader calls"
    # And the real reader finds its lines.
    eq "$(python3 -c "
import importlib.util, sys
s = importlib.util.spec_from_file_location('kr', '$REPO_DIR/scripts/knowledge-reads.py'); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
print({f: sorted(l) for f, l in m.changed_lines('$r', 'main', 'work').items()})")" "{'knowledge/garden/café plan.md': [1]}" "changed lines"
}

test_asks_the_change_read_of_every_domain_since_the_merge_base() {
    local r; r="$(make_repo)"
    change "$r" knowledge/garden/README.md "Fernhill stands by the west wall."
    local mb; mb="$(git -C "$r" rev-parse main)"
    # main moves on after the branch was cut: the read still starts at the merge base
    git -C "$r" switch -q main; change "$r" knowledge/workshop/README.md "A later main line."; git -C "$r" switch -q work
    reply '{}' '[]'
    gate "$r" main >"$TEST_DIR/o" || die "no item: should pass"
    has "$TEST_DIR/o" "no conflict found: 1 pages read against every domain (3 calls, \$0.42)"
    has "$TEST_DIR/reader.log" "run --root $r --since $mb --kinds change --domains garden,workshop --no-pace --budget 20.0 --minutes 30.0 --out $r/tmp/domain-conflicts/"
    EXOBRAIN_CONFLICTS_BUDGET=3 gate "$r" main --minutes 5 >/dev/null
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 1 "the kept read is used: reader calls"
}

test_a_conflict_is_printed_as_its_question_and_blocks() {
    local r; r="$(make_repo)"
    change "$r" knowledge/garden/README.md "Fernhill stands by the west wall."
    reply '{}' "[$Q1, $Q2, $F3]"
    local rc=0; gate "$r" main >"$TEST_DIR/o" || rc=$?
    eq "$rc" 1 "exit code"
    has "$TEST_DIR/o" "domain-conflicts: 2 conflicts between what this change adds and what the pages say (1 pages read, 3 calls, \$0.42)"
    # two items that flag the same changed line are one conflict, under both ids
    has "$TEST_DIR/o" "1. [aaaaaaaaaaaaaaaa,bbbbbbbbbbbbbbbb] garden"
    has "$TEST_DIR/o" "   Where does Fernhill stand?"
    has "$TEST_DIR/o" "     - East wall: The new line goes."
    has "$TEST_DIR/o" "   knowledge/garden/README.md:4  Fernhill stands by the west wall."
    has "$TEST_DIR/o" "   knowledge/workshop/README.md:5  Fernhill, east wall."
    has "$TEST_DIR/o" "   also asked as [bbbbbbbbbbbbbbbb]: Which wall is Fernhill on?"
    eq "$(grep -c 'README.md:4  Fernhill stands by the west wall' "$TEST_DIR/o")" 1 "a shared line is shown once"
    # a fix waiting for a yes blocks too, with the lines that settle it
    has "$TEST_DIR/o" "2. [cccccccccccccccc] workshop"
    has "$TEST_DIR/o" "   knowledge/workshop/README.md:4  Seed orders are paid each May (invoice 12)."
    has "$TEST_DIR/o" '--conflict-settled "<id>[,<id>…]: <reason>"'
    has "$TEST_DIR/o" "tmp/domain-conflicts/"
}

test_settled_findings_are_dropped() {
    local r; r="$(make_repo)"
    change "$r" knowledge/garden/README.md "Fernhill stands by the west wall."
    reply '{}' "[$Q1, $Q2, $F3]"
    local rc=0
    gate "$r" main --settled "aaaaaaaaaaaaaaaa, bbbbbbbbbbbbbbbb: the east wall line is history" >"$TEST_DIR/o" || rc=$?
    eq "$rc" 1 "one conflict left: exit code"
    has "$TEST_DIR/o" "1 conflict between"
    has "$TEST_DIR/o" "2 settled by the author"
    lacks "$TEST_DIR/o" "Where does Fernhill stand?"
    # a fresh read is told which ids to skip before it decides them
    eq "$(sort "$TEST_DIR/skip-ids" | tr '\n' ' ')" "aaaaaaaaaaaaaaaa bbbbbbbbbbbbbbbb " "skip ids"
    gate "$r" main --settled "aaaaaaaaaaaaaaaa,bbbbbbbbbbbbbbbb: history" --settled "cccccccccccccccc: the invoice is a draft" >"$TEST_DIR/o" \
        || die "every finding settled: should pass"
    has "$TEST_DIR/o" "no conflict found"
    has "$TEST_DIR/o" "3 findings settled by the author"
    # the pages change and the next read gives the settled finding another id over the same lines: it
    # stays settled while the author still names it, and a finding on another line does not
    change "$r" knowledge/workshop/README.md "Seed orders are paid each May (invoice 12)."
    local q1b="${Q1/aaaaaaaaaaaaaaaa/dddddddddddddddd}" q2b="${Q2/bbbbbbbbbbbbbbbb/eeeeeeeeeeeeeeee}"
    q2b="${q2b/\"k-other\"/\"k-third\"}"
    reply '{}' "[$q1b, $q2b]"
    rc=0; gate "$r" main --settled "aaaaaaaaaaaaaaaa: history" >"$TEST_DIR/o" || rc=$?
    eq "$rc" 1 "a finding on a line never settled: exit code"
    has "$TEST_DIR/o" "1 conflict between"
    has "$TEST_DIR/o" "1. [eeeeeeeeeeeeeeee] workshop"
    lacks "$TEST_DIR/o" "dddddddddddddddd"
    rc=0; gate "$r" main >"$TEST_DIR/o" || rc=$?
    eq "$rc" 1 "no longer named by the author: exit code"
    has "$TEST_DIR/o" "1. [dddddddddddddddd,eeeeeeeeeeeeeeee] garden"
    # a value that names no id or no reason is a usage error, not a pass and not a conflict
    for bad in "no id here" "aaaaaaaaaaaaaaaa" "aaaaaaaaaaaaaaaa:  " "short: reason"; do
        rc=0; gate "$r" main --settled "$bad" >"$TEST_DIR/o" 2>&1 || rc=$?
        eq "$rc" 2 "--settled '$bad': exit code"
    done
}

test_the_read_is_kept_until_the_pages_change() {
    local r; r="$(make_repo)"
    change "$r" knowledge/garden/README.md "Fernhill stands by the west wall."
    reply '{}' "[$Q1]"
    gate "$r" main >/dev/null && die "a conflict should block"
    gate "$r" main >/dev/null && die "a conflict should block again"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 1 "same pages: reader calls"
    # a commit that changes no page of a domain does not make the read stale
    change "$r" notes.md "a note"
    gate "$r" main >/dev/null && die "a conflict should still block"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 1 "a change outside the knowledge folder: reader calls"
    # the pages change: the read runs again, on the pages as they now stand
    change "$r" knowledge/garden/README.md "Fernhill was moved west in 2025."
    reply '{}' '[]'
    gate "$r" main >"$TEST_DIR/o" || die "the settled pages should pass"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 2 "changed pages: reader calls"
    has "$TEST_DIR/o" "no conflict found"
}

# A base that moved without touching the folder, taken into the branch, keeps the read.
test_a_base_that_moved_outside_the_pages_keeps_the_read() {
    local r work; r="$(make_repo)"
    change "$r" knowledge/garden/README.md "Fernhill stands by the west wall."
    reply '{}' "[$Q1]"
    gate "$r" main >/dev/null && die "a conflict should block"
    work="$(git -C "$r" rev-parse --abbrev-ref HEAD)"
    git -C "$r" switch -q main; change "$r" notes.md "a note on main"; git -C "$r" switch -q "$work"
    git -C "$r" -c user.name=t -c user.email=t@t.test merge -q --no-edit main
    gate "$r" main >/dev/null && die "a conflict should still block"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 1 "the base moved outside the pages: reader calls"
    # the base moves inside the folder: the read runs again
    git -C "$r" switch -q main; change "$r" knowledge/workshop/README.md "Seed orders are paid each May."; git -C "$r" switch -q "$work"
    git -C "$r" -c user.name=t -c user.email=t@t.test merge -q --no-edit main
    gate "$r" main >/dev/null && die "a conflict should still block"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 2 "the base moved inside the pages: reader calls"
}

test_a_read_that_did_not_answer_is_not_a_pass_and_is_not_kept() {
    local r; r="$(make_repo)"
    change "$r" knowledge/garden/README.md "Fernhill stands by the west wall."
    local rc
    reply '{"lost": 1}' '[]'
    rc=0; gate "$r" main >"$TEST_DIR/o" || rc=$?
    eq "$rc" 3 "a lost call: exit code"; has "$TEST_DIR/o" "the read did not answer in full: a call was lost"
    reply '{"stopped": "budget"}' '[]'
    rc=0; gate "$r" main >"$TEST_DIR/o" || rc=$?
    eq "$rc" 3 "a stop at the budget: exit code"; has "$TEST_DIR/o" "it stopped at the budget"
    reply '{"undecided": 2}' '[]'
    rc=0; gate "$r" main >"$TEST_DIR/o" || rc=$?
    eq "$rc" 3 "an undecided flag: exit code"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 3 "an incomplete read is read again: reader calls"
    # conflicts found by a read that also lost a call: they block, and the read is not kept
    reply '{"lost": 1}' "[$Q1]"
    rc=0; gate "$r" main >"$TEST_DIR/o" || rc=$?
    eq "$rc" 1 "conflicts and a lost call: exit code"; has "$TEST_DIR/o" "more may be found"
    reply '{}' '[]'
    gate "$r" main >/dev/null || die "the whole read should pass"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 5 "reader calls in all"
    # a reader that leaves no outbox
    change "$r" knowledge/garden/README.md "One more line."
    rm -f "$TEST_DIR/outbox.json" "$TEST_DIR/run.json"
    rc=0; gate "$r" main >"$TEST_DIR/o" || rc=$?
    eq "$rc" 3 "no outbox: exit code"; has "$TEST_DIR/o" "left no outbox"
}

test_what_it_cannot_start_on() {
    local r; r="$(make_repo)"
    change "$r" knowledge/garden/README.md "Fernhill stands by the west wall."
    local rc
    rc=0; gate "$r" no-such-ref >"$TEST_DIR/o" 2>&1 || rc=$?
    eq "$rc" 4 "no base: exit code"; has "$TEST_DIR/o" "could not start: no merge base"
    # no agent CLI on this machine: nothing is read, and the exit code says so
    rc=0; (cd "$r" && KNOWLEDGE_READS_CLAUDE_BIN="$TEST_DIR/no-such-cli" python3 "$GATE" main) >"$TEST_DIR/o" || rc=$?
    eq "$rc" 5 "no agent CLI: exit code"; has "$TEST_DIR/o" "nothing was read: this machine has no"
    eq "$(wc -l <"$TEST_DIR/reader.log" | tr -d ' ')" 0 "reader calls"
    # a checkout with no knowledge folder has nothing to read
    local bare="$TEST_DIR/bare"; mkdir -p "$bare"; git -C "$bare" init -q -b main
    printf 'x\n' >"$bare/a.md"; "${GIT[@]}" -C "$bare" add -A; "${GIT[@]}" -C "$bare" commit -q -m base
    gate "$bare" main >"$TEST_DIR/o" || die "no knowledge folder: should pass"
    has "$TEST_DIR/o" "nothing to read: this checkout holds no knowledge folder"
}

run_test nothing_to_read_calls_no_reader                  test_nothing_to_read_calls_no_reader
run_test a_page_whose_name_git_quotes_is_read             test_a_page_whose_name_git_quotes_is_read
run_test asks_the_change_read_of_every_domain             test_asks_the_change_read_of_every_domain_since_the_merge_base
run_test a_conflict_is_printed_as_its_question            test_a_conflict_is_printed_as_its_question_and_blocks
run_test settled_findings_are_dropped                     test_settled_findings_are_dropped
run_test the_read_is_kept_until_the_pages_change          test_the_read_is_kept_until_the_pages_change
run_test a_base_that_moved_outside_the_pages_keeps_it    test_a_base_that_moved_outside_the_pages_keeps_the_read
run_test a_read_that_did_not_answer_is_not_a_pass         test_a_read_that_did_not_answer_is_not_a_pass_and_is_not_kept
run_test what_it_cannot_start_on                          test_what_it_cannot_start_on

echo
if [[ $TESTS_FAILED -eq 0 ]]; then
    printf "${GREEN}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
else
    printf "${RED}%d/%d failed${RESET}: %s\n" "$TESTS_FAILED" "$TESTS_RUN" "${FAILURES[*]+"${FAILURES[*]}"}"
    exit 1
fi
