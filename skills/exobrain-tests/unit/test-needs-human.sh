#!/usr/bin/env bash
# covers: scripts/needs-human.py (settings, kinds, routing, take and add, the tried rule, a proposed answer, one open item a person, the daily cap, settling, an answer whose change is made later, the decision kind, line checks, the skip list, the lock) and the healthcheck's notes of items waiting and of answers not yet applied
# test-needs-human.sh — tests for the ledger of what waits for a person: the settings it
# checks, how an outbox is taken in and an item added from a session, the kinds table, how
# each item is routed, the item a person is asked next, settling an item once, and the
# check that a fix's lines still read as recorded. Hermetic: every test has its own
# settings file and ledger directory, and an invented two-member garden and workshop.
#
#   skills/exobrain-tests/unit/test-needs-human.sh            # run all
#   skills/exobrain-tests/unit/test-needs-human.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
NH="$REPO_DIR/scripts/needs-human.py"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-56s${RESET} " "$name"
    TEST_DIR="$(cd "$(mktemp -d)" && pwd -P)"
    export NEEDS_HUMAN_LOCAL="$TEST_DIR/local" NEEDS_HUMAN_NOW="2026-12-14T13:00:00-03:30"
    write_settings "$TEST_DIR/settings.json"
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
assert_contains() { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in output"; echo "$1"; return 1; }; }

nh() { python3 "$NH" --settings "$TEST_DIR/settings.json" "$@"; }
field() { nh get "$1" | jq -r "$2"; }
# The id scripts/knowledge-reads.py gives a finding on one line: the ledger's `add` has to give the same.
reads_id() { python3 - "$REPO_DIR/scripts/knowledge-reads.py" "$1" "$2" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("reads", sys.argv[1]); reads = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reads)
print(reads.item_id([{"file": sys.argv[2], "text": sys.argv[3].strip()}]))
PY
}
# The key of a line as scripts/knowledge-reads.py makes it: the ledger's own has to be the same,
# or a line a session flagged would be asked about again by the reads.
key() { python3 - "$REPO_DIR/scripts/knowledge-reads.py" "$1" "$2" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("reads", sys.argv[1]); reads = importlib.util.module_from_spec(spec)
spec.loader.exec_module(reads)
print(reads.line_key({"file": sys.argv[2], "text": sys.argv[3].strip()}))
PY
}

# ---------------------------------------------------------------------------
# Fixtures — an invented garden and workshop: Ines curates, Theo is asked his own facts.
# ---------------------------------------------------------------------------

write_settings() {
    cat > "$1" <<'JSON'
{"members": ["Ines", "Theo"], "curator": "Ines", "per_person_daily": 3}
JSON
}

# write_outbox <path> — one fix that names Theo, a question for Theo, a question for everyone, and one
# naming someone outside the members.
write_outbox() {
    cat > "$1" <<'JSON'
{"run": {"today": "2026-12-14", "commit": "abc1234", "did": ["change"], "calls": 6, "dollars": 1.5,
         "lost": 0, "stopped": null,
         "counts": {"flags": 4, "fixes": 1, "questions": 3, "none": 0, "gaps_counted": 0, "skipped_ids": 0}},
 "items": [
  {"id": "aaaaaaaaaaaaaaa1", "keys": ["aaaa00000001"], "type": "fix", "ask": "Theo", "domain": "garden",
   "question": "The beds page says the east bed is watered by hand; the irrigation log, dated later, says a drip line was laid. Change the beds page?",
   "answers": [{"label": "Yes, change it", "change": "the beds page gives a drip line from 2026-12-01"},
               {"label": "No, leave it", "change": "nothing"}],
   "tried": "The irrigation log is dated later than the beds page and names the drip line.",
   "change": {"wrong": [{"file": "knowledge/garden/beds.md", "line": 3, "text": "- East bed: watered by hand."}],
              "correction": "- East bed: drip line from 2026-12-01.", "ground": "later-dated",
              "settled_by": [{"file": "knowledge/garden/irrigation.md", "line": 2, "text": "- 2026-12-01: drip line laid in the east bed."}]}},
  {"id": "bbbbbbbbbbbbbbb2", "keys": ["bbbb00000002"], "type": "question", "ask": "theo", "domain": "workshop",
   "question": "Does the workshop still open on Saturday mornings?",
   "answers": [{"label": "Yes", "change": "nothing changes"}, {"label": "Moved to Sundays", "change": "the workshop opens on Sunday mornings"}],
   "tried": "The hours page and the rota disagree, and neither is dated.",
   "lines": [{"file": "knowledge/workshop/hours.md", "line": 7, "text": "- Open: Saturdays 9:00-12:00."}]},
  {"id": "ccccccccccccccc3", "keys": ["cccc00000003", "cccc00000033"], "type": "question", "ask": "everyone", "domain": "workshop",
   "question": "Who sharpens the lathe tools now?",
   "answers": [{"label": "Northside Tools", "change": "the lathe tools are sharpened by Northside Tools"},
               {"label": "Still done in house", "change": "nothing changes"}],
   "tried": "No page names who sharpens them since the old supplier closed.",
   "lines": [{"file": "knowledge/workshop/suppliers.md", "line": 4, "text": "- Sharpening: Edgewise Supply."}]},
  {"id": "ddddddddddddddd4", "keys": ["dddd00000004"], "type": "question", "ask": "Pat", "domain": "garden",
   "question": "Is the compost still collected on Mondays?",
   "answers": [{"label": "Yes", "change": "nothing changes"}, {"label": "No", "change": "the collection day is unknown"}],
   "tried": "The collection notice in the garden domain is two years old.",
   "lines": [{"file": "knowledge/garden/compost.md", "line": 2, "text": "- Collected on Mondays."}]}
 ]}
JSON
}

take_fixture() {
    write_outbox "$TEST_DIR/outbox.json"
    nh take "$TEST_DIR/outbox.json" --source reads
}

# seed_checkout — a checkout with the two pages an added item flags; prints its path.
seed_checkout() {
    local co="$TEST_DIR/checkout"
    mkdir -p "$co/knowledge/garden"
    printf '# Beds\n\n- East bed: watered by hand.\n- West bed: rain-fed.\n' > "$co/knowledge/garden/beds.md"
    printf '# Irrigation\n\n- 2026-12-01: drip line laid in the east bed.\n' > "$co/knowledge/garden/irrigation.md"
    echo "$co"
}

# ---------------------------------------------------------------------------
# Settings
# ---------------------------------------------------------------------------

test_settings_are_checked_and_printed() {
    assert_eq Ines "$(nh settings | jq -r .curator)" || return 1
    echo '{"members": ["Ines", "ines"], "curator": "Ines", "per_person_daily": 0}' > "$TEST_DIR/settings.json"
    local err; err="$(nh settings 2>&1)" && { echo "bad settings were accepted"; return 1; }
    assert_contains "$err" "members must not repeat a name" || return 1
    assert_contains "$err" "per_person_daily must be" || return 1
    echo '{"members": ["Ines"], "curator": "Cy", "per_person_daily": true}' > "$TEST_DIR/settings.json"
    err="$(nh settings 2>&1)" && { echo "bad settings were accepted"; return 1; }
    assert_contains "$err" "curator must be one of members" || return 1
    assert_contains "$err" "per_person_daily must be" || return 1
    rm "$TEST_DIR/settings.json"
    err="$(nh settings 2>&1)" && { echo "a missing settings file was accepted"; return 1; }
    assert_contains "$err" "unreadable"
}

test_the_repository_settings_are_valid() {
    python3 "$NH" --settings "$REPO_DIR/needs-human.json" settings >/dev/null
}

test_take_and_next_need_good_settings() {
    write_outbox "$TEST_DIR/outbox.json"
    echo '{"members": ["Ines"]}' > "$TEST_DIR/settings.json"
    if nh take "$TEST_DIR/outbox.json" --source reads 2>/dev/null; then echo "took an outbox under bad settings"; return 1; fi
    nh take "$TEST_DIR/outbox.json" --source reads --members Ines,Theo --curator Ines >/dev/null || { echo "flags did not override"; return 1; }
    if nh next Ines 2>/dev/null; then echo "next ran under bad settings"; return 1; fi
    assert_eq aaaaaaaaaaaaaaa1 "$(nh next Ines --per-person-daily 2 | jq -r .id)" "the flag overrides" || return 1
    if nh take "$TEST_DIR/outbox.json" --source reads --members Ines,Theo --curator Cy 2>/dev/null; then
        echo "a curator outside the members was taken"; return 1
    fi
}

test_people_come_from_the_settings_before_the_first_item() {
    local err; err="$(nh next Ines 2>&1 >/dev/null)"
    assert_contains "$err" "Ines has nothing queued" "an empty ledger knows the members" || return 1
    assert_eq Ines "$(nh counts | jq -r .curator)" "and the curator" || return 1
    assert_eq "[]" "$(nh open theo | jq -c .)" "open for a member, nothing yet" || return 1
    [[ ! -e "$TEST_DIR/local" ]] || { echo "a read before the first item created the ledger"; return 1; }
    take_fixture >/dev/null || return 1
    echo '{"members": ["Cy"], "curator": "Cy", "per_person_daily": 3}' > "$TEST_DIR/settings.json"
    assert_eq Ines "$(nh counts | jq -r .curator)" "once an outbox was taken, the ledger's own state wins"
}

# ---------------------------------------------------------------------------
# Take
# ---------------------------------------------------------------------------

test_take_routes_each_item_to_its_person() {
    local out; out="$(take_fixture)" || return 1
    assert_eq 4 "$(jq -r .taken <<<"$out")" "taken" || return 1
    assert_eq Ines "$(field aaaaaaaaaaaaaaa1 '.for')" "a fix goes to the curator, whoever it names" || return 1
    assert_eq Theo "$(field bbbbbbbbbbbbbbb2 '.for')" "a question goes to the member it names" || return 1
    assert_eq Ines "$(field ccccccccccccccc3 '.for')" "a question for everyone goes to the curator" || return 1
    assert_eq Ines "$(field ddddddddddddddd4 '.for')" "a non-member's question goes to the curator" || return 1
    assert_eq knowledge-fix "$(field aaaaaaaaaaaaaaa1 .kind)" "type fix is the knowledge-fix kind" || return 1
    assert_eq knowledge-question "$(field bbbbbbbbbbbbbbb2 .kind)" "type question is the knowledge-question kind" || return 1
    assert_eq reads "$(field bbbbbbbbbbbbbbb2 .source)" "the source is recorded" || return 1
    assert_eq queued "$(field aaaaaaaaaaaaaaa1 .status)" || return 1
    assert_eq 2026-12-14 "$(field aaaaaaaaaaaaaaa1 .found_on)" || return 1
    assert_eq later-dated "$(field aaaaaaaaaaaaaaa1 .change.ground)" "the kind's own fields are kept whole" || return 1
    [[ -f "$TEST_DIR/local/ledger.json" ]] || { echo "the ledger is not where NEEDS_HUMAN_LOCAL names"; return 1; }
    if nh take "$TEST_DIR/outbox.json" 2>/dev/null; then echo "take ran without --source"; return 1; fi
}

test_ledger_defaults_to_local_in_the_main_checkout() {
    local repo="$TEST_DIR/repo" wt="$TEST_DIR/repo--wt"
    mkdir -p "$repo/scripts"; cp "$NH" "$repo/scripts/"
    git -C "$repo" init -q && git -C "$repo" add -A && git -C "$repo" -c user.email=t@t -c user.name=t commit -qm x
    git -C "$repo" worktree add -q "$wt" -b side 2>/dev/null
    write_outbox "$TEST_DIR/outbox.json"
    ( unset NEEDS_HUMAN_LOCAL
      python3 "$wt/scripts/needs-human.py" --settings "$TEST_DIR/settings.json" take "$TEST_DIR/outbox.json" --source reads >/dev/null ) || return 1
    [[ -f "$repo/local/needs-human/ledger.json" ]] || { echo "a worktree's ledger is not in the main checkout's local/"; return 1; }
    [[ -f "$repo/local/needs-human/ledger.lock" ]] || { echo "no lock beside the ledger"; return 1; }
    [[ ! -e "$wt/local" ]] || { echo "the worktree got its own ledger"; return 1; }
}

test_take_drops_held_ids_and_reopens_stale() {
    take_fixture >/dev/null || return 1
    nh stale aaaaaaaaaaaaaaa1 --result "the page changed" >/dev/null || return 1
    nh decline ccccccccccccccc3 >/dev/null || return 1
    local out; out="$(nh take "$TEST_DIR/outbox.json" --source reads)" || return 1
    assert_eq 0 "$(jq -r .taken <<<"$out")" "taken" || return 1
    assert_eq 3 "$(jq -r .held <<<"$out")" "held" || return 1
    assert_eq 1 "$(jq -r .reopened <<<"$out")" "reopened" || return 1
    assert_eq queued "$(field aaaaaaaaaaaaaaa1 .status)" "the stale fix is queued again" || return 1
    assert_eq stale "$(field aaaaaaaaaaaaaaa1 '.history[0].status')" "its earlier state is kept" || return 1
    assert_eq declined "$(field ccccccccccccccc3 .status)" "a declined item stays declined"
}

test_take_rejects_malformed_items_and_keeps_the_rest() {
    cat > "$TEST_DIR/bad.json" <<'JSON'
{"run": {"today": "2026-12-14"}, "items": [
  {"id": "short", "type": "question", "question": "x", "tried": "t", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]},
  {"id": "eeeeeeeeeeeeeee5", "type": "fix", "question": "x", "tried": "t", "answers": [{"label": "Yes", "change": "y"}, {"label": "No", "change": "nothing"}], "change": {"correction": "z"}},
  {"id": "fffffffffffffff6", "type": "question", "ask": "Ines", "question": "Fine?", "tried": "t", "answers": [{"label": "Yes", "change": "nothing"}, {"label": "No", "change": "x"}]},
  "not an item"
]}
JSON
    local out; out="$(nh take "$TEST_DIR/bad.json" --source reads)" || return 1
    assert_eq 1 "$(jq -r .taken <<<"$out")" "taken" || return 1
    assert_eq 3 "$(jq -r '.rejected | length' <<<"$out")" "rejected" || return 1
    assert_eq short "$(jq -r '.rejected[0].id' <<<"$out")" "a refused item is named" || return 1
    assert_contains "$(jq -r '.rejected[1].why' <<<"$out")" "change.wrong" || return 1
    assert_eq "#3" "$(jq -r '.rejected[2].id' <<<"$out")" "an item with no id is named by its place" || return 1
    if nh get eeeeeeeeeeeeeee5 2>/dev/null; then echo "a refused item was still taken"; return 1; fi
    assert_eq fffffffffffffff6 "$(nh open | jq -r '.[].id')" "only the good item is open"
}

test_take_refuses_an_item_with_nothing_tried() {
    cat > "$TEST_DIR/tried.json" <<'JSON'
{"run": {"today": "2026-12-14"}, "items": [
  {"id": "eeeeeeeeeeeeeee5", "type": "question", "ask": "Ines", "question": "x?", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]},
  {"id": "eeeeeeeeeeeeeee6", "type": "question", "ask": "Ines", "question": "y?", "tried": "   ", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]},
  {"id": "eeeeeeeeeeeeeee7", "type": "question", "ask": "Ines", "question": "z?", "tried": ["a list"], "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]},
  {"id": "eeeeeeeeeeeeeee8", "type": "question", "ask": "Ines", "question": "w?", "tried": "The rota is undated.", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]}
]}
JSON
    local out; out="$(nh take "$TEST_DIR/tried.json" --source reads)" || return 1
    assert_eq 1 "$(jq -r .taken <<<"$out")" "only the item with tried is taken" || return 1
    assert_eq 3 "$(jq -r '[.rejected[] | select(.why | contains("tried"))] | length' <<<"$out")" "missing, blank and non-string tried are refused, named"
}

test_take_holds_answers_to_two_to_four() {
    cat > "$TEST_DIR/answers.json" <<'JSON'
{"run": {"today": "2026-12-14"}, "items": [
  {"id": "eeeeeeeeeeeeeee5", "type": "question", "question": "one?", "tried": "t", "answers": [{"label": "a", "change": "b"}]},
  {"id": "eeeeeeeeeeeeeee6", "type": "question", "question": "five?", "tried": "t", "answers": [{"label": "a", "change": ""}, {"label": "b", "change": ""}, {"label": "c", "change": ""}, {"label": "d", "change": ""}, {"label": "e", "change": ""}]},
  {"id": "eeeeeeeeeeeeeee7", "type": "question", "question": "four?", "tried": "t", "answers": [{"label": "a", "change": ""}, {"label": "b", "change": ""}, {"label": "c", "change": ""}, {"label": "d", "change": ""}]},
  {"id": "eeeeeeeeeeeeeee8", "type": "question", "question": "unlabelled?", "tried": "t", "answers": [{"label": " ", "change": "x"}, {"label": "b", "change": "y"}]}
]}
JSON
    local out; out="$(nh take "$TEST_DIR/answers.json" --source reads)" || return 1
    assert_eq 1 "$(jq -r .taken <<<"$out")" "taken" || return 1
    assert_eq "eeeeeeeeeeeeeee5 eeeeeeeeeeeeeee6 eeeeeeeeeeeeeee8" "$(jq -r '[.rejected[].id] | join(" ")' <<<"$out")"
}

test_take_refuses_an_unreadable_outbox() {
    echo "not json" > "$TEST_DIR/broken.json"
    if nh take "$TEST_DIR/broken.json" --source reads 2>/dev/null; then echo "an unreadable outbox was taken"; return 1; fi
    if nh take "$TEST_DIR/missing.json" --source reads 2>/dev/null; then echo "a missing outbox was taken"; return 1; fi
    echo '{"items": "none"}' > "$TEST_DIR/noitems.json"
    if nh take "$TEST_DIR/noitems.json" --source reads 2>/dev/null; then echo "an outbox with no items list was taken"; return 1; fi
}

test_take_refuses_bad_keys_and_keeps_extra_fields() {
    cat > "$TEST_DIR/keys.json" <<'JSON'
{"run": {"today": "2026-12-14", "counts": {"flags": 1, "something_new": 7}}, "items": [
  {"id": "eeeeeeeeeeeeeee5", "keys": ["not-hex"], "type": "question", "ask": "Ines", "question": "x?", "tried": "t", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]},
  {"id": "fffffffffffffff6", "keys": ["ffff00000006"], "type": "question", "ask": "Ines", "question": "y?", "tried": "t",
   "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}], "novel": {"kept": true}}
]}
JSON
    local out; out="$(nh take "$TEST_DIR/keys.json" --source reads)" || return 1
    assert_eq 1 "$(jq -r .taken <<<"$out")" "taken" || return 1
    assert_contains "$(jq -r '.rejected[0].why' <<<"$out")" "keys must be" || return 1
    assert_eq true "$(field fffffffffffffff6 .novel.kept)" "a field the ledger does not read is kept" || return 1
    nh sent fffffffffffffff6 >/dev/null && nh answer fffffffffffffff6 0 --result "settled" >/dev/null || return 1
    assert_eq true "$(field fffffffffffffff6 .novel.kept)" "and survives settling"
}

test_take_checks_a_proposed_answer() {
    local q='"type": "question", "ask": "Ines", "question": "Does the workshop open on Saturdays?", "tried": "t",
      "answers": [{"label": "Yes", "change": "nothing changes"}, {"label": "Sundays", "change": "it opens on Sundays"}]'
    local ev='[{"file": "knowledge/workshop/rota.md", "line": 3, "text": "- 2026-11-02: Sundays from this week."}]'
    cat > "$TEST_DIR/proposed.json" <<JSON
{"run": {"today": "2026-12-14"}, "items": [
  {"id": "eeeeeeeeeeeeeee1", $q, "proposed": {"answer": 1, "evidence": $ev, "why": "The rota is dated."}, "asked_of": "Theo"},
  {"id": "eeeeeeeeeeeeeee2", $q, "proposed": {"answer": 2, "evidence": $ev, "why": "w"}},
  {"id": "eeeeeeeeeeeeeee3", $q, "proposed": {"answer": true, "evidence": $ev, "why": "w"}},
  {"id": "eeeeeeeeeeeeeee4", $q, "proposed": {"answer": 0, "evidence": [], "why": "w"}},
  {"id": "eeeeeeeeeeeeeee5", $q, "proposed": {"answer": 0, "evidence": $ev, "why": " "}}
]}
JSON
    local out; out="$(nh take "$TEST_DIR/proposed.json" --source reads)" || return 1
    assert_eq 1 "$(jq -r .taken <<<"$out")" "taken" || return 1
    assert_eq "eeeeeeeeeeeeeee2 eeeeeeeeeeeeeee3 eeeeeeeeeeeeeee4 eeeeeeeeeeeeeee5" "$(jq -r '[.rejected[].id] | join(" ")' <<<"$out")" "refused" || return 1
    assert_contains "$(jq -r '.rejected[0].why' <<<"$out")" "proposed.answer must be the index of one of the 2 answers" || return 1
    assert_contains "$(jq -r '.rejected[2].why' <<<"$out")" "proposed.evidence" || return 1
    assert_eq "1 Theo Ines" "$(field eeeeeeeeeeeeeee1 '"\(.proposed.answer) \(.asked_of) \(.for)"')" "kept whole, routed by ask"
}

# ---------------------------------------------------------------------------
# Kinds
# ---------------------------------------------------------------------------

test_kinds_table_decides_what_is_taken_and_where_it_can_go() {
    cat > "$TEST_DIR/kinds.json" <<'JSON'
{"run": {"today": "2026-12-14"}, "items": [
  {"id": "eeeeeeeeeeeeeee5", "kind": "security", "question": "x?", "tried": "t", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]},
  {"id": "eeeeeeeeeeeeeee6", "type": "note", "question": "x?", "tried": "t", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]},
  {"id": "eeeeeeeeeeeeeee7", "kind": "knowledge-question", "for": "Theo", "question": "y?", "tried": "t", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}]},
  {"id": "eeeeeeeeeeeeeee8", "kind": "knowledge-question", "question": "z?", "tried": "t", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "d"}], "lines": [{"file": "x.md"}]},
  {"id": "eeeeeeeeeeeeeee9", "type": "fix", "question": "w?", "tried": "t", "answers": [{"label": "a", "change": "b"}, {"label": "c", "change": "nothing"}],
   "change": {"wrong": [{"file": "x.md", "line": 1, "text": "x"}], "correction": "   "}}
]}
JSON
    local out; out="$(nh take "$TEST_DIR/kinds.json" --source reads)" || return 1
    assert_eq 1 "$(jq -r .taken <<<"$out")" "taken" || return 1
    assert_contains "$(jq -r '.rejected[0].why' <<<"$out")" "kind is none of" "an unknown kind is refused" || return 1
    assert_contains "$(jq -r '.rejected[1].why' <<<"$out")" "kind is none of" "an unknown type is refused" || return 1
    assert_contains "$(jq -r '.rejected[2].why' <<<"$out")" "lines" "a question's lines are checked" || return 1
    assert_contains "$(jq -r '.rejected[3].why' <<<"$out")" "change.correction" "a fix needs a correction" || return 1
    assert_eq Theo "$(field eeeeeeeeeeeeeee7 '.for')" "an item may name its kind and person directly" || return 1
    take_fixture >/dev/null || return 1
    local err; err="$(nh stale bbbbbbbbbbbbbbb2 --result x 2>&1)" && { echo "a question went stale"; return 1; }
    assert_contains "$err" "never stale" || return 1
    assert_eq queued "$(field bbbbbbbbbbbbbbb2 .status)" "a refused move changes nothing" || return 1
    python3 - "$TEST_DIR/local/ledger.json" <<'PY'
import json, sys
p = sys.argv[1]; s = json.load(open(p))
s["items"]["bbbbbbbbbbbbbbb2"]["kind"] = "mystery"
json.dump(s, open(p, "w"))
PY
    err="$(nh decline bbbbbbbbbbbbbbb2 2>&1)" && { echo "an item of an unknown kind was settled"; return 1; }
    assert_contains "$err" "does not know"
}

# ---------------------------------------------------------------------------
# Add
# ---------------------------------------------------------------------------

test_add_records_one_item_from_a_session() {
    local co; co="$(seed_checkout)"
    local id; id="$(nh add --kind knowledge-fix --for Theo --root "$co" --domain garden \
        --question "The beds page says the east bed is watered by hand; the irrigation log says a drip line was laid. Change it?" \
        --answer "Yes, change it" "the beds page gives the drip line" --answer "No, leave it" "nothing" \
        --tried "The irrigation log is dated later; nothing says the drip line was removed." \
        --line knowledge/garden/beds.md:3 --correction "- East bed: drip line from 2026-12-01." \
        --settled-by knowledge/garden/irrigation.md:3)" || return 1
    [[ "$id" =~ ^[0-9a-f]{16}$ ]] || { echo "add printed '$id', not an id"; return 1; }
    assert_eq Theo "$(field "$id" .ask)" "the person named is kept as written" || return 1
    assert_eq Ines "$(field "$id" '.for')" "a fix goes to the curator" || return 1
    assert_eq session "$(field "$id" .source)" "the source defaults to the session" || return 1
    assert_eq "- East bed: watered by hand." "$(field "$id" '.change.wrong[0].text')" "the line is read from the checkout" || return 1
    assert_eq "- 2026-12-01: drip line laid in the east bed." "$(field "$id" '.change.settled_by[0].text')" || return 1
    assert_eq "$(key knowledge/garden/beds.md "- East bed: watered by hand.")" "$(field "$id" '.keys[0]')" "the key is the line's" || return 1
    assert_eq "$(reads_id knowledge/garden/beds.md "- East bed: watered by hand.")" "$id" "the id is the one the reads give that line" || return 1
    assert_eq 2026-12-14 "$(field "$id" .found_on)" || return 1
    nh check "$id" --root "$co" >/dev/null || { echo "the added fix does not check against its own lines"; return 1; }
    local again; again="$(nh add --kind knowledge-fix --root "$co" \
        --question "The beds page says the east bed is watered by hand; the irrigation log says a drip line was laid. Change it?" \
        --answer "Yes, change it" "the beds page gives the drip line" --answer "No, leave it" "nothing" \
        --tried "Looked again." --line knowledge/garden/beds.md:3 --correction "- East bed: drip line." 2>/dev/null)" || return 1
    assert_eq "$id" "$again" "the same finding has the same id" || return 1
    assert_eq 1 "$(nh open | jq length)" "and is not added twice"
}

test_add_routes_a_question_and_takes_its_source() {
    local co; co="$(seed_checkout)"
    local q1 q2 q3
    q1="$(nh add --kind question --for theo --source audit --root "$co" --question "Does the west bed still need no watering?" \
        --answer "Yes" "nothing changes" --answer "No" "the west bed is watered weekly" \
        --tried "Only the beds page speaks of it, undated." --line knowledge/garden/beds.md:4)" || return 1
    q2="$(nh add --kind knowledge-question --for everyone --question "Who keeps the shed key?" \
        --answer "Ines" "the shed key is with Ines" --answer "Theo" "the shed key is with Theo" \
        --tried "No page or log names a key holder.")" || return 1
    q3="$(nh add --kind knowledge-question --question "Who orders the seed?" \
        --answer "Ines" "Ines orders it" --answer "Theo" "Theo orders it" --tried "No page names it.")" || return 1
    assert_eq Theo "$(field "$q1" '.for')" "a question goes to the member it names" || return 1
    assert_eq audit "$(field "$q1" .source)" || return 1
    assert_eq knowledge-question "$(field "$q1" .kind)" "question is short for knowledge-question" || return 1
    assert_eq "- West bed: rain-fed." "$(field "$q1" '.lines[0].text')" || return 1
    assert_eq Ines "$(field "$q2" '.for')" "a question for everyone goes to the curator" || return 1
    assert_eq Ines "$(field "$q3" '.for')" "a question naming nobody goes to the curator" || return 1
    assert_eq "[]" "$(field "$q3" '.keys' | jq -c .)" "an item that flags no line has no keys"
}

test_add_refuses_what_is_not_an_item() {
    local co err; co="$(seed_checkout)"
    local base=(--root "$co" --question "Who keeps the shed key?" --answer A "a" --answer B "b")
    err="$(nh add --kind knowledge-question "${base[@]}" --tried "  " 2>&1)" && { echo "a blank tried was added"; return 1; }
    assert_contains "$err" "tried" || return 1
    if nh add --kind knowledge-question "${base[@]}" 2>/dev/null; then echo "an item with no tried was added"; return 1; fi
    err="$(nh add --kind knowledge-question --question "x?" --answer A a --tried t 2>&1)" && { echo "one answer was added"; return 1; }
    assert_contains "$err" "2 to 4" || return 1
    err="$(nh add --kind security "${base[@]}" --tried t 2>&1)" && { echo "an unknown kind was added"; return 1; }
    assert_contains "$err" "kind must be one of" || return 1
    err="$(nh add --kind knowledge-fix "${base[@]}" --tried t --line knowledge/garden/beds.md:3 2>&1)" && { echo "a fix with no correction was added"; return 1; }
    assert_contains "$err" "change.correction" || return 1
    err="$(nh add --kind knowledge-fix "${base[@]}" --tried t --correction c 2>&1)" && { echo "a fix with no line was added"; return 1; }
    assert_contains "$err" "change.wrong" || return 1
    err="$(nh add --kind knowledge-question "${base[@]}" --tried t --line knowledge/garden/beds.md:99 2>&1)" && { echo "a line past the end was added"; return 1; }
    assert_contains "$err" "no line 99" || return 1
    if nh add --kind knowledge-question "${base[@]}" --tried t --line knowledge/garden/gone.md:1 2>/dev/null; then echo "a missing file was added"; return 1; fi
    if nh add --kind knowledge-question "${base[@]}" --tried t --line beds 2>/dev/null; then echo "a line without a number was added"; return 1; fi
    [[ ! -e "$TEST_DIR/local/ledger.json" ]] || { echo "a refused add wrote the ledger"; return 1; }
}

# ---------------------------------------------------------------------------
# Asking
# ---------------------------------------------------------------------------

test_next_gives_the_oldest_and_holds_while_one_is_open() {
    take_fixture >/dev/null || return 1
    assert_eq aaaaaaaaaaaaaaa1 "$(nh next ines | jq -r .id)" "oldest first, name matched in any case" || return 1
    nh sent aaaaaaaaaaaaaaa1 >/dev/null || return 1
    assert_eq "" "$(nh next Ines 2>/dev/null)" "nothing while one is open" || return 1
    assert_contains "$(nh next Ines 2>&1)" "aaaaaaaaaaaaaaa1 open" || return 1
    assert_eq bbbbbbbbbbbbbbb2 "$(nh next Theo | jq -r .id)" "another person is not held back" || return 1
    nh answer aaaaaaaaaaaaaaa1 0 --result "changed the beds page" >/dev/null || return 1
    assert_eq ccccccccccccccc3 "$(nh next Ines | jq -r .id)" "the next one once it is settled" || return 1
    assert_contains "$(nh next Pat 2>&1)" "not a member" "a non-member is given nothing"
}

test_next_stops_at_the_daily_number() {
    take_fixture >/dev/null || return 1
    local id
    for id in aaaaaaaaaaaaaaa1 ccccccccccccccc3; do
        nh sent "$id" >/dev/null && nh decline "$id" >/dev/null || return 1
    done
    write_outbox "$TEST_DIR/o2.json"
    sed -i.bak 's/aaaaaaaaaaaaaaa1/aaaaaaaaaaaaaab1/' "$TEST_DIR/o2.json"
    nh take "$TEST_DIR/o2.json" --source reads >/dev/null || return 1
    assert_eq ddddddddddddddd4 "$(nh next Ines | jq -r .id)" "a third item the same day" || return 1
    nh sent ddddddddddddddd4 >/dev/null && nh decline ddddddddddddddd4 >/dev/null || return 1
    assert_eq "" "$(nh next Ines 2>/dev/null)" "a fourth item the same day" || return 1
    assert_contains "$(nh next Ines 2>&1)" "the most a day" || return 1
    assert_eq aaaaaaaaaaaaaab1 "$(NEEDS_HUMAN_NOW=2026-12-15T13:00:00-03:30 nh next Ines | jq -r .id)" "the next day"
}

test_skip_list_holds_settled_ids_and_open_line_keys() {
    take_fixture >/dev/null || return 1
    assert_eq "line:aaaa00000001
line:bbbb00000002
line:cccc00000003
line:cccc00000033
line:dddd00000004" "$(nh skip-ids)" "every item open: its line keys, no ids" || return 1
    nh sent bbbbbbbbbbbbbbb2 >/dev/null && nh answer bbbbbbbbbbbbbbb2 1 --result "moved to Sundays" >/dev/null || return 1
    nh decline ccccccccccccccc3 >/dev/null || return 1
    nh stale aaaaaaaaaaaaaaa1 --result "the page changed" >/dev/null || return 1
    nh sent ddddddddddddddd4 >/dev/null || return 1
    assert_eq "bbbbbbbbbbbbbbb2
ccccccccccccccc3
line:dddd00000004" "$(nh skip-ids)" "settled: the id; open, sent included: the keys; stale: nothing"
}

test_skip_list_filters_by_source() {
    take_fixture >/dev/null || return 1
    nh decline bbbbbbbbbbbbbbb2 >/dev/null || return 1
    local co; co="$(seed_checkout)"
    local id; id="$(nh add --kind knowledge-question --source audit --root "$co" --question "Is the west bed rain-fed?" \
        --answer Yes "nothing changes" --answer No "the west bed is watered" --tried "Undated page." \
        --line knowledge/garden/beds.md:4)" || return 1
    local k; k="$(key knowledge/garden/beds.md "- West bed: rain-fed.")"
    assert_eq "line:$k" "$(nh skip-ids --source audit)" "only the audit's item" || return 1
    local reads; reads="$(nh skip-ids --source reads)"
    assert_contains "$reads" "bbbbbbbbbbbbbbb2" "the reads' settled id" || return 1
    [[ "$reads" != *"$k"* ]] || { echo "another source's key leaked into the filter"; return 1; }
    assert_eq "" "$(nh skip-ids --source nobody)" "a source with no items: nothing" || return 1
    assert_contains "$(nh skip-ids)" "line:$k" "no filter: every source"
}

test_writers_wait_for_each_other() {
    take_fixture >/dev/null || return 1
    local id pids=()
    for id in aaaaaaaaaaaaaaa1 bbbbbbbbbbbbbbb2 ccccccccccccccc3 ddddddddddddddd4; do
        nh decline "$id" >/dev/null & pids+=($!)
    done
    for id in ${pids[@]+"${pids[@]}"}; do wait "$id" || return 1; done
    assert_eq 4 "$(nh counts | jq -r .settled.declined)" "four writers at once, none lost" || return 1
    python3 - "$TEST_DIR/local/ledger.lock" <<'PY' &
import fcntl, sys, time
h = open(sys.argv[1], "a"); fcntl.flock(h, fcntl.LOCK_EX); time.sleep(2)
PY
    local holder=$!; sleep 0.5
    local start end; start=$(date +%s)
    take_fixture >/dev/null || return 1
    end=$(date +%s); wait "$holder"
    (( end - start >= 1 )) || { echo "a write did not wait for the lock"; return 1; }
}

test_concurrent_adds_lose_nothing() {
    local co i pids=(); co="$(seed_checkout)"
    for i in 1 2 3 4 5 6; do
        nh add --kind knowledge-question --root "$co" --question "Question $i?" \
            --answer A a --answer B b --tried "nothing settles $i" >/dev/null & pids+=($!)
    done
    for i in ${pids[@]+"${pids[@]}"}; do wait "$i" || return 1; done
    assert_eq 6 "$(nh open | jq length)" "six adds at once, none lost" || return 1
    assert_eq "1 2 3 4 5 6" "$(nh open | jq -r '[.[].seq] | sort | map(tostring) | join(" ")')" "each its own place in line"
}

test_a_read_creates_nothing() {
    nh counts >/dev/null || return 1
    nh skip-ids >/dev/null || return 1
    nh open >/dev/null || return 1
    [[ ! -e "$TEST_DIR/local" ]] || { echo "a read created the ledger's directory"; return 1; }
}

# ---------------------------------------------------------------------------
# Settling
# ---------------------------------------------------------------------------

test_settling_is_once_and_a_fix_no_is_a_decline() {
    take_fixture >/dev/null || return 1
    if nh answer aaaaaaaaaaaaaaa1 1 --result x 2>/dev/null; then echo "a fix's No was taken as an answer"; return 1; fi
    if nh answer bbbbbbbbbbbbbbb2 5 --result x 2>/dev/null; then echo "an answer out of range was taken"; return 1; fi
    if nh answer bbbbbbbbbbbbbbb2 -1 --result x 2>/dev/null; then echo "a negative answer was taken"; return 1; fi
    if nh answer bbbbbbbbbbbbbbb2 two --result x 2>/dev/null; then echo "a word was taken as an answer"; return 1; fi
    nh answer ccccccccccccccc3 1 --result "still in house" >/dev/null || { echo "a question's nothing-changes answer was refused"; return 1; }
    nh decline aaaaaaaaaaaaaaa1 --result "Ines said no" >/dev/null || return 1
    local err; err="$(nh answer aaaaaaaaaaaaaaa1 0 --result x 2>&1)" && { echo "a settled item was settled again"; return 1; }
    assert_contains "$err" "already declined" || return 1
    if nh sent aaaaaaaaaaaaaaa1 2>/dev/null; then echo "a settled item was sent"; return 1; fi
    if nh other aaaaaaaaaaaaaaa1 2>/dev/null; then echo "a settled item was made to wait"; return 1; fi
    if nh decline ccccccccccccccc3 2>/dev/null; then echo "an answered item was declined"; return 1; fi
    if nh stale aaaaaaaaaaaaaaa1 --result x 2>/dev/null; then echo "a declined fix went stale"; return 1; fi
    nh sent ddddddddddddddd4 >/dev/null || return 1
    if nh sent ddddddddddddddd4 2>/dev/null; then echo "an item was sent twice"; return 1; fi
    assert_eq "Ines said no" "$(field aaaaaaaaaaaaaaa1 .result)"
}

test_other_waits_for_a_typed_answer() {
    take_fixture >/dev/null || return 1
    nh sent bbbbbbbbbbbbbbb2 >/dev/null || return 1
    nh other bbbbbbbbbbbbbbb2 >/dev/null || return 1
    [[ "$(field bbbbbbbbbbbbbbb2 .waiting_at)" != null ]] || { echo "not marked waiting"; return 1; }
    assert_eq sent "$(field bbbbbbbbbbbbbbb2 .status)" "still open while waiting" || return 1
    nh answer bbbbbbbbbbbbbbb2 other --result "it closed in November" >/dev/null || return 1
    assert_eq other "$(field bbbbbbbbbbbbbbb2 .choice)"
}

test_check_finds_lines_as_recorded_moved_or_changed() {
    take_fixture >/dev/null || return 1
    local co="$TEST_DIR/checkout"; mkdir -p "$co/knowledge/garden"
    printf '# Beds\n\n- East bed: watered by hand.\n' > "$co/knowledge/garden/beds.md"
    nh check aaaaaaaaaaaaaaa1 --root "$co" >/dev/null || { echo "the line as recorded did not hold"; return 1; }
    printf '# Beds\n\nThe beds.\n\n  - East bed: watered by hand.  \n' > "$co/knowledge/garden/beds.md"
    local out; out="$(nh check aaaaaaaaaaaaaaa1 --root "$co")" || { echo "a moved line did not hold"; return 1; }
    assert_eq 5 "$(jq -r '.lines[0].now_at' <<<"$out")" "found where it moved" || return 1
    printf '# Beds\n\n- East bed: watered by hand.\n- East bed: watered by hand.\n' > "$co/knowledge/garden/beds.md"
    nh check aaaaaaaaaaaaaaa1 --root "$co" >/dev/null || { echo "the line at its own place did not hold"; return 1; }
    printf '# Beds\n\n- East bed: drip line from 2026-12-01.\n' > "$co/knowledge/garden/beds.md"
    out="$(nh check aaaaaaaaaaaaaaa1 --root "$co")"; local rc=$?
    assert_eq 3 "$rc" "a changed line exits 3" || return 1
    assert_eq false "$(jq -r .holds <<<"$out")" || return 1
    printf '# Beds\n\nx\n- East bed: watered by hand.\n- East bed: watered by hand.\n' > "$co/knowledge/garden/beds.md"
    nh check aaaaaaaaaaaaaaa1 --root "$co" >/dev/null; assert_eq 3 "$?" "moved to two places: which one is unknown" || return 1
    rm "$co/knowledge/garden/beds.md"
    nh check aaaaaaaaaaaaaaa1 --root "$co" >/dev/null; assert_eq 3 "$?" "a gone file exits 3" || return 1
    if nh check bbbbbbbbbbbbbbb2 --root "$co" 2>/dev/null; then echo "a question was checked"; return 1; fi
}

test_counts_report_waiting_kinds_and_stuck() {
    take_fixture >/dev/null || return 1
    NEEDS_HUMAN_NOW=2026-12-10T13:00:00-03:30 nh sent bbbbbbbbbbbbbbb2 >/dev/null || return 1
    NEEDS_HUMAN_NOW=2026-12-12T13:00:00-03:30 nh sent aaaaaaaaaaaaaaa1 >/dev/null || return 1
    local out; out="$(nh counts)"
    assert_eq 3 "$(jq -r .waiting.Ines <<<"$out")" "Ines's items" || return 1
    assert_eq 1 "$(jq -r .waiting.Theo <<<"$out")" "Theo's items" || return 1
    assert_eq 1 "$(jq -r '.kinds["knowledge-fix"]' <<<"$out")" "fixes" || return 1
    assert_eq 3 "$(jq -r '.kinds["knowledge-question"]' <<<"$out")" "questions" || return 1
    assert_eq 1 "$(jq -r '.stuck | length' <<<"$out")" "two days is not stuck" || return 1
    assert_eq Theo "$(jq -r '.stuck[0].for' <<<"$out")" "four days unanswered is stuck" || return 1
    assert_eq 4 "$(jq -r '.stuck[0].days' <<<"$out")"
}

test_assign_moves_only_a_queued_item_to_a_member() {
    take_fixture >/dev/null || return 1
    nh assign bbbbbbbbbbbbbbb2 ines >/dev/null || return 1
    assert_eq Ines "$(field bbbbbbbbbbbbbbb2 '.for')" || return 1
    if nh assign ccccccccccccccc3 Pat 2>/dev/null; then echo "assigned to a non-member"; return 1; fi
    nh sent ccccccccccccccc3 >/dev/null || return 1
    if nh assign ccccccccccccccc3 Theo 2>/dev/null; then echo "a sent item was reassigned"; return 1; fi
}

# ---------------------------------------------------------------------------
# The healthcheck's line
# ---------------------------------------------------------------------------

# with_healthcheck — a fake repo carrying the ledger and the real healthcheck; prints its path.
with_healthcheck() {
    local r="$TEST_DIR/exobrain"
    mkdir -p "$r/scripts"
    cp "$NH" "$REPO_DIR/scripts/exobrain-healthcheck.sh" "$r/scripts/"
    echo "# root" > "$r/AGENTS.md"
    echo "$r"
}

test_healthcheck_notes_items_waiting_per_person() {
    take_fixture >/dev/null || return 1
    local r; r="$(with_healthcheck)"
    local out; out="$("$r/scripts/exobrain-healthcheck.sh" 2>&1)"; local rc=$?
    assert_eq 0 "$rc" "the healthcheck stays advisory" || return 1
    assert_contains "$out" "• needs-human: 4 item(s) wait for an answer (Ines 3, Theo 1) — the exobrain-needs-human skill asks them, one at a time" || return 1
    [[ "$out" != *"⚠ needs-human"* ]] || { echo "the note reads as a warning"; return 1; }
    echo '{}' > "$r/.exobrain.json"
    out="$("$r/scripts/exobrain-healthcheck.sh" 2>&1)"; rc=$?
    assert_eq 0 "$rc" "set up, no agent connected: still advisory" || return 1
    assert_contains "$out" "• needs-human: 4 item(s)" "the note also when no agent is connected" || return 1
    mkdir -p "$r/.claude"; echo "@../AGENTS.md" > "$r/.claude/connected-scopes.md"
    out="$("$r/scripts/exobrain-healthcheck.sh" claude 2>&1)"; rc=$?
    assert_eq 0 "$rc" "connected: still advisory" || return 1
    assert_contains "$out" "• needs-human: 4 item(s)" "the note on a connected checkout" || return 1
    assert_contains "$out" "tell the person what this reports" "the agent is told to relay it"
}

test_healthcheck_quiet_when_nothing_waits() {
    local r; r="$(with_healthcheck)"
    local out; out="$("$r/scripts/exobrain-healthcheck.sh" 2>&1)"
    [[ "$out" != *"needs-human"* ]] || { echo "a line with no ledger: $out"; return 1; }
    take_fixture >/dev/null || return 1
    local id; for id in aaaaaaaaaaaaaaa1 bbbbbbbbbbbbbbb2 ccccccccccccccc3 ddddddddddddddd4; do nh decline "$id" >/dev/null || return 1; done
    out="$("$r/scripts/exobrain-healthcheck.sh" 2>&1)"
    [[ "$out" != *"needs-human"* ]] || { echo "a line with everything settled: $out"; return 1; }
    echo "not json" > "$TEST_DIR/local/ledger.json"
    out="$("$r/scripts/exobrain-healthcheck.sh" 2>&1)"; local rc=$?
    assert_eq 0 "$rc" "a broken ledger never breaks session start" || return 1
    [[ "$out" != *"needs-human"* ]] || { echo "a line from a broken ledger: $out"; return 1; }
}

# ---------------------------------------------------------------------------
# An answer applied later, and the decision kind
# ---------------------------------------------------------------------------

test_an_answer_may_wait_for_its_change() {
    take_fixture >/dev/null || return 1
    assert_eq 0 "$(nh counts | jq -r .unapplied)" "nothing waits before any answer" || return 1
    if nh answer bbbbbbbbbbbbbbb2 1 2>/dev/null; then echo "an answer with neither --result nor --later was taken"; return 1; fi
    if nh answer bbbbbbbbbbbbbbb2 1 --later --result x 2>/dev/null; then echo "--later took a --result"; return 1; fi
    if nh answer bbbbbbbbbbbbbbb2 other --later 2>/dev/null; then echo "a typed answer was recorded without its words"; return 1; fi
    assert_eq queued "$(field bbbbbbbbbbbbbbb2 .status)" "a refused answer changes nothing" || return 1
    nh answer bbbbbbbbbbbbbbb2 1 --later >/dev/null || return 1
    nh answer ccccccccccccccc3 other --later --note "a mobile service, monthly" >/dev/null || return 1
    nh answer ddddddddddddddd4 0 --result "no change" >/dev/null || return 1
    assert_eq answered "$(field bbbbbbbbbbbbbbb2 .status)" || return 1
    assert_eq waiting "$(field bbbbbbbbbbbbbbb2 .apply)" || return 1
    assert_eq "a mobile service, monthly" "$(field ccccccccccccccc3 .note)" "the typed words are kept" || return 1
    assert_eq null "$(field ddddddddddddddd4 .apply)" "an answer with its change made does not wait" || return 1
    assert_eq 2 "$(nh counts | jq -r .unapplied)" "counts names the answers waiting" || return 1
    assert_eq "bbbbbbbbbbbbbbb2 ccccccccccccccc3" "$(nh unapplied | jq -r '[.[].id] | join(" ")')" "oldest answer first" || return 1
    assert_eq "" "$(nh unapplied --source audit | jq -r '.[].id')" "--source filters" || return 1
    assert_contains "$(nh skip-ids)" bbbbbbbbbbbbbbb2 "a waiting answer is never raised again" || return 1
    [[ "$(nh open | jq length)" == 1 ]] || { echo "an answered item still counts as open"; return 1; }
    local err; err="$(nh answer bbbbbbbbbbbbbbb2 0 --result x 2>&1)" && { echo "a waiting answer was answered again"; return 1; }
    assert_contains "$err" "its change waits to be applied" || return 1
    if nh applied ddddddddddddddd4 --result x 2>/dev/null; then echo "an item with nothing waiting was applied"; return 1; fi
    if nh applied aaaaaaaaaaaaaaa1 --result x 2>/dev/null; then echo "an open item was applied"; return 1; fi
    nh applied bbbbbbbbbbbbbbb2 --result "hours page gives Sunday mornings" >/dev/null || return 1
    assert_eq done "$(field bbbbbbbbbbbbbbb2 .apply)" || return 1
    assert_eq "hours page gives Sunday mornings" "$(field bbbbbbbbbbbbbbb2 .result)" || return 1
    [[ "$(field bbbbbbbbbbbbbbb2 .applied_at)" != null ]] || { echo "no applied_at"; return 1; }
    if nh applied bbbbbbbbbbbbbbb2 --result again 2>/dev/null; then echo "applied twice"; return 1; fi
    assert_eq 1 "$(nh counts | jq -r .unapplied)"
}

test_a_decision_is_asked_checked_and_goes_stale() {
    local co; co="$(seed_checkout)"
    local id; id="$(nh add --kind decision --source audit --for theo --root "$co" \
        --question "The west bed has had no entry for two years. Keep its page?" \
        --answer "Keep" "nothing changes" --answer "Remove" "the west bed leaves the beds page" \
        --tried "No log names the west bed since 2024, and no page says it was given up." \
        --line knowledge/garden/beds.md:4)" || return 1
    assert_eq decision "$(field "$id" .kind)" || return 1
    assert_eq Theo "$(field "$id" '.for')" "a decision goes to the member it names" || return 1
    assert_eq audit "$(field "$id" .source)" || return 1
    local bare; bare="$(nh add --kind decision --question "Keep the old tool shed notes?" \
        --answer "Keep" "nothing changes" --answer "Remove" "the notes are deleted" --tried "Nothing links to them.")" || return 1
    assert_eq Ines "$(field "$bare" '.for')" "a decision naming nobody goes to the curator" || return 1
    nh check "$bare" --root "$co" >/dev/null || { echo "a decision about no line failed its check"; return 1; }
    nh answer "$id" 1 --later >/dev/null || return 1
    assert_eq "$id" "$(nh unapplied --source audit | jq -r '.[].id')" || return 1
    nh check "$id" --root "$co" >/dev/null || { echo "an unchanged line failed the check"; return 1; }
    printf '# Beds\n\n- East bed: watered by hand.\n- West bed: replanted in 2026.\n' > "$co/knowledge/garden/beds.md"
    nh check "$id" --root "$co" >/dev/null; assert_eq 3 "$?" "a changed line fails the check" || return 1
    nh stale "$id" --result "the page changed before the answer was applied" >/dev/null || return 1
    assert_eq stale "$(field "$id" .status)" || return 1
    assert_eq 0 "$(nh counts | jq -r .unapplied)" "a stale item no longer waits" || return 1
    if nh skip-ids | grep -q "$id"; then echo "a stale decision is still on the skip list"; return 1; fi
    if nh stale bbbbbbbbbbbbbbb2 --result x 2>/dev/null; then echo "stale reached an item that does not exist"; return 1; fi
}

test_healthcheck_notes_answers_waiting_to_be_applied() {
    take_fixture >/dev/null || return 1
    local r; r="$(with_healthcheck)"
    nh answer bbbbbbbbbbbbbbb2 1 --later >/dev/null || return 1
    local out; out="$("$r/scripts/exobrain-healthcheck.sh" 2>&1)"
    assert_contains "$out" "• needs-human: 3 item(s) wait for an answer" || return 1
    assert_contains "$out" "• needs-human: 1 answer(s) recorded, the change not made yet — the exobrain-needs-human skill applies them" || return 1
    nh applied bbbbbbbbbbbbbbb2 --result done >/dev/null || return 1
    out="$("$r/scripts/exobrain-healthcheck.sh" 2>&1)"
    [[ "$out" != *"answer(s) recorded"* ]] || { echo "the note stays after the change is made"; return 1; }
}

# ---------------------------------------------------------------------------

echo
printf "${BOLD}needs-human ledger${RESET}\n"
run_test "settings: checked, printed, refused when wrong"  test_settings_are_checked_and_printed
run_test "settings: the repository's file is valid"        test_the_repository_settings_are_valid
run_test "settings: take and next need them; flags win"    test_take_and_next_need_good_settings
run_test "settings: people known before the first item"    test_people_come_from_the_settings_before_the_first_item
run_test "take: routes each item to its person"            test_take_routes_each_item_to_its_person
run_test "state: local/ of the main checkout"              test_ledger_defaults_to_local_in_the_main_checkout
run_test "take: drops held ids, reopens stale"             test_take_drops_held_ids_and_reopens_stale
run_test "take: rejects malformed, keeps the rest"         test_take_rejects_malformed_items_and_keeps_the_rest
run_test "take: refuses an item with nothing tried"        test_take_refuses_an_item_with_nothing_tried
run_test "take: two to four answers"                       test_take_holds_answers_to_two_to_four
run_test "take: refuses an unreadable outbox"              test_take_refuses_an_unreadable_outbox
run_test "take: refuses bad keys, keeps unknown fields"    test_take_refuses_bad_keys_and_keeps_extra_fields
run_test "take: a proposed answer is one of the answers"   test_take_checks_a_proposed_answer
run_test "kinds: the table decides fields and statuses"    test_kinds_table_decides_what_is_taken_and_where_it_can_go
run_test "add: one fix from a session"                     test_add_records_one_item_from_a_session
run_test "add: routes a question, takes its source"        test_add_routes_a_question_and_takes_its_source
run_test "add: refuses what is not an item"                test_add_refuses_what_is_not_an_item
run_test "next: oldest first, held while one is open"      test_next_gives_the_oldest_and_holds_while_one_is_open
run_test "next: at most per_person_daily a day"            test_next_stops_at_the_daily_number
run_test "skip-ids: settled ids, open line keys"           test_skip_list_holds_settled_ids_and_open_line_keys
run_test "skip-ids: --source filters"                      test_skip_list_filters_by_source
run_test "lock: writers wait for each other"               test_writers_wait_for_each_other
run_test "lock: concurrent adds lose nothing"              test_concurrent_adds_lose_nothing
run_test "lock: a read creates nothing"                    test_a_read_creates_nothing
run_test "settle: once; a fix's No is a decline"           test_settling_is_once_and_a_fix_no_is_a_decline
run_test "other: waits for a typed answer"                 test_other_waits_for_a_typed_answer
run_test "check: as recorded, moved, changed"              test_check_finds_lines_as_recorded_moved_or_changed
run_test "counts: waiting, kinds, stuck"                   test_counts_report_waiting_kinds_and_stuck
run_test "assign: queued items, members only"              test_assign_moves_only_a_queued_item_to_a_member
run_test "healthcheck: notes items waiting per person"     test_healthcheck_notes_items_waiting_per_person
run_test "healthcheck: quiet when nothing waits"           test_healthcheck_quiet_when_nothing_waits
run_test "later: an answer waits, is listed, is applied"   test_an_answer_may_wait_for_its_change
run_test "decision: routed, checked, stale when changed"   test_a_decision_is_asked_checked_and_goes_stale
run_test "healthcheck: notes answers not yet applied"      test_healthcheck_notes_answers_waiting_to_be_applied

echo
if [[ $TESTS_FAILED -eq 0 ]]; then
    printf "${GREEN}${BOLD}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
    exit 0
fi
printf "${RED}${BOLD}%d/%d failed${RESET}:\n" "$TESTS_FAILED" "$TESTS_RUN"
for f in ${FAILURES[@]+"${FAILURES[@]}"}; do printf "  ${RED}- %s${RESET}\n" "$f"; done
exit 1
