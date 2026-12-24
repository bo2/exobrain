#!/usr/bin/env bash
# covers: scripts/knowledge-reads-job.py (the routine read for a scheduler: settings, the ledger's skip list, the reader's exits, the resolve step — proposals checked against the commit read, routed to the curator, `tried` on every question asked, lost replies, the cap, the clock, the budget and pace guards, only tracked files and named clones, secrets — the resolved outbox into the ledger whatever the reader's exit, one line, exit, pruning) and its seams with the real scripts/knowledge-reads.py and scripts/needs-human.py
# test-knowledge-reads-job.sh — tests for the scheduled job around the knowledge reads: it hands
# the reader its settings and the lines the ledger already holds, researches each question in the
# repository before it reaches a person, takes the outbox into the ledger, prints one line, fails
# loudly when the reader could not do its job, and prunes only its own old run directories.
# Hermetic: every test builds a fake exobrain cloned from a bare origin, with an invented garden
# and workshop (Ines curates, Theo is asked his own facts), the real ledger and job, a stand-in
# for the reader's run (the real reader's code is what the job imports), a stand-in for the agent
# CLI with canned replies, and a stand-in for the usage gauge.
#
#   skills/exobrain-tests/unit/test-knowledge-reads-job.sh            # run all
#   skills/exobrain-tests/unit/test-knowledge-reads-job.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
JOB_SRC="${KNOWLEDGE_READS_JOB_UNDER_TEST:-$REPO_DIR/scripts/knowledge-reads-job.py}"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-56s${RESET} " "$name"
    TEST_DIR="$(cd "$(mktemp -d)" && pwd -P)"
    unset KNOWLEDGE_READS_LOCAL NEEDS_HUMAN_LOCAL NEEDS_HUMAN_NOW KNOWLEDGE_READS_GAUGE \
          FAKE_OUTBOX FAKE_READS_EXIT FAKE_STDERR FAKE_FAIL FAKE_READ
    mkdir -p "$TEST_DIR/tmpdir" "$TEST_DIR/cfg" "$TEST_DIR/answers"
    export TMPDIR="$TEST_DIR/tmpdir" CLAUDE_CONFIG_DIR="$TEST_DIR/cfg" REAL_READER="$REPO_DIR/scripts/knowledge-reads.py"
    export FAKE_ARGV_LOG="$TEST_DIR/argv.log" FAKE_LOG="$TEST_DIR/calls.log" FAKE_ANSWERS="$TEST_DIR/answers"
    REPO="$TEST_DIR/exobrain"
    setup_repo
    make_resolver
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
assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in output"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' present"; echo "$1"; return 1; }; }

# ---------------------------------------------------------------------------
# Fixtures — an invented garden and workshop: Ines curates, Theo is asked his own facts.
# ---------------------------------------------------------------------------

GIT=(git -c user.email=t@example.test -c user.name=test)

# setup_repo — a fake exobrain cloned from a bare origin (so the job's pull succeeds), with
# the real job and ledger, the two settings files, a few pages, and a stand-in reader: run, it
# copies $FAKE_OUTBOX into --out, logs its argv and the skip list it was handed, prints
# $FAKE_STDERR and exits $FAKE_READS_EXIT; imported, it is the real reader's code.
setup_repo() {
    git init -q --bare "$TEST_DIR/origin.git"
    git clone -q "$TEST_DIR/origin.git" "$REPO" 2>/dev/null
    mkdir -p "$REPO/scripts" "$REPO/knowledge/garden" "$REPO/knowledge/workshop"
    cp "$REPO_DIR/scripts/needs-human.py" "$REPO/scripts/"
    cp "$JOB_SRC" "$REPO/scripts/knowledge-reads-job.py"
    echo '{"subject": "the garden club", "domains": ["garden", "workshop"], "max_gap_questions": 2}' >"$REPO/knowledge-reads.json"
    echo '{"members": ["Ines", "Theo"], "curator": "Ines", "per_person_daily": 3}' >"$REPO/needs-human.json"
    printf '# Garden\n\nThe greenhouse Fernhill stands by the east wall.\nFernhill was inspected in 2024.\n' >"$REPO/knowledge/garden/README.md"
    printf '# Workshop\n\nSeed orders for Fernhill are paid each April.\nA second plain line.\n' >"$REPO/knowledge/workshop/README.md"
    printf '# Hours\n\n- Open: Saturdays 9:00-12:00.\n' >"$REPO/knowledge/workshop/hours.md"
    printf '# Rota\n\n- 2026-11-02: the workshop opens on Sunday mornings from this week.\n' >"$REPO/knowledge/workshop/rota.md"
    printf '# Suppliers\n\n- Sharpening: Edgewise Supply.\n' >"$REPO/knowledge/workshop/suppliers.md"
    cat > "$REPO/scripts/knowledge-reads.py" <<'PY'
#!/usr/bin/env python3
import os, shutil, sys
if __name__ != "__main__":
    exec(compile(open(os.environ["REAL_READER"]).read(), os.environ["REAL_READER"], "exec"))
else:
    argv = sys.argv[1:]
    out = argv[argv.index("--out") + 1]
    skip = argv[argv.index("--skip-ids") + 1]
    if os.path.exists(out) and os.listdir(out):            # as the real reader: a run's directory is its own
        sys.exit(f"knowledge-reads: --out {out} is not a new or empty directory: a run's directory is its own")
    os.makedirs(out, exist_ok=True)
    with open(os.environ["FAKE_ARGV_LOG"], "w") as f:
        f.write(" ".join(argv) + "\n--skip--\n" + open(skip).read())
    if os.environ.get("FAKE_OUTBOX"):
        shutil.copy(os.environ["FAKE_OUTBOX"], os.path.join(out, "outbox.json"))
    print("fake reader done")
    if os.environ.get("FAKE_STDERR"):
        print(os.environ["FAKE_STDERR"], file=sys.stderr)
    sys.exit(int(os.environ.get("FAKE_READS_EXIT", "0")))
PY
    printf 'tmp/\nlocal/\n/src/\n' > "$REPO/.gitignore"
    "${GIT[@]}" -C "$REPO" add -A
    "${GIT[@]}" -C "$REPO" commit -qm fixture
    git -C "$REPO" push -q origin HEAD 2>/dev/null
}

# make_resolver — the stand-in agent CLI for the resolve step: logs each call (its prompt, its
# flags, what its working directory holds, every file it can reach there), and replies with answers/<word>.json for the prompt
# that carries <word>, else that nothing settles it. FAKE_FAIL: the call fails. FAKE_READ: the
# call reads that path first.
make_resolver() {
    cat >"$TEST_DIR/agent" <<'EOF'
#!/usr/bin/env python3
import json, os, sys, pathlib
argv = sys.argv[1:]
prompt = argv[argv.index("-p") + 1]
with open(os.environ["FAKE_LOG"], "a") as fh:
    fh.write(json.dumps({"prompt": prompt, "argv": argv[argv.index("-p") + 2:], "cwd": os.getcwd(),
                         "holds": sorted(os.listdir(".")),
                         "files": sorted(os.path.relpath(os.path.join(d, f)) for d, _, fs in os.walk(".", followlinks=True)
                                         for f in fs)}) + "\n")
if os.environ.get("FAKE_FAIL"):
    sys.exit(1)
if os.environ.get("FAKE_READ"):
    print(json.dumps({"type": "assistant", "message": {"content": [
        {"type": "tool_use", "id": "t1", "name": "Read", "input": {"file_path": os.environ["FAKE_READ"]}}]}}))
    print(json.dumps({"type": "user", "message": {"content": [
        {"type": "tool_result", "tool_use_id": "t1", "content": "CONTENT"}]}}))
reply = None
for g in sorted(pathlib.Path(os.environ["FAKE_ANSWERS"]).glob("*.json")):
    if g.stem in prompt:
        reply = g.read_text()
if reply is None:
    reply = json.dumps({"settled": False, "answer": None, "evidence": [], "why": "",
                        "looked_at": "Read the hours page and the rota; no dated line settles it."})
print(json.dumps({"type": "result", "is_error": False, "result": reply, "total_cost_usd": 0.1}))
EOF
    chmod +x "$TEST_DIR/agent"
    export KNOWLEDGE_READS_CLAUDE_BIN="$TEST_DIR/agent"
    : >"$FAKE_LOG"
}

# write_outbox <path> [<stopped>] [<lost>] [<commit>] [<answered>] [<repeated, JSON>] [<given up>] —
# one fix, a question for Theo, a question for everyone; read at the fixture's HEAD unless a
# commit is given.
write_outbox() {
    local stopped="${2:-null}" lost="${3:-0}" commit="${4:-$(git -C "$REPO" rev-parse --short HEAD)}"
    local answered="${5:-6}" repeated="${6:-[]}" given_up="${7:-0}"
    [[ "$stopped" == null ]] || stopped="\"$stopped\""
    cat > "$1" <<JSON
{"run": {"today": "2026-12-14", "commit": "$commit", "did": ["change", "cycle"], "calls": 6, "dollars": 1.5,
         "lost": $lost, "answered": $answered, "repeated": $repeated, "stopped": $stopped,
         "counts": {"flags": 3, "fixes": 1, "questions": 2, "none": 0, "gaps_counted": 0, "skipped_ids": 0, "given_up": $given_up},
         "cycle": {"done": 3, "of": 20, "opened": "2026-12-01"}},
 "items": [
  {"id": "aaaaaaaaaaaaaaa1", "keys": ["aaaa00000001"], "type": "fix", "ask": "everyone", "domain": "workshop",
   "question": "The pages say the seed orders are paid each April; a later record says May. Change it to May?",
   "answers": [{"label": "Yes, change it", "change": "Seed orders are paid each May."}, {"label": "No, leave it", "change": "nothing"}],
   "tried": "The later record is dated and names May.",
   "change": {"wrong": [{"file": "knowledge/workshop/README.md", "line": 3, "text": "Seed orders for Fernhill are paid each April."}],
              "correction": "Seed orders are paid each May.", "ground": "later-dated", "settled_by": []}},
  {"id": "bbbbbbbbbbbbbbb2", "keys": ["bbbb00000002"], "type": "question", "ask": "Theo", "domain": "workshop",
   "question": "Does the workshop still open on Saturday mornings?",
   "answers": [{"label": "Yes", "change": "nothing changes"}, {"label": "Moved to Sundays", "change": "the workshop opens on Sunday mornings"}],
   "lines": [{"file": "knowledge/workshop/hours.md", "line": 3, "text": "- Open: Saturdays 9:00-12:00."}],
   "tried": "The hours page gives Saturdays and is not dated."},
  {"id": "ccccccccccccccc3", "keys": ["cccc00000003"], "type": "question", "ask": "everyone", "domain": "workshop",
   "question": "Who sharpens the lathe tools now?",
   "answers": [{"label": "Northside Tools", "change": "the lathe tools are sharpened by Northside Tools"}, {"label": "Still Edgewise", "change": "nothing changes"}],
   "lines": [{"file": "knowledge/workshop/suppliers.md", "line": 3, "text": "- Sharpening: Edgewise Supply."}],
   "tried": "No page names who sharpens them since the old supplier closed."}
 ]}
JSON
}

# settle_saturday [<evidence JSON>] — the reply for the Saturday question: settled on answer 1, by
# the rota line unless other evidence is given.
ROTA='[{"file": "knowledge/workshop/rota.md", "line": 3, "text": "- 2026-11-02: the workshop opens on Sunday mornings from this week."}]'
settle_saturday() {
    cat >"$FAKE_ANSWERS/Saturday.json" <<EOF
{"settled": true, "answer": 1, "evidence": ${1:-$ROTA},
 "why": "The rota, dated 2026-11-02, moves the opening to Sunday mornings.",
 "looked_at": "Read the hours page, the rota and the history of the hours line."}
EOF
}

job() { python3 "$REPO/scripts/knowledge-reads-job.py" --minutes 1 "$@"; }
q() { python3 "$REPO/scripts/needs-human.py" "$@"; }
resolved() { cat "$(ls -d "$REPO"/tmp/knowledge-reads/routine-* | tail -1)/reader/outbox.resolved.json"; }
calls() { local n; n="$(wc -l <"$FAKE_LOG" | tr -d ' ')"; echo "$n"; }

# with_real_reader — swap the stand-in for the real scripts/knowledge-reads.py, and set up the
# reads harness's own stand-ins for the agent CLI and the usage gauge, taken from
# test-knowledge-reads.sh so the two stay in step: the agent flags the seed-order line against
# the inspection line, decides a fix on a later-dated line, and a second call confirms it; the
# gauge reports a week half gone and 1% spent.
READS_HARNESS="$SCRIPT_DIR/test-knowledge-reads.sh"
with_real_reader() {
    local fn prog
    for fn in make_agent make_gauge window flag_orders fix_orders; do
        prog="/^$fn() {/,/^}/p"   # a variable: bash 3.2 brace-expands it inside "$(…"…")"
        eval "$(sed -n "$prog" "$READS_HARNESS")"
    done
    eval "$(grep -E '^(INSPECTION|FIXQ|CONFIRMED)=' "$READS_HARNESS")"
    cp "$REAL_READER" "$REPO/scripts/knowledge-reads.py"
    echo '{"subject": "the garden club", "domains": ["garden", "workshop"], "pace": 5, "max_gap_questions": 2}' >"$REPO/knowledge-reads.json"
    "${GIT[@]}" -C "$REPO" add -A
    "${GIT[@]}" -C "$REPO" commit -qm "the real reader"
    git -C "$REPO" push -q origin HEAD 2>/dev/null
    make_agent; make_gauge
    window weekly_all 1 302400 604800 >"$FAKE_GAUGE"
    flag_orders; fix_orders '"later-dated"' "$INSPECTION" "$FIXQ"
    echo "$CONFIRMED" >"$FAKE_ANSWERS/confirm.json"
}

# ---------------------------------------------------------------------------
# The job around the reader
# ---------------------------------------------------------------------------

test_job_reads_takes_and_prints_one_line() {
    write_outbox "$TEST_DIR/outbox.json"
    local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
    assert_eq 1 "$(wc -l <<<"$out" | tr -d ' ')" "one line" || return 1
    assert_eq "knowledge reads: 3 items wait for a person (Ines 2, Theo 1): 1 fix, 2 questions; 3 new today; 0 of 2 questions given a proposed answer from the repository; the month's full read 3 of 20, opened 2026-12-01." "$out" || return 1
    local args; args="$(cat "$FAKE_ARGV_LOG")"
    assert_contains "$args" "run --routine --settings $REPO/knowledge-reads.json --members Ines,Theo --skip-ids $REPO/tmp/knowledge-reads/routine-" || return 1
    assert_contains "$args" "--state $REPO/local/knowledge-reads/state.json" || return 1
    local own='--out [^ ]*/tmp/knowledge-reads/routine-[0-9-]+/reader([[:space:]]|$)'
    [[ "$args" =~ $own ]] || { echo "the reader was not given its own directory: $args"; return 1; }
    assert_eq Theo "$(q get bbbbbbbbbbbbbbb2 | jq -r .for)" "the outbox reached the ledger" || return 1
    assert_eq knowledge-reads "$(q get bbbbbbbbbbbbbbb2 | jq -r .source)" "taken as the reads' own" || return 1
    [[ -f "$REPO/local/needs-human/ledger.json" ]] || { echo "the ledger is not in local/"; return 1; }
    git -C "$REPO" diff --quiet || { echo "a run changed a page"; return 1; }
}

test_job_hands_the_reader_every_line_the_ledger_holds() {
    write_outbox "$TEST_DIR/outbox.json"
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job >/dev/null || return 1
    q decline ccccccccccccccc3 >/dev/null || return 1
    q add --kind knowledge-question --source session --for Ines --root "$REPO" --line knowledge/garden/README.md:3 \
        --question "Is the greenhouse still by the east wall?" --answer Yes "nothing" --answer No "the greenhouse moved" \
        --tried "The garden page is not dated." >/dev/null || return 1
    local key; key="$(q open Ines | jq -r '.[] | select(.source == "session") | .keys[0]')"
    job >/dev/null   # no outbox this time: the run fails; the skip list is what matters
    local skip; skip="$(sed -n '/--skip--/,$p' "$FAKE_ARGV_LOG")"
    assert_contains "$skip" "line:aaaa00000001" || return 1
    assert_contains "$skip" "line:bbbb00000002" || return 1
    assert_contains "$skip" "ccccccccccccccc3" "a settled id" || return 1
    assert_contains "$skip" "line:$key" "an open item another source raised"
}

# lost_run <stopped> <lost> <answered> [<repeated, JSON>] [<given up>] — a run whose reader
# exits 3: sets $out and $rc.
lost_run() {
    write_outbox "$TEST_DIR/outbox.json" "$1" "$2" "" "${@:3}"
    out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" FAKE_READS_EXIT=3 job)"; rc=$?
}

test_job_warns_on_an_isolated_loss_and_keeps_the_items() {
    local out rc; lost_run null 1 5
    assert_eq 0 "$rc" "exit" || return 1
    assert_contains "$out" "knowledge reads: attention — the reader lost 1 call, to be read again in a later run; 3 items wait" || return 1
    assert_eq queued "$(q get aaaaaaaaaaaaaaa1 | jq -r .status)" "the items found are still queued" || return 1
    assert_eq 2 "$(resolved | jq -r .run.resolve.asked)" "the questions of a run that lost calls are still researched" || return 1
    lost_run pace 1 5
    assert_eq 0 "$rc" "with a stop at the pace line: exit" || return 1
    assert_contains "$out" "attention — the reader lost 1 call" || return 1
    assert_contains "$out" "stopped at the pace line"
}

test_job_fails_on_a_loss_that_is_not_isolated() {
    local out rc; lost_run null 1 5 '["change change:knowledge/garden/log.md"]'
    assert_eq 1 "$rc" "repeated: exit" || return 1
    assert_contains "$out" "failed — the reader lost 1 call, repeating an earlier run's loss of change change:knowledge/garden/log.md; 3 items wait" || return 1
    assert_eq queued "$(q get aaaaaaaaaaaaaaa1 | jq -r .status)" "the items found are still queued" || return 1
    lost_run null 1 5 '["gaps pick"]' 1
    assert_eq 1 "$rc" "given up: exit" || return 1
    assert_contains "$out" "loss of gaps pick (1 given up)" || return 1
    lost_run null 2 0
    assert_eq 1 "$rc" "every call lost: exit" || return 1
    assert_contains "$out" "failed — the reader lost 2 calls and got no answer from any" || return 1
    lost_run gauge 1 5
    assert_eq 1 "$rc" "the gauge too: exit" || return 1
    assert_contains "$out" "failed — the usage gauge could not be read" || return 1
    assert_contains "$out" "the reader lost 1 call, to be read again" "the loss is still named" || return 1
    lost_run null 1 null null
    assert_eq 1 "$rc" "an outbox that does not say: exit" || return 1
    assert_contains "$out" "failed — the reader lost 1 call;"
}

test_job_names_a_loss_beside_another_failure() {
    write_outbox "$TEST_DIR/outbox.json" null 1 "" 5
    python3 - "$TEST_DIR/outbox.json" <<'PY' || return 1
import json, sys
o = json.load(open(sys.argv[1])); o["items"].append({"id": "short", "type": "fix"}); json.dump(o, open(sys.argv[1], "w"))
PY
    local out rc; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" FAKE_READS_EXIT=3 job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "failed — the ledger refused 1 malformed item" || return 1
    assert_contains "$out" "the reader lost 1 call"
}

test_job_weighs_the_real_readers_losses() {
    with_real_reader || return 1
    local out rc
    out="$(FAKE_FAIL_KIND=thing job --minutes 5)"; rc=$?
    assert_eq 0 "$rc" "a first loss, with the line: $out" || return 1
    assert_contains "$out" "attention — the reader lost 1 call" || return 1
    out="$(FAKE_FAIL_KIND=thing job --minutes 5)"; rc=$?
    assert_eq 1 "$rc" "the same job lost again, with the line: $out" || return 1
    assert_contains "$out" "failed — the reader lost 1 call, repeating an earlier run's loss of cycle thing:"
}

test_job_fails_when_the_gauge_could_not_be_read() {
    local out rc; out="$(FAKE_READS_EXIT=4 FAKE_STDERR="The login has expired; run claude login." job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "the usage gauge could not be read (The login has expired; run claude login)" || return 1
    assert_not_contains "$out" "left no outbox"
}

test_job_takes_an_outbox_whatever_the_exit() {
    write_outbox "$TEST_DIR/outbox.json"
    local out rc; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" FAKE_READS_EXIT=7 FAKE_STDERR="Traceback: boom" job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "the reader crashed (exit 7): Traceback: boom" || return 1
    assert_eq queued "$(q get aaaaaaaaaaaaaaa1 | jq -r .status)" "the outbox of a crashed run is still taken"
}

test_job_names_a_run_holding_the_readers_lock() {
    local out rc; out="$(FAKE_READS_EXIT=5 FAKE_STDERR="knowledge-reads: another run holds the lock; nothing done" job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "failed — another run holds the reader's lock, so nothing was read" || return 1
    assert_not_contains "$out" "crashed"
}

test_job_fails_when_no_outbox_is_left() {
    local out rc; out="$(job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "the reader left no outbox"
}

test_job_fails_on_any_other_reader_exit() {
    local out rc; out="$(FAKE_READS_EXIT=2 job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "the reader crashed (exit 2): fake reader done"
}

test_job_fails_when_the_reader_is_missing() {
    rm "$REPO/scripts/knowledge-reads.py"
    local out rc; out="$(job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "the reader scripts/knowledge-reads.py is not in the checkout"
}

test_job_fails_on_bad_settings_before_reading() {
    echo '{"members": ["Ines"], "curator": "Theo", "per_person_daily": 3}' > "$TEST_DIR/s.json"
    local out rc; out="$(job --ledger-settings "$TEST_DIR/s.json")"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "curator must be one of members" || return 1
    [[ ! -f "$FAKE_ARGV_LOG" ]] || { echo "the reader ran under bad ledger settings"; return 1; }
    echo '{"subject": "the garden club", "pace": -1}' > "$TEST_DIR/r.json"
    out="$(job --settings "$TEST_DIR/r.json")"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "knowledge reads: failed — $TEST_DIR/r.json: \"pace\" must be a number of points" || return 1
    [[ ! -f "$FAKE_ARGV_LOG" ]] || { echo "the reader ran under bad settings"; return 1; }
}

test_job_fails_on_malformed_items() {
    cat > "$TEST_DIR/bad.json" <<JSON
{"run": {"today": "2026-12-14", "commit": "$(git -C "$REPO" rev-parse --short HEAD)", "stopped": null, "cycle": {"done": 0, "of": 0}}, "items": [{"id": "short", "type": "fix"}]}
JSON
    local out rc; out="$(FAKE_OUTBOX="$TEST_DIR/bad.json" job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "the ledger refused 1 malformed item: short"
}

test_job_reports_a_stop_at_the_pace_line_as_ok() {
    write_outbox "$TEST_DIR/outbox.json" pace
    local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
    assert_contains "$out" "stopped at the pace line, goes on in a later run"
}

test_job_names_a_stuck_item() {
    write_outbox "$TEST_DIR/outbox.json"
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job >/dev/null || return 1
    q sent bbbbbbbbbbbbbbb2 >/dev/null || return 1
    local later; later="$(python3 -c 'import datetime as d; print((d.datetime.now().astimezone()+d.timedelta(days=4, hours=1)).isoformat())')"
    local out; out="$(NEEDS_HUMAN_NOW="$later" FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
    assert_contains "$out" "Theo has left an item unanswered 4 days"
}

test_job_prunes_only_its_own_old_run_directories() {
    local runs="$REPO/tmp/knowledge-reads" old recent
    old="$(python3 -c 'import datetime as d; print((d.date.today()-d.timedelta(days=20)).isoformat())')"
    recent="$(python3 -c 'import datetime as d; print((d.date.today()-d.timedelta(days=3)).isoformat())')"
    mkdir -p "$runs/routine-$old-110000" "$runs/routine-$old-110000-2" "$runs/routine-$recent-110000" "$runs/day-old-study" "$runs/$old-1100"
    write_outbox "$TEST_DIR/outbox.json"
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job >/dev/null || return 1
    [[ ! -d "$runs/routine-$old-110000" && ! -d "$runs/routine-$old-110000-2" ]] || { echo "a run past 14 days was kept"; return 1; }
    [[ -d "$runs/routine-$recent-110000" ]] || { echo "a recent run was pruned"; return 1; }
    [[ -d "$runs/day-old-study" && -d "$runs/$old-1100" ]] || { echo "pruned what is not a routine run"; return 1; }
}

test_job_meets_the_real_reader() {
    with_real_reader || return 1
    local out rc; out="$(job --minutes 5)"; rc=$?
    assert_eq 0 "$rc" "exit, with the line: $out" || return 1
    assert_contains "$out" "1 item waits for a person (Ines 1): 1 fix" || return 1
    local runs; runs="$(ls -d "$REPO"/tmp/knowledge-reads/routine-*/reader)"
    [[ -f "$runs/outbox.json" ]] || { echo "the reader wrote no outbox in its own directory"; return 1; }
    local item; item="$(q next Ines)" || return 1
    assert_eq knowledge-fix "$(jq -r .kind <<<"$item")" "the curator's next item" || return 1
    assert_eq "knowledge/workshop/README.md" "$(jq -r '.change.wrong[0].file' <<<"$item")" || return 1
    [[ "$(jq -r '.keys | length' <<<"$item")" -ge 1 ]] || { echo "the item carries no line keys"; return 1; }
    git -C "$REPO" diff --quiet -- knowledge || { echo "a read changed a page"; return 1; }
    # a second run the same day hands the reader the open item's line keys and finds it held
    out="$(job --minutes 5)"; rc=$?
    assert_eq 0 "$rc" "second run, with the line: $out" || return 1
    local skip; skip="$(cat "$(ls -d "$REPO"/tmp/knowledge-reads/routine-* | tail -1)/skip-ids.txt")"
    assert_contains "$skip" "line:" "the open item's keys in the skip list"
}

# ---------------------------------------------------------------------------
# The resolve step
# ---------------------------------------------------------------------------

test_resolve_a_settled_question_gets_a_proposal_for_the_curator() {
    write_outbox "$TEST_DIR/outbox.json"; settle_saturday
    local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
    assert_contains "$out" "1 of 2 questions given a proposed answer from the repository" || return 1
    local it; it="$(q get bbbbbbbbbbbbbbb2)"
    assert_eq 1 "$(jq -r .proposed.answer <<<"$it")" "the proposed answer" || return 1
    assert_eq "knowledge/workshop/rota.md 3" "$(jq -r '.proposed.evidence[0] | "\(.file) \(.line)"' <<<"$it")" "its evidence" || return 1
    assert_contains "$(jq -r .proposed.why <<<"$it")" "moves the opening to Sunday" || return 1
    assert_eq Ines "$(jq -r .for <<<"$it")" "a proposal goes to the curator" || return 1
    assert_eq Theo "$(jq -r .asked_of <<<"$it")" "whom the reader meant to ask is kept" || return 1
    assert_eq "knowledge-question queued 2" "$(jq -r '"\(.kind) \(.status) \(.answers | length)"' <<<"$it")" "still a question, waiting" || return 1
    assert_eq "Yes|Moved to Sundays" "$(jq -r '[.answers[].label] | join("|")' <<<"$it")" "its answers unchanged" || return 1
    assert_eq null "$(q get ccccccccccccccc3 | jq -r .proposed)" "an unsettled question has no proposal" || return 1
    git -C "$REPO" diff --quiet || { echo "a proposal changed a page"; return 1; }
    # the call: the question, its answers, its lines and their history, in a copy of the commit read
    local call; call="$(grep Saturday "$FAKE_LOG")"
    assert_contains "$(jq -r .prompt <<<"$call")" "1. Moved to Sundays — the workshop opens on Sunday mornings" || return 1
    assert_contains "$(jq -r .prompt <<<"$call")" "knowledge/workshop/hours.md:3: - Open: Saturdays 9:00-12:00." || return 1
    assert_contains "$(jq -r .prompt <<<"$call")" "commit $(git -C "$REPO" rev-parse --short=7 HEAD)" "the line's history" || return 1
    assert_contains "$(jq -c .argv <<<"$call")" '"--tools","Read,Grep,Glob"' "file tools only" || return 1
    assert_contains "$(jq -c .argv <<<"$call")" '"--restricted"' || return 1
    [[ "$(jq -r .cwd <<<"$call")" != "$REPO"* ]] || { echo "the call ran in the checkout, not a copy"; return 1; }
    assert_eq '["knowledge","knowledge-reads.json","needs-human.json","scripts"]' "$(jq -c '.holds | map(select(. != ".gitignore"))' <<<"$call")" "tracked files only, no local/ or tmp/" || return 1
    [[ -z "$(ls "$TMPDIR" | grep knowledge-reads)" ]] || { echo "the copy was left behind"; return 1; }
}

test_resolve_drops_a_proposal_its_evidence_does_not_hold() {
    write_outbox "$TEST_DIR/outbox.json"
    printf '\n- 2026-12-01: Sundays from now on.\n' >>"$REPO/knowledge/workshop/rota.md"   # in the checkout, not the commit read
    local bad
    for bad in \
        '[{"file": "knowledge/workshop/rota.md", "line": 3, "text": "- 2026-11-02: the workshop opens on Sunday afternoons."}]' \
        '[{"file": "knowledge/workshop/rota.md", "line": 2, "text": "- 2026-11-02: the workshop opens on Sunday mornings from this week."}]' \
        '[{"file": "knowledge/workshop/rota.md", "line": 5, "text": "- 2026-12-01: Sundays from now on."}]' \
        '[{"file": "../exobrain/knowledge/workshop/rota.md", "line": 3, "text": "- 2026-11-02: the workshop opens on Sunday mornings from this week."}]' \
        '[{"file": "knowledge/workshop/hours.md", "line": 3, "text": "- Open: Saturdays 9:00-12:00."}]' \
        "[$(jq -c '.[0]' <<<"$ROTA"), {\"file\": \"knowledge/workshop/rota.md\", \"line\": 9, \"text\": \"invented\"}]"; do
        rm -rf "$REPO/local" "$REPO/tmp"; : >"$FAKE_LOG"
        settle_saturday "$bad"
        local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
        local it; it="$(q get bbbbbbbbbbbbbbb2)"
        assert_eq null "$(jq -r .proposed <<<"$it")" "a proposal on: $bad" || return 1
        assert_eq Theo "$(jq -r .for <<<"$it")" "routed as the reader wrote it" || return 1
        assert_contains "$(jq -r .tried <<<"$it")" "Searched the repository: Read the hours page, the rota and the history" "the account is kept" || return 1
        assert_contains "$out" "0 of 2 questions given a proposed answer" || return 1
    done
}

# make_clone <name> — a clone under src/: one tracked page, and an untracked draft and .env beside it.
make_clone() {
    local c="$REPO/src/$1"
    git init -q "$c"
    printf '# Toolshed\n\n- 2026-10-05: lathe tools are now sharpened by Northside Tools.\n' >"$c/NOTES.md"
    "${GIT[@]}" -C "$c" add NOTES.md
    "${GIT[@]}" -C "$c" commit -qm notes
    echo "TOKEN=untracked-secret" >"$c/.env"
    echo "an untracked draft" >"$c/draft.md"
}
# only_the_copy — the call could reach no file git does not track, and was given no directory but
# its copy and its own spill directory
only_the_copy() {
    local call; call="$(head -1 "$FAKE_LOG")"
    local files; files="$(jq -r '.files[]' <<<"$call")"
    assert_not_contains "$files" "untracked" "an untracked file of the checkout" || return 1
    assert_not_contains "$files" ".env" "a clone's .env" || return 1
    assert_not_contains "$files" "draft.md" "a clone's untracked draft" || return 1
    local dirs; dirs="$(jq -r '.argv as $a | [range(0; $a | length) | select($a[.] == "--add-dir") | $a[. + 1]][]' <<<"$call")"
    assert_eq 1 "$(grep -c . <<<"$dirs")" "one --add-dir" || return 1
    [[ "$dirs" == "$CLAUDE_CONFIG_DIR/projects/"*"/tool-results" ]] || { echo "a directory beyond the call's spill: $dirs"; return 1; }
}

test_resolve_reads_only_tracked_files_and_no_clone_by_default() {
    make_clone toolshed
    echo "untracked notes" >"$REPO/knowledge/workshop/untracked.md"
    write_outbox "$TEST_DIR/outbox.json"
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job >/dev/null || return 1
    only_the_copy || return 1
    assert_not_contains "$(head -1 "$FAKE_LOG" | jq -r '.files[]')" "NOTES.md" "a clone no setting names" || return 1
    assert_contains "$(head -1 "$FAKE_LOG" | jq -r '.files[]')" "knowledge/workshop/rota.md" "the tracked pages"
}

test_resolve_reads_a_named_clones_tracked_files() {
    make_clone toolshed
    echo '{"subject": "the garden club", "domains": ["garden", "workshop"], "clones": ["toolshed", "boathouse"]}' >"$REPO/knowledge-reads.json"
    write_outbox "$TEST_DIR/outbox.json"
    cat >"$FAKE_ANSWERS/lathe.json" <<'EOF'
{"settled": true, "answer": 0, "evidence": [{"file": "src/toolshed/NOTES.md", "line": 3, "text": "- 2026-10-05: lathe tools are now sharpened by Northside Tools."}],
 "why": "The toolshed notes, dated, name Northside Tools.", "looked_at": "Searched the toolshed clone."}
EOF
    local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
    assert_contains "$(head -1 "$FAKE_LOG" | jq -r '.files[]')" "src/toolshed/NOTES.md" "the named clone's tracked page" || return 1
    only_the_copy || return 1
    assert_contains "$out" "the clone boathouse is not under src/, so the resolve step could not read it" "a missing clone" || return 1
    assert_eq "0 src/toolshed/NOTES.md" "$(q get ccccccccccccccc3 | jq -r '"\(.proposed.answer) \(.proposed.evidence[0].file)"')" "a clone's line" || return 1
    assert_eq everyone "$(q get ccccccccccccccc3 | jq -r .asked_of)" || return 1
    assert_contains "$(head -1 "$FAKE_LOG" | jq -r .prompt)" "the other repositories under \`src/\` (toolshed)" || return 1
    # --clones wins over the settings
    rm -rf "$REPO/local" "$REPO/tmp"; : >"$FAKE_LOG"
    out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job --clones boathouse)" || { echo "$out"; return 1; }
    assert_not_contains "$(head -1 "$FAKE_LOG" | jq -r '.files[]')" "NOTES.md" "a clone the flag leaves out" || return 1
    # a read outside the copy discards the call
    rm -rf "$REPO/local" "$REPO/tmp"
    FAKE_READ="$REPO/src/toolshed/NOTES.md" FAKE_OUTBOX="$TEST_DIR/outbox.json" job >/dev/null || return 1
    assert_eq 2 "$(resolved | jq -r .run.resolve.lost)" "read outside" || return 1
    assert_eq null "$(q get ccccccccccccccc3 | jq -r .proposed)" || return 1
    echo '{"clones": ["../toolshed"]}' >"$REPO/knowledge-reads.json"
    out="$(job)" && { echo "a clone name that climbs out was taken"; return 1; }
    assert_contains "$out" '"clones" must be a list of folder names'
}

test_resolve_a_lost_or_malformed_reply_leaves_the_item_as_written() {
    write_outbox "$TEST_DIR/outbox.json"
    local out rc; out="$(FAKE_FAIL=1 FAKE_OUTBOX="$TEST_DIR/outbox.json" job)"; rc=$?
    assert_eq 0 "$rc" "a lost call is no failure of the run: $out" || return 1
    assert_contains "$out" "the resolve step lost 2 calls" || return 1
    assert_eq '{"asked":2,"proposed":0,"unsettled":0,"lost":2,"skipped":0,"stopped":null}' "$(resolved | jq -c .run.resolve)" || return 1
    jq -S '.items' "$TEST_DIR/outbox.json" >"$TEST_DIR/want.json"
    resolved | jq -S '.items' >"$TEST_DIR/got.json"
    cmp -s "$TEST_DIR/want.json" "$TEST_DIR/got.json" || { echo "a lost reply changed an item"; diff "$TEST_DIR/want.json" "$TEST_DIR/got.json"; return 1; }
    # a reply that is JSON but not the shape asked: an answer out of range, a settled one without evidence
    local bad
    for bad in '{"settled": true, "answer": 7, "evidence": '"$ROTA"', "why": "w", "looked_at": "l"}' \
               '{"settled": true, "answer": 1, "evidence": [], "why": "w", "looked_at": "l"}' \
               '{"settled": "yes", "answer": 1, "evidence": '"$ROTA"', "why": "w", "looked_at": "l"}' \
               '{"settled": false}'; do
        rm -rf "$REPO/local" "$REPO/tmp"
        echo "$bad" >"$FAKE_ANSWERS/Saturday.json"
        out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
        assert_eq 1 "$(resolved | jq -r .run.resolve.lost)" "lost: $bad" || return 1
        assert_eq "The hours page gives Saturdays and is not dated." "$(q get bbbbbbbbbbbbbbb2 | jq -r .tried)" "untouched: $bad" || return 1
        assert_eq "null Theo" "$(q get bbbbbbbbbbbbbbb2 | jq -r '"\(.proposed) \(.for)"')" "never a guess: $bad" || return 1
    done
}

test_resolve_tried_grows_on_every_question_asked() {
    write_outbox "$TEST_DIR/outbox.json"; settle_saturday
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job >/dev/null || return 1
    assert_eq "The hours page gives Saturdays and is not dated. Searched the repository: Read the hours page, the rota and the history of the hours line." \
        "$(q get bbbbbbbbbbbbbbb2 | jq -r .tried)" "a settled question" || return 1
    assert_eq "No page names who sharpens them since the old supplier closed. Searched the repository: Read the hours page and the rota; no dated line settles it." \
        "$(q get ccccccccccccccc3 | jq -r .tried)" "an unsettled question" || return 1
    assert_eq "The later record is dated and names May." "$(q get aaaaaaaaaaaaaaa1 | jq -r .tried)" "a fix is not researched"
}

test_resolve_researches_questions_only() {
    write_outbox "$TEST_DIR/outbox.json"
    echo '{"settled": true, "answer": 0, "evidence": '"$ROTA"', "why": "w", "looked_at": "l"}' >"$FAKE_ANSWERS/seed.json"
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job >/dev/null || return 1
    assert_eq 2 "$(calls)" "one call per question, none for the fix" || return 1
    grep -q "seed orders" "$FAKE_LOG" && { echo "the fix was given to the step"; return 1; }
    assert_eq "null Ines" "$(q get aaaaaaaaaaaaaaa1 | jq -r '"\(.proposed) \(.for)"')" "the fix as the reader wrote it"
}

test_resolve_stops_at_the_cap() {
    write_outbox "$TEST_DIR/outbox.json"; settle_saturday
    local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job --resolve-max 1)" || { echo "$out"; return 1; }
    assert_eq 1 "$(calls)" "calls" || return 1
    assert_eq '{"asked":1,"proposed":1,"unsettled":0,"lost":0,"skipped":1,"stopped":"cap"}' "$(resolve_block)" || return 1
    assert_contains "$out" "1 question went in unresearched (past the cap)" || return 1
    assert_eq "No page names who sharpens them since the old supplier closed." "$(q get ccccccccccccccc3 | jq -r .tried)" "past the cap: untouched"
}
resolve_block() { resolved | jq -c .run.resolve; }

test_resolve_obeys_the_clock() {
    write_outbox "$TEST_DIR/outbox.json"; settle_saturday
    local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job --minutes 0)" || { echo "$out"; return 1; }
    assert_eq 0 "$(calls)" "no call past the clock" || return 1
    assert_eq '{"asked":0,"proposed":0,"unsettled":0,"lost":0,"skipped":2,"stopped":"clock"}' "$(resolve_block)" || return 1
    assert_contains "$out" "2 questions went in unresearched (stopped at the clock)" || return 1
    assert_eq Theo "$(q get bbbbbbbbbbbbbbb2 | jq -r .for)" "taken as the reader wrote it" || return 1
    # with the step on, the reader is given less than the run's clock, so the step has time of its own
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job --minutes 30 >/dev/null || return 1
    assert_contains "$(cat "$FAKE_ARGV_LOG")" "--minutes 20 " "the reader's clock" || return 1
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job --minutes 30 --no-resolve >/dev/null || return 1
    assert_contains "$(cat "$FAKE_ARGV_LOG")" "--minutes 30 " "the reader's clock without the step"
}

test_resolve_obeys_the_budget_and_the_pace() {
    write_outbox "$TEST_DIR/outbox.json"; settle_saturday
    local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job --budget 1)" || { echo "$out"; return 1; }
    assert_contains "$(cat "$FAKE_ARGV_LOG")" "--budget 1 " "the reader gets the budget" || return 1
    assert_eq 0 "$(calls)" "the reader spent 1.5 of 1: no call" || return 1
    assert_contains "$out" "2 questions went in unresearched (stopped at the budget)" || return 1
    rm -rf "$REPO/local" "$REPO/tmp"
    echo '{"subject": "the garden club", "domains": ["garden", "workshop"], "pace": 5}' >"$REPO/knowledge-reads.json"
    printf '#!/usr/bin/env bash\necho "{\\"kind\\": \\"weekly_all\\", \\"percent\\": 90, \\"resets_at\\": $(( $(date +%%s) + 302400 )), \\"seconds\\": 604800}"\n' >"$TEST_DIR/gauge"
    chmod +x "$TEST_DIR/gauge"; export KNOWLEDGE_READS_GAUGE="$TEST_DIR/gauge"
    out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
    assert_eq 0 "$(calls)" "90% spent half way through the week: no call" || return 1
    assert_contains "$out" "2 questions went in unresearched (stopped at the pace line)"
}

test_resolve_discards_a_call_that_reads_a_secret() {
    write_outbox "$TEST_DIR/outbox.json"; settle_saturday
    local out; out="$(FAKE_READ="knowledge/.env.local" FAKE_OUTBOX="$TEST_DIR/outbox.json" job)" || { echo "$out"; return 1; }
    assert_eq 2 "$(resolved | jq -r .run.resolve.lost)" "discarded" || return 1
    assert_eq null "$(q get bbbbbbbbbbbbbbb2 | jq -r .proposed)" || return 1
    grep -rq "CONTENT" "$(ls -d "$REPO"/tmp/knowledge-reads/routine-* | tail -1)/resolve" && { echo "the transcript was kept"; return 1; }
    return 0
}

test_resolve_the_ledger_takes_the_resolved_outbox() {
    write_outbox "$TEST_DIR/outbox.json"; settle_saturday
    FAKE_OUTBOX="$TEST_DIR/outbox.json" job >/dev/null || return 1
    local run; run="$(ls -d "$REPO"/tmp/knowledge-reads/routine-* | tail -1)"
    assert_eq null "$(jq -r '.items[1].proposed' "$run/reader/outbox.json")" "the reader's own outbox is left as written" || return 1
    assert_eq 1 "$(jq -r '.items[1].proposed.answer' "$run/reader/outbox.resolved.json")" "the resolved one beside it" || return 1
    assert_eq '{"asked":2,"proposed":1,"unsettled":1,"lost":0,"skipped":0,"stopped":null}' "$(jq -c .run.resolve "$run/reader/outbox.resolved.json")" || return 1
    assert_eq "proposed unsettled" "$(jq -r '[.questions[].outcome] | join(" ")' "$run/resolve.json")" "each question's outcome kept" || return 1
    assert_eq 1 "$(q get bbbbbbbbbbbbbbb2 | jq -r .proposed.answer)" "the ledger took the resolved outbox"
}

test_resolve_off_takes_the_readers_outbox() {
    write_outbox "$TEST_DIR/outbox.json"; settle_saturday
    local out; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job --no-resolve)" || { echo "$out"; return 1; }
    assert_eq 0 "$(calls)" "no call" || return 1
    [[ -z "$(ls "$REPO"/tmp/knowledge-reads/routine-*/reader/outbox.resolved.json 2>/dev/null)" ]] || { echo "a resolved outbox was written"; return 1; }
    assert_eq "null Theo" "$(q get bbbbbbbbbbbbbbb2 | jq -r '"\(.proposed) \(.for)"')" || return 1
    assert_not_contains "$out" "proposed answer"
}

test_resolve_a_crash_still_takes_the_readers_outbox() {
    write_outbox "$TEST_DIR/outbox.json" null 0 deadbee
    local out rc; out="$(FAKE_OUTBOX="$TEST_DIR/outbox.json" job)"; rc=$?
    assert_eq 1 "$rc" "exit" || return 1
    assert_contains "$out" "the resolve step crashed (RuntimeError: the commit read, 'deadbee', is not in the checkout), so the reader's outbox went in as it was" || return 1
    assert_eq queued "$(q get bbbbbbbbbbbbbbb2 | jq -r .status)"
}

# ---------------------------------------------------------------------------

echo
printf "${BOLD}knowledge reads job${RESET}\n"
run_test "job: reads, takes, prints one line"            test_job_reads_takes_and_prints_one_line
run_test "job: hands the reader every held line"         test_job_hands_the_reader_every_line_the_ledger_holds
run_test "job: an isolated loss warns, items kept"       test_job_warns_on_an_isolated_loss_and_keeps_the_items
run_test "job: a loss that is not isolated fails"        test_job_fails_on_a_loss_that_is_not_isolated
run_test "job: a loss is named beside another failure"   test_job_names_a_loss_beside_another_failure
run_test "job: unreadable gauge fails, with the reason"  test_job_fails_when_the_gauge_could_not_be_read
run_test "job: an outbox is taken whatever the exit"     test_job_takes_an_outbox_whatever_the_exit
run_test "job: a held reader lock is named, a failure"   test_job_names_a_run_holding_the_readers_lock
run_test "job: no outbox fails"                          test_job_fails_when_no_outbox_is_left
run_test "job: any other reader exit fails"              test_job_fails_on_any_other_reader_exit
run_test "job: missing reader fails"                     test_job_fails_when_the_reader_is_missing
run_test "job: bad settings fail before reading"         test_job_fails_on_bad_settings_before_reading
run_test "job: malformed items fail"                     test_job_fails_on_malformed_items
run_test "job: a pace stop is ok"                        test_job_reports_a_stop_at_the_pace_line_as_ok
run_test "job: names a stuck item"                       test_job_names_a_stuck_item
run_test "job: prunes only its own old runs"             test_job_prunes_only_its_own_old_run_directories
run_test "resolve: settled -> proposed, to the curator"  test_resolve_a_settled_question_gets_a_proposal_for_the_curator
run_test "resolve: evidence must hold at the commit"     test_resolve_drops_a_proposal_its_evidence_does_not_hold
run_test "resolve: tracked files only, no clone unasked"  test_resolve_reads_only_tracked_files_and_no_clone_by_default
run_test "resolve: a named clone's tracked files"        test_resolve_reads_a_named_clones_tracked_files
run_test "resolve: lost or malformed reply, untouched"   test_resolve_a_lost_or_malformed_reply_leaves_the_item_as_written
run_test "resolve: tried grows on every question asked"  test_resolve_tried_grows_on_every_question_asked
run_test "resolve: questions only"                       test_resolve_researches_questions_only
run_test "resolve: the cap"                              test_resolve_stops_at_the_cap
run_test "resolve: the clock"                            test_resolve_obeys_the_clock
run_test "resolve: the budget and the pace"              test_resolve_obeys_the_budget_and_the_pace
run_test "resolve: a secret read is discarded"           test_resolve_discards_a_call_that_reads_a_secret
run_test "resolve: the ledger takes the resolved outbox" test_resolve_the_ledger_takes_the_resolved_outbox
run_test "resolve: --no-resolve takes the reader's"      test_resolve_off_takes_the_readers_outbox
run_test "resolve: a crash takes the reader's outbox"    test_resolve_a_crash_still_takes_the_readers_outbox
run_test "seam: the real reader, outbox in, item out"    test_job_meets_the_real_reader
run_test "seam: the real reader's loss, once and again"  test_job_weighs_the_real_readers_losses

echo
if [[ $TESTS_FAILED -eq 0 ]]; then
    printf "${GREEN}${BOLD}%d/%d passed${RESET}\n" "$TESTS_PASSED" "$TESTS_RUN"
    exit 0
fi
printf "${RED}${BOLD}%d/%d failed${RESET}:\n" "$TESTS_FAILED" "$TESTS_RUN"
for f in ${FAILURES[@]+"${FAILURES[@]}"}; do printf "  ${RED}- %s${RESET}\n" "$f"; done
exit 1
