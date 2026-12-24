#!/usr/bin/env bash
# covers: scripts/knowledge-reads.py — which pages a read takes and leaves out (raw, timeline, generated), the knowledge folder, what an incremental read narrows to, how flags are pooled, decided and capped, the bar a fix must meet, the shape and addressee of a question, `tried` on every item, item ids and skipping, the outbox, settings and members, the model, the pace, budget and clock guards, and the routine's state
# test-knowledge-reads.sh — tests for scripts/knowledge-reads.py with stand-ins for the agent
# CLI and the usage gauge: the slices a run reads (a raw capture, a change log and a generated
# page left out, a large domain read by sub-folder), the knowledge folder, an incremental read, flags pooled with duplicates and unanchored flags dropped, a call that
# reads outside its copy discarded; the decide step — a fix that meets the bar only with its
# ground, its settling lines and a second call's confirmation, which sees the lines and never
# the first call's reasoning, and then becomes a yes-or-no item for everyone; a fix that fails the bar turned into a question; a question kept only
# in its final shape and asked of the member whose fact it is, as "you"; what each item says
# was tried; gap flags capped by one picking call; a stable item id and --skip-ids; the
# outbox's exact shape; the settings file and the members needs-human.json names; the model
# from models.json; the pace guard on weekly and five-hour windows, the gauge that cannot be
# read, the budget and the clock; the routine's change marker, gap read and cycle, its state
# written after each job and its default places. Each test builds a small made-up tree (a
# garden, a workshop, an orchard) in a temp dir — no real pages, no agent, no network.
#
#   skills/exobrain-tests/unit/test-knowledge-reads.sh            # run all
#   skills/exobrain-tests/unit/test-knowledge-reads.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"
READS="${KNOWLEDGE_READS_UNDER_TEST:-$REPO_DIR/scripts/knowledge-reads.py}"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; BOLD='\033[1m'; RESET='\033[0m'

run_test() {
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-58s${RESET} " "$name"
    TEST_DIR="$(mktemp -d)"
    mkdir -p "$TEST_DIR/tmp" "$TEST_DIR/cfg"
    # errexit holds only outside a condition: the test runs as a plain command, its status read after
    ( set -e; export TMPDIR="$TEST_DIR/tmp" CLAUDE_CONFIG_DIR="$TEST_DIR/cfg"; "$@" ) >"$TEST_DIR/.out" 2>&1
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
has()  { grep -qF -- "$2" "$1" || die "$1 lacks: $2"; }
lacks() { ! grep -qF -- "$2" "$1" || die "$1 has: $2"; }
eq() { [[ "$1" == "$2" ]] || die "${3:-value}: got '$1', expected '$2'"; }
count() { grep -c -- "$2" "$1" || true; }
# ob <dir> <python expression over o, the outbox>: prints its value
ob() { python3 -c "import json,sys; o=json.load(open(sys.argv[1]+'/outbox.json')); print($2)" "$1"; }
# st <file> <python expression over s, the state>
st() { python3 -c "import json,sys; s=json.load(open(sys.argv[1])); print($2)" "$1"; }

GIT=(git -c user.email=t@example.test -c user.name=test)

# A synthetic instance: two small domains that share one name, one large domain with two
# sub-folders, and the files a read must leave out: a raw capture, a change log and a
# generated page, each naming Fernhill.
make_repo() {
    local r="$TEST_DIR/repo"
    mkdir -p "$r/knowledge/garden/_meta" "$r/knowledge/garden/_raw" \
             "$r/knowledge/workshop" "$r/knowledge/orchard/north" "$r/knowledge/orchard/south" "$r/scripts"
    printf '# Garden\n\nThe greenhouse Fernhill stands by the east wall.\nFernhill was inspected in 2024.\n' >"$r/knowledge/garden/README.md"
    printf '# Garden log\n\nA plain line.\n' >"$r/knowledge/garden/log.md"
    printf '# open\n' >"$r/knowledge/garden/_meta/open-questions.md"
    printf '# raw capture\nFernhill\n' >"$r/knowledge/garden/_raw/scan.md"
    printf '# Workshop\n\nSeed orders for Fernhill are paid each April.\nA second plain line.\n' >"$r/knowledge/workshop/README.md"
    printf '# Orchard\n\nOverview.\n' >"$r/knowledge/orchard/README.md"
    python3 -c "print('# North\n\n' + ' '.join(['word'] * 7000))" >"$r/knowledge/orchard/north/a.md"
    python3 -c "print('# South\n\n' + ' '.join(['word'] * 7000))" >"$r/knowledge/orchard/south/b.md"
    printf '# Timeline\n\n| 2024-03-01 | Fernhill was glazed |\n' >"$r/knowledge/garden/TIMELINE.md"
    printf -- '---\ngenerated: true\n---\n\n# Index\n\nThe page on Fernhill.\n' >"$r/knowledge/garden/index.md"
    git -C "$r" init -q -b trunk
    "${GIT[@]}" -C "$r" add -A
    "${GIT[@]}" -C "$r" commit -q -m base
    echo "$r"
}

# The stand-in agent: logs what it was asked, answers from files the test wrote.
make_agent() {
    cat >"$TEST_DIR/agent" <<'EOF'
#!/usr/bin/env python3
import json, os, signal, sys, pathlib, time
argv = sys.argv[1:]
prompt = argv[argv.index("-p") + 1]
if "were added or changed" in prompt:
    kind = "change"; what = prompt.split("These lines of `")[1].split("`")[0] + ":" + ",".join(
        l.split(":")[0] for l in prompt.split("stands now):")[1].split("For each,")[0].strip().splitlines())
elif 'that mention "' in prompt:
    kind = "thing"; what = prompt.split('that mention "')[1].split('"')[0]
elif "Decide what should happen" in prompt:
    kind = "decide"; what = ""
elif "You are checking a correction proposed" in prompt:
    kind = "confirm"; what = ""
elif "Write the one question that asks for that yes" in prompt:
    kind = "fixq"; what = ""
elif "Reviewers found these gaps" in prompt:
    kind = "pick"; what = ""
elif "write the one question to put to a person" in prompt:
    kind = "question"; what = ""
else:
    kind = "gaps" if "Do not look for contradictions" in prompt else "folder"
    what = ",".join(l[2:] for l in prompt.splitlines() if l.startswith("- " + os.environ.get("FAKE_ROOT", "knowledge") + "/"))
log = os.environ["FAKE_LOG"]
with open(log, "a") as fh:
    fh.write(f"{kind}|{what}\n")
with open(log + "." + kind, "a") as fh:   # the prompts of each kind, for tests that read them
    fh.write(prompt + "\n")
with open(log + ".argv", "a") as fh:
    fh.write(json.dumps(argv[argv.index("-p") + 2:]) + "\n")
with open(log + ".pids", "a") as fh:
    fh.write(f"{os.getpid()}\n")
n = sum(1 for _ in open(log))
if os.environ.get("FAKE_KILL_ON") == str(n) or os.environ.get("FAKE_KILL_KIND") == kind:
    os.kill(os.getppid(), signal.SIGKILL)               # the run is killed while this call runs
    sys.exit(1)
if os.environ.get("FAKE_SLEEP"):
    time.sleep(float(os.environ["FAKE_SLEEP"]))
if os.environ.get("FAKE_TIMES"):                          # when each call ran, to see calls overlap
    t0 = time.time(); time.sleep(0.4)
    with open(os.environ["FAKE_TIMES"], "a") as fh:
        fh.write(f"{t0} {time.time()}\n")
if os.environ.get("FAKE_FAIL") or os.environ.get("FAKE_FAIL_KIND") == kind \
        or (os.environ.get("FAKE_FAIL_MATCH") and os.environ["FAKE_FAIL_MATCH"] in prompt):
    sys.exit(1)
once = os.environ.get("FAKE_FAIL_ONCE")
if once and not os.path.exists(once):
    open(once, "w").close()
    print(json.dumps({"type": "result", "is_error": False, "result": "not json at all", "total_cost_usd": 0.5}))
    sys.exit(0)
outside = os.environ.get("FAKE_OUTSIDE")
if outside:                                               # a file tool used on this path, and what it returned
    if outside == "SPILL":
        outside = argv[argv.index("--add-dir") + 1] + "/big-result.txt"
    elif outside == "SPILL_OTHER_SESSION":                # as the CLI saves one: the copy's project dir, its own session id
        project = os.path.dirname(os.path.dirname(argv[argv.index("--add-dir") + 1]))
        outside = project + "/00000000-0000-0000-0000-000000000000/tool-results/big.txt"
    print(json.dumps({"type": "assistant", "message": {"content": [
        {"type": "tool_use", "id": "t1", "name": "Read", "input": {"file_path": outside}}]},
        "session_id": argv[argv.index("--session-id") + 1]}))
    if not os.environ.get("FAKE_OUTSIDE_UNSEEN"): print(json.dumps({"type": "user", "message": {"content": [
        {"type": "tool_result", "tool_use_id": "t1", "is_error": bool(os.environ.get("FAKE_OUTSIDE_REFUSED")),
         "content": "refused" if os.environ.get("FAKE_OUTSIDE_REFUSED") else "OUTSIDE-CONTENT"}]}}))
answers = pathlib.Path(os.environ["FAKE_ANSWERS"])
f = answers / f"{kind}.json"
for g in sorted(answers.glob(f"{kind}@*.json")):       # an answer kept for the prompts that carry its marker
    if g.stem.split("@", 1)[1] in prompt:
        f = g
reply = f.read_text() if f.exists() else ('{"decision": "none", "why": "nothing"}' if kind == "decide" else "[]")
print(json.dumps({"type": "result", "is_error": False, "result": reply,
                  "total_cost_usd": float(os.environ.get("FAKE_COST", "0.5"))}))
EOF
    chmod +x "$TEST_DIR/agent"
    mkdir -p "$TEST_DIR/answers"
    export KNOWLEDGE_READS_CLAUDE_BIN="$TEST_DIR/agent" FAKE_LOG="$TEST_DIR/log" FAKE_ANSWERS="$TEST_DIR/answers"
    : >"$FAKE_LOG"
}

# The stand-in gauge: prints the lines of $FAKE_GAUGE (exit 1 when it is absent), logging each read.
make_gauge() {
    cat >"$TEST_DIR/gauge" <<'EOF'
#!/usr/bin/env bash
echo read >>"$FAKE_GAUGE_LOG"
[ -f "$FAKE_GAUGE" ] || exit 1
cat "$FAKE_GAUGE"
EOF
    chmod +x "$TEST_DIR/gauge"
    export KNOWLEDGE_READS_GAUGE="$TEST_DIR/gauge" FAKE_GAUGE="$TEST_DIR/windows" FAKE_GAUGE_LOG="$TEST_DIR/gauge.log"
    : >"$FAKE_GAUGE_LOG"
}
# window <kind> <percent> <seconds to reset, or null> <window length>: one gauge line, reset time absolute
window() {
    python3 -c "import json,sys,time; r=sys.argv[3]; print(json.dumps({'kind': sys.argv[1], 'name': sys.argv[1], 'percent': float(sys.argv[2]), 'resets_at': None if r == 'null' else time.time() + float(r), 'seconds': int(sys.argv[4])}))" "$@"
}

# Each call in a test writes a new run directory: an --out the test reuses is cleared first.
reads() {
    local i prev=""
    for i in "$@"; do [[ "$prev" == --out ]] && rm -rf "$i"; prev="$i"; done
    python3 "$READS" "$@"
}

test_plan_takes_notes_only_and_splits_a_large_domain() {
    local r; r="$(make_repo)"
    reads plan --root "$r" >"$TEST_DIR/plan"
    has "$TEST_DIR/plan" "7 notes in 3 domains"         # a raw capture is not a note
    has "$TEST_DIR/plan" "folder garden "
    has "$TEST_DIR/plan" "folder orchard/north"
    has "$TEST_DIR/plan" "folder orchard/south"
    has "$TEST_DIR/plan" "folder orchard/*"
    has "$TEST_DIR/plan" "folder garden+workshop"            # the pair that shares a name
    has "$TEST_DIR/plan" "gaps   workshop "
    has "$TEST_DIR/plan" "thing  Fernhill  (3 lines)"
    lacks "$TEST_DIR/plan" "folder orchard  "
}

test_reads_see_no_generated_or_raw_file() {
    local r; r="$(make_repo)"; make_agent
    reads run --root "$r" --out "$TEST_DIR/out" --no-decide >/dev/null
    has "$FAKE_LOG" "folder|knowledge/garden/README.md,knowledge/garden/_meta/open-questions.md,knowledge/garden/log.md"
    lacks "$FAKE_LOG" "_raw"
}

test_flags_are_pooled_and_unanchored_ones_dropped() {
    local r; r="$(make_repo)"; make_agent
    cat >"$FAKE_ANSWERS/folder.json" <<'EOF'
[{"kind": "x", "says": "one", "locations": [{"file": "knowledge/garden/README.md", "line": 3}, {"file": "knowledge/workshop/README.md", "line": 3}]},
 {"kind": "x", "says": "no such line", "locations": [{"file": "knowledge/garden/README.md", "line": 99}]},
 {"kind": "x", "says": "no such note", "locations": [{"file": "knowledge/garden/gone.md", "line": 1}]}]
EOF
    reads run --root "$r" --out "$TEST_DIR/out" --kinds folder --no-decide >/dev/null
    # Every folder read returned the same three flags: one survives, once.
    eq "$(python3 -c "import json;print(len(json.load(open('$TEST_DIR/out/flags.json'))))")" 1 "flags"
    has "$TEST_DIR/out/flags.json" '"says": "one"'
    eq "$(ob "$TEST_DIR/out" "o['run']['counts']['flags'], o['items']")" "1 []" "counts"
}

test_incremental_read_takes_only_what_changed() {
    local r; r="$(make_repo)"; make_agent
    local base; base="$(git -C "$r" rev-parse HEAD)"
    printf '# Workshop\n\nSeed orders for Fernhill are paid each May.\nA second plain line.\n' >"$r/knowledge/workshop/README.md"
    "${GIT[@]}" -C "$r" commit -qam change
    reads run --root "$r" --since "$base" --out "$TEST_DIR/out" --no-decide >/dev/null
    # by default the change alone: one call for the changed note, with its changed line
    eq "$(cat "$FAKE_LOG")" "change|knowledge/workshop/README.md:3" "the change read"
    # the other kinds, when asked for, narrow to what the change touched
    : >"$FAKE_LOG"
    reads run --root "$r" --since "$base" --kinds folder,gaps,thing --pairs 1 --out "$TEST_DIR/out2" --no-decide >/dev/null
    has "$FAKE_LOG" "gaps|knowledge/workshop/README.md"
    has "$FAKE_LOG" "thing|Fernhill"
    lacks "$FAKE_LOG" "orchard"; lacks "$FAKE_LOG" "gaps|knowledge/garden"
    eq "$(count "$FAKE_LOG" '^folder|')" 2 "the workshop slice and the garden+workshop pair"
    # a change read with no commit to read from is refused
    reads run --root "$r" --kinds change --out "$TEST_DIR/out3" 2>"$TEST_DIR/err" && die "a change read with no --since ran"
    has "$TEST_DIR/err" "needs --since"
}

test_a_name_is_not_a_sentence_opener_and_a_possessive_is_its_name() {
    local r; r="$(make_repo)"
    printf "\nEarlier the orders were smaller.\nThe cost of Fernhill's roof rose.\n" >>"$r/knowledge/workshop/README.md"
    printf "\nEarlier inspections are filed.\nEarlier notes are gone.\n" >>"$r/knowledge/garden/README.md"
    "${GIT[@]}" -C "$r" commit -qam more
    reads plan --root "$r" --kinds thing >"$TEST_DIR/plan"
    has "$TEST_DIR/plan" "thing  Fernhill  (4 lines)"    # the possessive counted with the name
    lacks "$TEST_DIR/plan" "Earlier"
}

test_a_call_that_reads_outside_its_copy_is_discarded() {
    local r; r="$(make_repo)"; make_agent
    echo '[{"kind": "x", "says": "one", "locations": [{"file": "knowledge/garden/README.md", "line": 3}]}]' >"$FAKE_ANSWERS/folder.json"
    local path rc n=0
    for path in /etc/hosts "~/.ssh/config" "$TEST_DIR/cfg/projects/another-project/0000/tool-results/x.txt" \
                "knowledge/../../../../../../etc/hosts"; do
        n=$((n + 1)); rc=0
        FAKE_OUTSIDE="$path" reads run --root "$r" --out "$TEST_DIR/out$n" --kinds folder --domains garden --no-decide >/dev/null || rc=$?
        eq "$rc" 3 "$path: exit"
        eq "$(python3 -c "import json;print(len(json.load(open('$TEST_DIR/out$n/flags.json'))))")" 0 "$path: a discarded call's flags"
        eq "$(ob "$TEST_DIR/out$n" "o['run']['lost']")" 1 "$path: lost"
        ! grep -rq OUTSIDE-CONTENT "$TEST_DIR/out$n" || die "$path: what was read outside was kept"
    done
    has "$TEST_DIR/out1/run.json" "/etc/hosts"
    has "$TEST_DIR/out2/run.json" "/.ssh/config"                 # ~ expanded
    # why it was discarded is kept, in the transcript's place and in run.json, and nothing that was read
    python3 - "$TEST_DIR/out3" "$TEST_DIR/cfg/projects/another-project/0000/tool-results/x.txt" "$FAKE_LOG.argv" <<'PY'
import glob, json, os, sys
out, path, argv = sys.argv[1:]
[f] = json.load(open(out + "/run.json"))["failed"]
[t] = glob.glob(out + "/transcripts/*")
lines = open(t).read().splitlines()
assert len(lines) == 1, lines
stub = json.loads(lines[0])
assert set(stub) == {"discarded", "session", "cli_session", "spill", "outside"}, stub
assert set(f) == {"n", "label", "exit", "session", "cli_session", "spill", "outside"}, f
assert all(stub[k] == f[k] for k in ("session", "cli_session", "spill", "outside"))
call = json.loads(open(argv).read().splitlines()[2])
assert f["session"] == f["cli_session"] == call[call.index("--session-id") + 1]
assert f["spill"] == os.path.realpath(call[call.index("--add-dir") + 1]) and f["session"] in f["spill"]
assert f["outside"] == [{"path": os.path.realpath(path), "tool": "Read", "result": "read"}], f["outside"]
PY
    rc=0
    FAKE_OUTSIDE=/etc/hosts FAKE_OUTSIDE_UNSEEN=1 reads run --root "$r" --out "$TEST_DIR/unseen" --kinds folder --domains garden --no-decide >/dev/null || rc=$?
    eq "$rc" 3 "no result seen: still discarded"
    eq "$(python3 -c "import json;print(json.load(open('$TEST_DIR/unseen/run.json'))['failed'][0]['outside'][0]['result'])")" none "no result seen"
    # the call's own spill file, and a read the CLI refused, are no outside read
    FAKE_OUTSIDE=SPILL reads run --root "$r" --out "$TEST_DIR/spill" --kinds folder --domains garden --no-decide >/dev/null
    eq "$(ob "$TEST_DIR/spill" "o['run']['lost'], o['run']['counts']['flags']")" "0 1" "own spill file"
    # the CLI saves an oversized result under a session id of its own, not --session-id
    FAKE_OUTSIDE=SPILL_OTHER_SESSION reads run --root "$r" --out "$TEST_DIR/spill2" --kinds folder --domains garden --no-decide >/dev/null
    eq "$(ob "$TEST_DIR/spill2" "o['run']['lost'], o['run']['counts']['flags']")" "0 1" "spill file under the CLI's own session id"
    FAKE_OUTSIDE=/etc/hosts FAKE_OUTSIDE_REFUSED=1 reads run --root "$r" --out "$TEST_DIR/refused" --kinds folder --domains garden --no-decide >/dev/null
    eq "$(ob "$TEST_DIR/refused" "o['run']['lost'], o['run']['counts']['flags']")" "0 1" "a refused read"
    # the CLI is told to refuse such reads itself, and to keep no session
    local argv; argv="$(head -1 "$FAKE_LOG.argv")"
    for flag in '"--restricted"' '"--no-session-persistence"' '"--session-id"' 'blockReadsOutsideWorkingDirectories'; do
        [[ "$argv" == *"$flag"* ]] || die "the agent was not called with $flag"
    done
}

# One flag, on the order line against the inspection line, from the thing read.
flag_orders() {
    echo '[{"kind": "x", "says": "the order month differs", "locations": [{"file": "knowledge/workshop/README.md", "line": 3}, {"file": "knowledge/garden/README.md", "line": 4}]}]' >"$FAKE_ANSWERS/thing.json"
}
# decide answers a fix of the order line with the given ground and settling lines (JSON values),
# and optionally its question for a yes.
fix_orders() {
    cat >"$FAKE_ANSWERS/decide.json" <<EOF
{"decision": "fix", "wrong": [{"file": "knowledge/workshop/README.md", "line": 3}], "correction": "Seed orders are paid each May.",
 "ground": $1, "settled_by": $2, "why": "REASONING-OF-THE-FIRST-CALL", "question": ${3:-\"\"}, "ask": "Ann"}
EOF
}
INSPECTION='[{"file": "knowledge/garden/README.md", "line": 4}]'
FIXQ='"The notes say the seed orders are paid each April; a later inspection record says May. Change it to May?"'
SHAPED='{"question": "Which month are the seed orders for Fernhill paid now?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "the order month becomes May"}], "ask": "everyone"}'
CONFIRMED='{"settled": true, "ground": "later-dated", "supported": true, "why": "the dated line is later"}'
decision_of() { python3 -c "import json;d=json.load(open('$1'))[0];print(d.get('decision'), d.get('lost') or '-', d.get('proposed') or '-')"; }

test_a_confirmed_fix_becomes_a_yes_or_no_item_for_everyone() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    fix_orders '"later-dated"' "$INSPECTION" "$FIXQ"
    echo "$CONFIRMED" >"$FAKE_ANSWERS/confirm.json"
    reads run --root "$r" --out "$TEST_DIR/out" --kinds thing --members "Ann,Bo" >"$TEST_DIR/stdout"
    has "$TEST_DIR/stdout" "1 flags, 1 fixes waiting for a yes, 0 questions"
    eq "$(decision_of "$TEST_DIR/out/decisions.json")" "apply - fix" "decision"
    local it="o['items'][0]"
    eq "$(ob "$TEST_DIR/out" "$it['type'], $it['ask'], $it['domain']")" "fix everyone workshop" "the item"   # never a member
    eq "$(ob "$TEST_DIR/out" "$it['question']")" "${FIXQ//\"/}" "its question"
    eq "$(ob "$TEST_DIR/out" "[(a['label'], a['change']) for a in $it['answers']]")" \
       "[('Yes, change it', 'Seed orders are paid each May.'), ('No, leave it', 'nothing')]" "its answers"
    eq "$(ob "$TEST_DIR/out" "$it['change']['wrong'], $it['change']['ground']")" \
       "[{'file': 'knowledge/workshop/README.md', 'line': 3, 'text': 'Seed orders for Fernhill are paid each April.'}] later-dated" "what changes"
    eq "$(ob "$TEST_DIR/out" "$it['change']['settled_by'][0]['text']")" "Fernhill was inspected in 2024." "settled by"
    has "$TEST_DIR/out/items.md" "To: Seed orders are paid each May."
    has "$TEST_DIR/out/items.md" "Confirmed: the dated line is later"
    has "$TEST_DIR/out/items.md" "Nothing was changed in the notes."
    eq "$(count "$FAKE_LOG" '^confirm|')" 1 "confirm calls"
    lacks "$FAKE_LOG" "question|"; lacks "$FAKE_LOG" "fixq|"
    git -C "$r" diff --quiet || die "a read changed a note"
    # a question for a yes that is missing or not in plain words is written by one more call
    local bad
    for bad in '""' '"Change knowledge/workshop/README.md line 3 to May?"'; do
        : >"$FAKE_LOG"
        fix_orders '"later-dated"' "$INSPECTION" "$bad"
        echo '{"question": "Should the notes say the seed orders are paid in May, as the later inspection record says?"}' >"$FAKE_ANSWERS/fixq.json"
        reads run --root "$r" --out "$TEST_DIR/out-q" --kinds thing >/dev/null
        has "$FAKE_LOG" "fixq|"
        eq "$(ob "$TEST_DIR/out-q" "o['items'][0]['question']")" "Should the notes say the seed orders are paid in May, as the later inspection record says?" "rephrased"
        lacks "$FAKE_LOG.fixq" "REASONING-OF-THE-FIRST-CALL"
    done
}

test_the_confirm_call_sees_the_lines_not_the_reasoning() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    fix_orders '"paper"' "$INSPECTION" "$FIXQ"
    echo '{"settled": true, "ground": "paper", "supported": true, "why": "ok"}' >"$FAKE_ANSWERS/confirm.json"
    reads run --root "$r" --out "$TEST_DIR/out" --kinds thing >/dev/null
    local p="$FAKE_LOG.confirm"
    has "$p" "knowledge/workshop/README.md:3: Seed orders for Fernhill are paid each April."
    has "$p" "The proposed correction: Seed orders are paid each May."
    has "$p" "knowledge/garden/README.md:4: Fernhill was inspected in 2024."
    lacks "$p" "REASONING-OF-THE-FIRST-CALL"; lacks "$p" "the order month differs"
    has "$p" "Change nothing."
}

test_both_calls_carry_the_four_guards() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    fix_orders '"later-dated"' "$INSPECTION" "$FIXQ"
    echo "$CONFIRMED" >"$FAKE_ANSWERS/confirm.json"
    reads run --root "$r" --out "$TEST_DIR/out" --kinds thing >/dev/null
    local p
    for p in "$FAKE_LOG.decide" "$FAKE_LOG.confirm"; do
        has "$p" "It is history, never a stale line to correct"
        has "$p" "a plan, a next step or an intention is the person's to restate: ask, never fix"
        has "$p" "a short and a full form of one name are not a conflict"
        has "$p" "a correction replaces the stale value and adds nothing its settling lines do not state"
    done
    has "$FAKE_LOG.confirm" "when a wrong line is"
    lacks "$FAKE_LOG.decide" "a price, a plan"           # a plan is no thing a later line supersedes
}

test_a_fix_without_its_ground_or_lines_becomes_a_question() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    echo "$SHAPED" >"$FAKE_ANSWERS/question.json"
    local grounds=('""' '"hunch"' '"later-dated"' '"later-dated"')
    local lines=("$INSPECTION" "$INSPECTION" '[]' '[{"file": "knowledge/workshop/README.md", "line": 3}]')
    local n
    for n in 0 1 2 3; do
        : >"$FAKE_LOG"
        fix_orders "${grounds[$n]}" "${lines[$n]}"
        reads run --root "$r" --out "$TEST_DIR/out$n" --kinds thing >"$TEST_DIR/stdout"
        has "$TEST_DIR/stdout" "0 fixes waiting for a yes, 1 questions, 0 none, 0 gaps counted, 0 skipped, 0 undecided"
        eq "$(decision_of "$TEST_DIR/out$n/decisions.json")" "ask - fix" "case $n"
        lacks "$FAKE_LOG" "confirm|"                       # no second call for a fix that fails the first half
        has "$FAKE_LOG" "question|"
        eq "$(ob "$TEST_DIR/out$n" "o['items'][0]['type'], o['items'][0]['ask']")" "question everyone" "case $n item"
        has "$TEST_DIR/out$n/items.md" "Which month are the seed orders for Fernhill paid now?"
        has "$TEST_DIR/out$n/items.md" "A fix was proposed and held back"
    done
    has "$FAKE_LOG.question" "A correction was proposed and not confirmed: Seed orders are paid each May."
}

test_an_unconfirmed_fix_becomes_a_question() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    fix_orders '"later-dated"' "$INSPECTION" "$FIXQ"
    echo "$SHAPED" >"$FAKE_ANSWERS/question.json"
    local reply n=0
    for reply in '{"settled": false, "ground": null, "supported": true, "why": "the inspection date says nothing of orders"}' \
                 '{"settled": true, "ground": "later-dated", "supported": false, "why": "May is not stated"}' \
                 '{"settled": true, "ground": "hunch", "supported": true, "why": "x"}'; do
        n=$((n + 1))
        echo "$reply" >"$FAKE_ANSWERS/confirm.json"
        reads run --root "$r" --out "$TEST_DIR/out$n" --kinds thing >"$TEST_DIR/stdout"
        has "$TEST_DIR/stdout" "0 fixes waiting for a yes, 1 questions"
        eq "$(decision_of "$TEST_DIR/out$n/decisions.json")" "ask - fix" "reply $n"
        has "$TEST_DIR/out$n/items.md" "held back: the second call did not confirm it"
    done
    has "$TEST_DIR/out1/items.md" "the inspection date says nothing of orders"
}

test_a_question_is_kept_only_in_its_final_shape() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    # in shape from the decide call: no further call
    echo '{"decision": "ask", "question": "Which month do you pay for the seed orders?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "the order month becomes May"}, {"label": "Neither", "change": "the order line is marked unknown"}], "ask": "everyone"}' >"$FAKE_ANSWERS/decide.json"
    reads run --root "$r" --out "$TEST_DIR/out1" --kinds thing >"$TEST_DIR/stdout"
    has "$TEST_DIR/stdout" "1 questions"
    lacks "$FAKE_LOG" "question|"
    eq "$(ob "$TEST_DIR/out1" "[a['label'] for a in o['items'][0]['answers']]")" "['April', 'May', 'Neither']" "answers"
    eq "$(ob "$TEST_DIR/out1" "[(l['file'], l['line']) for l in o['items'][0]['lines']]")" \
       "[('knowledge/workshop/README.md', 3), ('knowledge/garden/README.md', 4)]" "lines"
    # out of shape (a path, one answer, five answers, an answer with no change, a label past 40
    # characters, the old answer shape): phrased again
    echo "$SHAPED" >"$FAKE_ANSWERS/question.json"
    local bad n=1
    for bad in '"question": "Is knowledge/workshop/README.md line 3 right?", "answers": [{"label": "y", "change": "a"}, {"label": "n", "change": "b"}]' \
               '"question": "Which month?", "answers": [{"label": "April", "change": "nothing"}]' \
               '"question": "Which month?", "answers": [{"label": "1", "change": "a"}, {"label": "2", "change": "a"}, {"label": "3", "change": "a"}, {"label": "4", "change": "a"}, {"label": "5", "change": "a"}]' \
               '"question": "Which month?", "answers": [{"label": "April", "change": ""}, {"label": "May", "change": "x"}]' \
               '"question": "Which month?", "answers": [{"label": "April, as the notes have said since the greenhouse went up", "change": "nothing"}, {"label": "May", "change": "x"}]' \
               '"question": "Which month?", "options": [{"answer": "April", "changes": "nothing"}, {"answer": "May", "changes": "x"}]'; do
        n=$((n + 1)); : >"$FAKE_LOG"
        echo "{\"decision\": \"ask\", $bad}" >"$FAKE_ANSWERS/decide.json"
        reads run --root "$r" --out "$TEST_DIR/out$n" --kinds thing >"$TEST_DIR/stdout"
        has "$FAKE_LOG" "question|"
        eq "$(ob "$TEST_DIR/out$n" "o['items'][0]['question']")" "Which month are the seed orders for Fernhill paid now?" "case $n"
    done
    lacks "$FAKE_LOG.question" "A correction was proposed"
    # still out of shape after the second call: undecided, and the run says so
    echo '{"question": "Line 3 of README.md?", "answers": [{"label": "y", "change": "a"}, {"label": "n", "change": "b"}]}' >"$FAKE_ANSWERS/question.json"
    local rc=0
    reads run --root "$r" --out "$TEST_DIR/outx" --kinds thing >"$TEST_DIR/stdout" || rc=$?
    eq "$rc" 3 "exit"
    eq "$(decision_of "$TEST_DIR/outx/decisions.json")" "None question ask" "decision"
    eq "$(ob "$TEST_DIR/outx" "o['items'], o['run']['lost']")" "[] 1" "no item, one lost"
}

test_a_question_goes_to_the_member_whose_fact_it_is_as_you() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    local q='"question": "Which month do you pay for the seed orders?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "the order month becomes May"}]'
    local said want n=0
    for said in "Ann:Ann" "ann:Ann" "Bo:Bo" "Cy:everyone" "everyone:everyone" ":everyone"; do
        n=$((n + 1))
        echo "{\"decision\": \"ask\", $q, \"ask\": \"${said%%:*}\"}" >"$FAKE_ANSWERS/decide.json"
        reads run --root "$r" --out "$TEST_DIR/out$n" --kinds thing --members "Ann, Bo" >/dev/null
        eq "$(ob "$TEST_DIR/out$n" "o['items'][0]['ask']")" "${said##*:}" "asked as ${said%%:*}"
    done
    has "$FAKE_LOG.decide" 'one of Ann, Bo when the fact is that person'"'"'s own'
    has "$FAKE_LOG.decide" 'addresses that person as "you", never by name'
    # without --members, everyone is asked
    reads run --root "$r" --out "$TEST_DIR/out-none" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/out-none" "o['items'][0]['ask']")" everyone "no members"
    # a member spoken of in the third person is phrased again
    : >"$FAKE_LOG"
    echo '{"decision": "ask", "question": "Which month does Ann pay for the seed orders?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "x"}], "ask": "Ann"}' >"$FAKE_ANSWERS/decide.json"
    echo '{"question": "Which month do you pay for the seed orders?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "x"}], "ask": "Ann"}' >"$FAKE_ANSWERS/question.json"
    reads run --root "$r" --out "$TEST_DIR/out-third" --kinds thing --members "Ann,Bo" >/dev/null
    has "$FAKE_LOG" "question|"
    eq "$(ob "$TEST_DIR/out-third" "o['items'][0]['question'], o['items'][0]['ask']")" "Which month do you pay for the seed orders? Ann" "as you"
}

test_gap_flags_are_capped_by_one_picking_call() {
    local r; r="$(make_repo)"; make_agent
    python3 - "$FAKE_ANSWERS/gaps.json" <<'EOF'
import json, sys
spots = [("garden/README.md", 3), ("garden/README.md", 4), ("garden/log.md", 3), ("workshop/README.md", 3), ("workshop/README.md", 4)]
json.dump([{"kind": "open item", "says": f"gap {i}", "locations": [{"file": "knowledge/" + f, "line": n}]}
           for i, (f, n) in enumerate(spots, 1)], open(sys.argv[1], "w"))
EOF
    local ans='"answers": [{"label": "Yes", "change": "the date is added"}, {"label": "No", "change": "nothing"}]'
    cat >"$FAKE_ANSWERS/pick.json" <<EOF
[{"gap": 4, "blocks": "paying the order", "question": "When are the seed orders due? Without it no order is paid on time.", $ans, "ask": "everyone"},
 {"gap": 4, "blocks": "twice", "question": "Again?", $ans, "ask": "everyone"},
 {"gap": 9, "blocks": "nothing", "question": "No such gap?", $ans, "ask": "everyone"},
 {"gap": 1, "blocks": "", "question": "No blocks?", $ans, "ask": "everyone"},
 {"gap": 2, "blocks": "the inspection", "question": "When is your next inspection due? It decides the heating.", $ans, "ask": "Ann"},
 {"gap": 3, "blocks": "past the cap", "question": "Third?", $ans, "ask": "everyone"}]
EOF
    reads run --root "$r" --out "$TEST_DIR/out" --kinds gaps --domains garden,workshop --members Ann --max-gap-questions 2 >"$TEST_DIR/stdout"
    eq "$(count "$FAKE_LOG" '^pick|')" 1 "pick calls"
    lacks "$FAKE_LOG" "decide|"                             # gap flags are never decided one by one
    eq "$(ob "$TEST_DIR/out" "o['run']['counts']['flags'], o['run']['counts']['questions'], o['run']['counts']['gaps_counted']")" "5 2 3" "counts"
    eq "$(ob "$TEST_DIR/out" "sorted((i['ask'], i['question']) for i in o['items'])")" \
       "[('Ann', 'When is your next inspection due? It decides the heating.'), ('everyone', 'When are the seed orders due? Without it no order is paid on time.')]" "the questions"
    has "$FAKE_LOG.pick" "Pick at most 2 of them"
    has "$FAKE_LOG.pick" "knowledge/workshop/README.md:3: Seed orders for Fernhill are paid each April."
    has "$TEST_DIR/out/items.md" "Blocks: paying the order"
    # a picked gap whose question is out of shape is phrased again, told what it blocks
    : >"$FAKE_LOG"
    echo "[{\"gap\": 2, \"blocks\": \"the inspection\", \"question\": \"See knowledge/garden/README.md\", $ans, \"ask\": \"everyone\"}]" >"$FAKE_ANSWERS/pick.json"
    echo '{"question": "When is the next inspection due? It decides the heating.", "answers": [{"label": "Yes", "change": "a"}, {"label": "No", "change": "b"}], "ask": "everyone"}' >"$FAKE_ANSWERS/question.json"
    reads run --root "$r" --out "$TEST_DIR/out2" --kinds gaps --domains garden,workshop >/dev/null
    has "$FAKE_LOG.question" "What this gap blocks: the inspection."
    eq "$(ob "$TEST_DIR/out2" "len(o['items']), o['run']['counts']['gaps_counted']")" "1 4" "rephrased"
    # none asked at a cap of 0: no picking call, all counted
    : >"$FAKE_LOG"
    reads run --root "$r" --out "$TEST_DIR/out3" --kinds gaps --domains garden,workshop --max-gap-questions 0 >/dev/null
    lacks "$FAKE_LOG" "pick|"
    eq "$(ob "$TEST_DIR/out3" "o['items'], o['run']['counts']['gaps_counted']")" "[] 5" "cap 0"
    # a lost picking call leaves the gaps undecided, and the run says so
    local rc=0
    FAKE_FAIL_KIND=pick reads run --root "$r" --out "$TEST_DIR/out4" --kinds gaps --domains garden,workshop >/dev/null || rc=$?
    eq "$rc" 3 "exit"
}

test_an_item_id_is_stable_and_listed_ids_are_skipped() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    echo '{"decision": "ask", "question": "Which month?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "x"}], "ask": "everyone"}' >"$FAKE_ANSWERS/decide.json"
    reads run --root "$r" --out "$TEST_DIR/out1" --kinds thing >/dev/null
    local id; id="$(ob "$TEST_DIR/out1" "o['items'][0]['id']")"
    [[ "$id" =~ ^[0-9a-f]{16}$ ]] || die "id $id"
    # the same lines a day later, moved down by a new line and found by another read, the
    # locations named in another order: the same id
    printf '# Workshop\n\nA new first line.\nSeed orders for Fernhill are paid each April.\nA second plain line.\n' >"$r/knowledge/workshop/README.md"
    "${GIT[@]}" -C "$r" commit -qam moved
    echo '[{"kind": "y", "says": "said otherwise", "locations": [{"file": "knowledge/garden/README.md", "line": 4}, {"file": "knowledge/workshop/README.md", "line": 4}]}]' >"$FAKE_ANSWERS/folder.json"
    reads run --root "$r" --out "$TEST_DIR/out2" --kinds folder --domains garden,workshop --pairs 0 --today 2031-01-02 >/dev/null
    eq "$(ob "$TEST_DIR/out2" "sorted({i['id'] for i in o['items']})")" "['$id']" "the id on another day"
    # a changed line text is another finding
    printf '# Workshop\n\nSeed orders for Fernhill are paid each June.\n' >"$r/knowledge/workshop/README.md"
    "${GIT[@]}" -C "$r" commit -qam june
    echo '[{"kind": "y", "says": "x", "locations": [{"file": "knowledge/garden/README.md", "line": 4}, {"file": "knowledge/workshop/README.md", "line": 3}]}]' >"$FAKE_ANSWERS/folder.json"
    reads run --root "$r" --out "$TEST_DIR/out3" --kinds folder --domains garden,workshop --pairs 0 >/dev/null
    [[ "$(ob "$TEST_DIR/out3" "o['items'][0]['id']")" != "$id" ]] || die "a changed line kept its id"
    # a listed id is dropped before any decide call
    : >"$FAKE_LOG"
    printf 'abcdefabcdefabcd\n%s\n' "$(ob "$TEST_DIR/out3" "o['items'][0]['id']")" >"$TEST_DIR/skip"
    reads run --root "$r" --out "$TEST_DIR/out4" --kinds folder --domains garden,workshop --pairs 0 --skip-ids "$TEST_DIR/skip" >/dev/null
    lacks "$FAKE_LOG" "decide|"
    eq "$(ob "$TEST_DIR/out4" "o['items'], o['run']['counts']['flags'], o['run']['counts']['skipped_ids']")" "[] 1 1" "skipped"
}

test_the_outbox_has_exactly_the_contract_shape() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    fix_orders '"later-dated"' "$INSPECTION" "$FIXQ"
    echo "$CONFIRMED" >"$FAKE_ANSWERS/confirm.json"
    echo '[{"kind": "x", "says": "SECONDFINDING", "locations": [{"file": "knowledge/garden/log.md", "line": 3}]}]' >"$FAKE_ANSWERS/folder.json"
    echo '{"decision": "ask", "question": "Is the log still kept?", "answers": [{"label": "Yes", "change": "nothing"}, {"label": "No", "change": "the log is marked closed"}], "ask": "everyone"}' >"$FAKE_ANSWERS/decide@SECONDFINDING.json"
    reads run --root "$r" --out "$TEST_DIR/out" --kinds folder,thing --domains garden,workshop --pairs 0 --today 2031-01-01 >/dev/null
    python3 - "$TEST_DIR/out/outbox.json" <<'EOF'
import json, re, sys
o = json.load(open(sys.argv[1]))
def keys(d, want, where):
    assert isinstance(d, dict) and set(d) == set(want), f"{where}: {sorted(d) if isinstance(d, dict) else d}"
keys(o, ["run", "items"], "outbox")
r = o["run"]
keys(r, ["today", "commit", "did", "calls", "dollars", "lost", "answered", "repeated", "stopped", "counts", "cycle"], "run")
assert r["answered"] == r["calls"] and r["repeated"] == []
keys(r["counts"], ["flags", "fixes", "questions", "none", "gaps_counted", "skipped_ids", "unanchored", "refused_paths",
                   "overtaken", "given_up", "carried"], "counts")
assert r["today"] == "2031-01-01" and re.fullmatch(r"[0-9a-f]{7,}", r["commit"]) and r["did"] == ["folder", "thing"]
assert isinstance(r["calls"], int) and isinstance(r["dollars"], float) and r["lost"] == 0 and r["stopped"] is None
assert r["cycle"] is None
loc = ["file", "line", "text"]
kinds = set()
for it in o["items"]:
    kinds.add(it["type"])
    assert re.fullmatch(r"[0-9a-f]{16}", it["id"])
    assert all(len(a["label"]) <= 40 and set(a) == {"label", "change"} for a in it["answers"])
    assert len(it["keys"]) >= 1 and all(re.fullmatch(r"[0-9a-f]{12}", k) for k in it["keys"]), it["keys"]
    assert isinstance(it["tried"], str) and it["tried"].strip() and "\n" not in it["tried"], it["tried"]
    if it["type"] == "fix":
        keys(it, ["id", "keys", "type", "ask", "domain", "question", "answers", "change", "tried"], "fix")
        keys(it["change"], ["wrong", "correction", "ground", "settled_by"], "change")
        [keys(l, loc, "wrong") for l in it["change"]["wrong"] + it["change"]["settled_by"]]
        assert it["ask"] == "everyone" and [a["label"] for a in it["answers"]] == ["Yes, change it", "No, leave it"]
        assert it["answers"][1]["change"] == "nothing"
    else:
        keys(it, ["id", "keys", "type", "ask", "domain", "question", "answers", "lines", "tried"], "question")
        [keys(l, loc, "lines") for l in it["lines"]]
assert kinds == {"fix", "question"}, kinds
assert [i["type"] for i in o["items"]] == ["fix", "question"]
assert r["counts"] == {"flags": 2, "fixes": 1, "questions": 1, "none": 0, "gaps_counted": 0, "skipped_ids": 0,
                       "unanchored": 0, "refused_paths": 0, "overtaken": 0, "given_up": 0, "carried": 0}, r["counts"]
assert o["items"][0]["keys"] == [k for k in o["items"][0]["keys"]] and len(o["items"][0]["keys"]) == 2
EOF
}

test_a_lost_call_leaves_the_flag_undecided() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    fix_orders '"later-dated"' "$INSPECTION"
    echo "$SHAPED" >"$FAKE_ANSWERS/question.json"
    echo "$CONFIRMED" >"$FAKE_ANSWERS/confirm.json"
    local kind rc
    for kind in decide confirm fixq question; do
        [[ "$kind" == question ]] && echo '{"settled": false, "ground": null, "supported": false, "why": "no"}' >"$FAKE_ANSWERS/confirm.json"
        rc=0
        FAKE_FAIL_KIND=$kind reads run --root "$r" --out "$TEST_DIR/out-$kind" --kinds thing >"$TEST_DIR/stdout" || rc=$?
        eq "$rc" 3 "$kind lost: exit"
        has "$TEST_DIR/stdout" "0 fixes waiting for a yes, 0 questions, 0 none, 0 gaps counted, 0 skipped, 1 undecided"
        eq "$(ob "$TEST_DIR/out-$kind" "o['items'], o['run']['lost']")" "[] 1" "$kind: items and lost"
    done
    eq "$(decision_of "$TEST_DIR/out-decide/decisions.json" | cut -d' ' -f1-2)" "None decide" "decide"
    eq "$(decision_of "$TEST_DIR/out-confirm/decisions.json" | cut -d' ' -f1-2)" "None confirm" "confirm"
    eq "$(decision_of "$TEST_DIR/out-fixq/decisions.json" | cut -d' ' -f1-2)" "None question" "fixq"
    # a decide reply that is JSON and no decision is lost too
    echo '{"verdict": "fine"}' >"$FAKE_ANSWERS/decide.json"
    rc=0; reads run --root "$r" --out "$TEST_DIR/out-shape" --kinds thing >/dev/null || rc=$?
    eq "$rc" 3 "an unusable reply: exit"
    eq "$(ob "$TEST_DIR/out-shape" "o['run']['calls'] - o['run']['answered'], o['run']['lost']")" "1 1" "an unusable reply is no answer"
    rc=0; FAKE_FAIL=1 reads run --root "$r" --out "$TEST_DIR/out-none" --kinds thing >/dev/null || rc=$?
    eq "$(ob "$TEST_DIR/out-none" "o['run']['answered'], o['run']['lost'] > 0")" "0 True" "every call lost"
}

test_no_call_starts_past_the_budget_and_the_run_ends_in_order() {
    local r; r="$(make_repo)"; make_agent
    local rc=0
    FAKE_COST=1 reads run --root "$r" --out "$TEST_DIR/out" --kinds folder --budget 2 --jobs 1 --no-decide >"$TEST_DIR/stdout" || rc=$?
    eq "$rc" 0 "exit"
    has "$TEST_DIR/stdout" "2 calls, \$2.00, 0 lost; stopped at the budget"
    eq "$(ob "$TEST_DIR/out" "o['run']['stopped'], o['run']['calls']")" "budget 2" "outbox"
}

test_no_call_starts_after_the_clock() {
    local r; r="$(make_repo)"; make_agent
    local rc=0
    reads run --root "$r" --out "$TEST_DIR/out" --kinds folder --minutes 0 >/dev/null || rc=$?
    eq "$rc" 0 "exit"
    eq "$(ob "$TEST_DIR/out" "o['run']['stopped'], o['run']['calls']")" "clock 0" "outbox"
    eq "$(wc -l <"$FAKE_LOG" | tr -d ' ')" 0 "calls made"
}

test_a_failed_call_fails_the_run() {
    local r; r="$(make_repo)"; make_agent
    local rc=0
    FAKE_FAIL=1 reads run --root "$r" --out "$TEST_DIR/out" --kinds gaps --domains garden --no-decide >/dev/null || rc=$?
    eq "$rc" 3 "exit"
}

test_a_reply_that_is_no_json_is_asked_for_once_more() {
    local r; r="$(make_repo)"; make_agent
    echo '[{"kind": "x", "says": "one", "locations": [{"file": "knowledge/garden/README.md", "line": 3}]}]' >"$FAKE_ANSWERS/gaps.json"
    FAKE_FAIL_ONCE="$TEST_DIR/failed-once" reads run --root "$r" --out "$TEST_DIR/out" --kinds gaps --domains garden --no-decide >"$TEST_DIR/stdout"
    has "$TEST_DIR/stdout" "1 flags"
    has "$TEST_DIR/stdout" "2 calls"
    has "$TEST_DIR/stdout" "0 lost"
}

# --- the pace guard ---

pace_run() { reads run --root "$1" --out "$2" --kinds gaps --domains garden --no-decide --pace 5 "${@:3}"; }

test_the_pace_line_on_a_weekly_window_ends_the_run() {
    local r; r="$(make_repo)"; make_agent; make_gauge
    local rc
    # one day of a week gone (14.3%): 19% spent is within five points, 20% is over
    { window weekly_all 19 518400 604800; window weekly_scoped 3 518400 604800; } >"$FAKE_GAUGE"
    pace_run "$r" "$TEST_DIR/out1" >/dev/null
    eq "$(ob "$TEST_DIR/out1" "o['run']['stopped'], o['run']['calls']")" "None 1" "within the line"
    # over the line, the last by two seconds of a week: a weekly window is never waited on
    for line in "weekly_all 20 518400 604800" "weekly_scoped 20 518400 604800" "weekly_all 6 null 604800" \
                "weekly_all 20 514082 604800"; do
        : >"$FAKE_LOG"
        { window weekly_all 1 518400 604800; window $line; } >"$FAKE_GAUGE"
        rc=0; pace_run "$r" "$TEST_DIR/out2" --pace-wait 1 >/dev/null || rc=$?
        eq "$rc" 0 "$line: exit"
        eq "$(ob "$TEST_DIR/out2" "o['run']['stopped'], o['run']['calls']")" "pace 0" "$line"
        eq "$(wc -l <"$FAKE_LOG" | tr -d ' ')" 0 "$line: calls made"
    done
    # a window with no reset time counts as 0% elapsed: 5% spent is within the line
    window weekly_all 5 null 604800 >"$FAKE_GAUGE"
    pace_run "$r" "$TEST_DIR/out3" >/dev/null
    eq "$(ob "$TEST_DIR/out3" "o['run']['stopped']")" None "no reset time, 5%"
    # the gauge is read before every call
    : >"$FAKE_GAUGE_LOG"
    pace_run "$r" "$TEST_DIR/out4" --domains garden,workshop >/dev/null
    (( $(wc -l <"$FAKE_GAUGE_LOG") >= 2 )) || die "the gauge was not read before each of two calls"
}

test_the_pace_line_on_the_five_hour_window_waits_then_ends() {
    local r; r="$(make_repo)"; make_agent; make_gauge
    # 10% spent; 5% of the window elapses 17100 s before the reset: two seconds short of it
    { window weekly_all 1 600000 604800; window session 10 17102 18000; } >"$FAKE_GAUGE"
    local t0=$SECONDS
    pace_run "$r" "$TEST_DIR/out1" --pace-wait 1 >/dev/null
    eq "$(ob "$TEST_DIR/out1" "o['run']['stopped'], o['run']['calls']")" "None 1" "caught up"
    (( SECONDS - t0 >= 2 )) || die "it did not wait"
    # ten minutes short with one minute to wait: ends at once, in order
    { window weekly_all 1 600000 604800; window session 10 17700 18000; } >"$FAKE_GAUGE"
    t0=$SECONDS
    local rc=0; pace_run "$r" "$TEST_DIR/out2" --pace-wait 1 >/dev/null || rc=$?
    eq "$rc" 0 "exit"
    eq "$(ob "$TEST_DIR/out2" "o['run']['stopped'], o['run']['calls']")" "pace 0" "too long to wait"
    (( SECONDS - t0 < 10 )) || die "it waited for nothing"
    # no reset time: it never catches up
    { window session 10 null 18000; } >"$FAKE_GAUGE"
    pace_run "$r" "$TEST_DIR/out3" >/dev/null
    eq "$(ob "$TEST_DIR/out3" "o['run']['stopped']")" pace "no reset time"
}

test_an_unreadable_gauge_starts_no_call() {
    local r; r="$(make_repo)"; make_agent; make_gauge
    rm -f "$FAKE_GAUGE"
    local rc=0
    pace_run "$r" "$TEST_DIR/out" >/dev/null || rc=$?
    eq "$rc" 4 "exit"
    eq "$(ob "$TEST_DIR/out" "o['run']['stopped'], o['run']['calls']")" "gauge 0" "outbox"
    eq "$(wc -l <"$FAKE_LOG" | tr -d ' ')" 0 "calls made"
    echo 'not json' >"$FAKE_GAUGE"
    rc=0; pace_run "$r" "$TEST_DIR/out2" >/dev/null || rc=$?
    eq "$rc" 4 "a gauge that prints no window: exit"
    # by default the gauge is the repository's reader: here served from its cache, with no network
    mkdir -p "$TEST_DIR/cfg"
    window weekly_all 1 600000 604800 >"$TEST_DIR/cfg/usage-windows.jsonl"
    : >"$FAKE_LOG"
    env -u KNOWLEDGE_READS_GAUGE CLAUDE_CONFIG_DIR="$TEST_DIR/cfg" python3 "${KNOWLEDGE_READS_UNDER_TEST:-$REPO_DIR/scripts/knowledge-reads.py}" run --root "$r" \
        --out "$TEST_DIR/out-default" --kinds gaps --domains garden --no-decide --pace 5 >/dev/null
    eq "$(ob "$TEST_DIR/out-default" "o['run']['stopped'], o['run']['calls']")" "None 1" "the default gauge"
    # without a pace the gauge is never read
    : >"$FAKE_GAUGE_LOG"
    reads run --root "$r" --out "$TEST_DIR/out3" --kinds gaps --domains garden --no-decide >/dev/null
    eq "$(wc -l <"$FAKE_GAUGE_LOG" | tr -d ' ')" 0 "gauge reads"
}

# --- settings ---

test_settings_come_from_the_file_and_flags_override_them() {
    local r; r="$(make_repo)"; make_agent; make_gauge; flag_orders
    cat >"$r/knowledge-reads.json" <<'EOF'
{"subject": "the garden club", "members": ["Ann", "Bo"], "curator": "Ann",
 "domains": ["garden", "workshop"], "pace": 5, "max_gap_questions": 1, "per_person_daily": 3}
EOF
    window weekly_all 1 600000 604800 >"$FAKE_GAUGE"
    echo '{"decision": "ask", "question": "Which month do you pay?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "x"}], "ask": "Bo"}' >"$FAKE_ANSWERS/decide.json"
    reads run --root "$r" --out "$TEST_DIR/out" --kinds thing >/dev/null
    has "$FAKE_LOG.thing" "kept for the garden club"
    has "$FAKE_LOG.decide" "one of Ann, Bo when"
    eq "$(ob "$TEST_DIR/out" "o['items'][0]['ask']")" Bo "a member from the settings"
    [[ -s "$FAKE_GAUGE_LOG" ]] || die "the settings' pace did not read the gauge"
    reads plan --root "$r" --kinds folder >"$TEST_DIR/plan"
    has "$TEST_DIR/plan" "in 2 domains"; lacks "$TEST_DIR/plan" "orchard"
    # flags override
    : >"$FAKE_GAUGE_LOG"
    reads run --root "$r" --out "$TEST_DIR/out2" --kinds thing --members "Cy" --subject "the workshop crew" --no-pace >/dev/null
    eq "$(ob "$TEST_DIR/out2" "o['items'][0]['ask']")" everyone "Bo is no member here"
    has "$FAKE_LOG.thing" "kept for the workshop crew"
    eq "$(wc -l <"$FAKE_GAUGE_LOG" | tr -d ' ')" 0 "--no-pace"
    reads plan --root "$r" --kinds folder --domains orchard >"$TEST_DIR/plan2"
    has "$TEST_DIR/plan2" "in 1 domains"
    # --settings points elsewhere; a named file that is missing is an error
    echo '{"subject": "the allotment group"}' >"$TEST_DIR/other.json"
    reads run --root "$r" --out "$TEST_DIR/out3" --kinds thing --settings "$TEST_DIR/other.json" --no-decide >/dev/null
    has "$FAKE_LOG.thing" "kept for the allotment group"
    reads plan --root "$r" --settings "$TEST_DIR/none.json" 2>"$TEST_DIR/err" && die "a missing settings file was taken"
    has "$TEST_DIR/err" "no settings file"
}

test_a_bad_setting_is_refused_with_its_name() {
    local r; r="$(make_repo)"
    local bad want
    while IFS='|' read -r bad want; do
        echo "$bad" >"$r/knowledge-reads.json"
        reads plan --root "$r" 2>"$TEST_DIR/err" >/dev/null && die "taken: $bad"
        has "$TEST_DIR/err" "$want"
    done <<'EOF'
{"subject": ""}|"subject" must be a non-empty string
{"members": "Ann"}|"members" must be a list of distinct names
{"members": ["Ann", "ann"]}|"members" must be a list of distinct names
{"members": ["everyone"]}|"members" must be a list of distinct names
{"members": ["Everyone"]}|"members" must be a list of distinct names
{"domains": []}|"domains" must be a non-empty list
{"domains": ["garden/x"]}|"domains" must be a non-empty list
{"domains": ["nowhere"]}|no such domain: nowhere
{"pace": "5"}|"pace" must be a number of points
{"pace": -1}|"pace" must be a number of points
{"max_gap_questions": 1.5}|"max_gap_questions" must be a whole number
{"max_gap_questions": true}|"max_gap_questions" must be a whole number
[1, 2]|holds no object
{oops|is not JSON
EOF
}

# --- the routine ---

routine() { reads run --root "$1" --routine --state "$TEST_DIR/state.json" --jobs "${ROUTINE_JOBS:-1}" "${@:2}"; }
commit_change() {   # commit_change <repo> <file> <text>: replace a note and commit it
    printf '%b' "$3" >"$1/$2"; "${GIT[@]}" -C "$1" commit -qam "change $2"
}

test_the_routine_does_what_is_due_in_order() {
    local r; r="$(make_repo)"; make_agent
    # a first run records HEAD and reads no change; the gap read and the cycle are due
    routine "$r" --out "$TEST_DIR/o1" --today 2031-01-01 >/dev/null
    local s="$TEST_DIR/state.json"
    eq "$(st "$s" "s['change']['since']")" "$(git -C "$r" rev-parse HEAD)" "the marker"
    lacks "$FAKE_LOG" "change|"
    eq "$(count "$FAKE_LOG" '^gaps|')" 5 "gap reads"
    eq "$(ob "$TEST_DIR/o1" "o['run']['did'], o['run']['cycle']")" "['gaps', 'cycle'] {'done': 7, 'of': 7, 'opened': '2031-01-01'}" "first run"
    eq "$(st "$s" "s['gaps']['last'], s['gaps']['round']")" "2031-01-01 None" "the gap read"
    eq "$(head -1 "$FAKE_LOG" | cut -d'|' -f1)" gaps "the gap read before the cycle"
    # the next day: the change since the marker, nothing else is due
    commit_change "$r" knowledge/workshop/README.md '# Workshop\n\nSeed orders for Fernhill are paid each May.\nA second plain line.\n'
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o2" --today 2031-01-02 >/dev/null
    eq "$(cat "$FAKE_LOG")" "change|knowledge/workshop/README.md:3" "the second run"
    eq "$(ob "$TEST_DIR/o2" "o['run']['did']")" "['change']" "did"
    eq "$(st "$s" "s['change']['since']")" "$(git -C "$r" rev-parse HEAD)" "the marker advanced"
    # nothing changed: no call
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o3" --today 2031-01-03 >/dev/null
    eq "$(wc -l <"$FAKE_LOG" | tr -d ' ')" 0 "calls with nothing due"
    # seven days after the last gap read opened: the gap read again; the cycle not before 30 days
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o4" --today 2031-01-08 >/dev/null
    eq "$(ob "$TEST_DIR/o4" "o['run']['did']")" "['gaps']" "a week on"
    eq "$(count "$FAKE_LOG" '^gaps|')" 5 "gap reads a week on"
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o5" --today 2031-01-30 >/dev/null
    eq "$(ob "$TEST_DIR/o5" "o['run']['did']")" "['gaps']" "29 days on"
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o6" --today 2031-01-31 >/dev/null
    eq "$(ob "$TEST_DIR/o6" "o['run']['did'], o['run']['cycle']")" "['cycle'] {'done': 7, 'of': 7, 'opened': '2031-01-31'}" "30 days on"
}

test_the_routine_goes_on_where_a_stop_left_it() {
    local r; r="$(make_repo)"; make_agent
    local rc=0
    FAKE_COST=1 routine "$r" --out "$TEST_DIR/o1" --today 2031-01-01 --budget 3 >/dev/null || rc=$?
    eq "$rc" 0 "exit at the budget"
    eq "$(ob "$TEST_DIR/o1" "o['run']['stopped'], o['run']['did']")" "budget ['gaps']" "stopped"
    eq "$(st "$TEST_DIR/state.json" "len(s['gaps']['round']['done']), len(s['gaps']['round']['jobs']), s['cycle']['opened'], len(s['cycle']['done'])")" "3 5 2031-01-01 0" "the gap read part-done"
    # the cycle, which the stop kept from starting, goes first
    : >"$FAKE_LOG"
    FAKE_COST=1 routine "$r" --out "$TEST_DIR/o2" --today 2031-01-02 --budget 4 >/dev/null
    eq "$(ob "$TEST_DIR/o2" "o['run']['did'], o['run']['cycle']['done']")" "['cycle'] 4" "the starved stage first"
    lacks "$FAKE_LOG" "gaps|"
    # then the gap read, which waited longest, finishes; then the rest of the cycle
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o3" --today 2031-01-10 >/dev/null
    eq "$(head -1 "$FAKE_LOG" | cut -d'|' -f1)" gaps "the gap read first"
    eq "$(count "$FAKE_LOG" '^gaps|')" 2 "the rest of the gap read"
    eq "$(count "$FAKE_LOG" '^folder|\|^thing|')" 3 "the rest of the cycle"
    eq "$(ob "$TEST_DIR/o3" "o['run']['did'], o['run']['cycle']['done']")" "['gaps', 'cycle'] 7" "both"
    # a gap read is dated by the day it was whole, not the day it opened nine days before
    eq "$(st "$TEST_DIR/state.json" "s['gaps']['last'], s['gaps']['round']")" "2031-01-10 None" "dated by completion"
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o4" --today 2031-01-12 >/dev/null
    lacks "$FAKE_LOG" "gaps|"
}

test_the_change_marker_advances_only_when_every_change_job_completed() {
    local r; r="$(make_repo)"; make_agent
    routine "$r" --out "$TEST_DIR/o1" --today 2031-01-01 >/dev/null
    local before; before="$(git -C "$r" rev-parse HEAD)"
    printf '# Garden log\n\nA changed line.\n' >"$r/knowledge/garden/log.md"
    commit_change "$r" knowledge/workshop/README.md '# Workshop\n\nSeed orders for Fernhill are paid each May.\nA second plain line.\n'
    : >"$FAKE_LOG"
    local rc=0
    FAKE_FAIL_MATCH="knowledge/garden/log.md\`" routine "$r" --out "$TEST_DIR/o2" --today 2031-01-02 >/dev/null || rc=$?
    eq "$rc" 3 "exit with a change job lost"
    eq "$(st "$TEST_DIR/state.json" "s['change']['since'] == '$before', s['change']['done']")" "True ['change:knowledge/workshop/README.md']" "the marker held"
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o3" --today 2031-01-02 >/dev/null
    eq "$(cat "$FAKE_LOG")" "change|knowledge/garden/log.md:3" "only the job not done"
    eq "$(st "$TEST_DIR/state.json" "s['change']['since'], s['change']['done']")" "$(git -C "$r" rev-parse HEAD) []" "the marker advanced"
    # a marker that is no commit here is replaced by HEAD, with a note
    python3 - "$TEST_DIR/state.json" <<'EOF'
import json, sys
s = json.load(open(sys.argv[1])); s["change"]["since"] = "f" * 40; json.dump(s, open(sys.argv[1], "w"))
EOF
    routine "$r" --out "$TEST_DIR/o4" --today 2031-01-03 >/dev/null
    has "$TEST_DIR/o4/run.json" "is no commit here"
}

test_a_killed_routine_loses_at_most_the_job_it_was_on() {
    local r; r="$(make_repo)"; make_agent
    local rc=0
    FAKE_KILL_ON=3 routine "$r" --out "$TEST_DIR/o1" --today 2031-01-01 >/dev/null 2>&1 || rc=$?
    [[ "$rc" != 0 ]] || die "the run was not killed"
    local kept; kept="$(st "$TEST_DIR/state.json" "len(s['gaps']['round']['done'])")"
    (( kept >= 2 - ${ROUTINE_JOBS:-1} + 1 && kept <= 2 )) || die "jobs kept: $kept"
    # A log of its own for the second run: a call the killed run had just started outlives it
    # (its own session) and still logs to the first run's file.
    FAKE_LOG="$TEST_DIR/log2" routine "$r" --out "$TEST_DIR/o2" --today 2031-01-01 >/dev/null
    eq "$(count "$TEST_DIR/log2" '^gaps|')" "$((5 - kept))" "the gap jobs left"
}

test_the_routine_asks_about_gaps_once_its_gap_read_is_whole() {
    local r; r="$(make_repo)"; make_agent
    echo '[{"kind": "open item", "says": "no renewal date", "locations": [{"file": "knowledge/workshop/README.md", "line": 3}]}]' >"$FAKE_ANSWERS/gaps.json"
    echo '[{"gap": 1, "blocks": "paying on time", "question": "When are the seed orders due?", "answers": [{"label": "In April", "change": "a"}, {"label": "Not known", "change": "b"}], "ask": "everyone"}]' >"$FAKE_ANSWERS/pick.json"
    # whole in one run: asked in that run
    routine "$r" --out "$TEST_DIR/o0" --today 2031-01-01 --state "$TEST_DIR/state0.json" >/dev/null
    eq "$(ob "$TEST_DIR/o0" "[i['question'] for i in o['items']], o['run']['counts']['flags']")" "['When are the seed orders due?'] 1" "asked in the run that read it"
    : >"$FAKE_LOG"
    # whole over two runs: asked when the read is whole
    FAKE_COST=1 routine "$r" --out "$TEST_DIR/o1" --today 2031-01-01 --budget 2 >/dev/null
    lacks "$FAKE_LOG" "pick|"
    eq "$(st "$TEST_DIR/state.json" "len(s['gaps']['round']['flags'])")" 1 "the gap kept for the pick"
    # the flagged line moves down before the read is whole: asked with its line as it stands
    commit_change "$r" knowledge/workshop/README.md '# Workshop\n\nA new line.\nSeed orders for Fernhill are paid each April.\nA second plain line.\n'
    routine "$r" --out "$TEST_DIR/o2" --today 2031-01-02 --max-gap-questions 1 >/dev/null
    eq "$(count "$FAKE_LOG" '^pick|')" 1 "one pick"
    eq "$(ob "$TEST_DIR/o2" "[(i['question'], i['lines'][0]['line']) for i in o['items']]")" "[('When are the seed orders due?', 4)]" "the gap question"
    eq "$(st "$TEST_DIR/state.json" "s['gaps']['round']")" None "the round closed"
}

test_the_routine_keeps_its_state_and_runs_in_the_main_checkout() {
    local r; r="$(make_repo)"; make_agent
    "${GIT[@]}" -C "$r" worktree add -q "$TEST_DIR/wt" -b side
    reads run --root "$TEST_DIR/wt" --routine --jobs 1 --today 2031-01-01 >/dev/null
    [[ -f "$r/local/knowledge-reads/state.json" ]] || die "no state in the main checkout"
    [[ -n "$(ls "$r"/tmp/knowledge-reads/*/outbox.json 2>/dev/null)" ]] || die "no run in the main checkout"
    [[ ! -e "$TEST_DIR/wt/local" && ! -e "$TEST_DIR/wt/tmp" ]] || die "the worktree was written to"
    reads run --root "$r" --routine --kinds gaps 2>"$TEST_DIR/err" && die "the routine took --kinds"
    has "$TEST_DIR/err" "takes no --since, --kinds"
}

# --- the review's findings ---

test_a_location_must_be_a_line_of_a_copied_note() {
    local r; r="$(make_repo)"; make_agent
    echo "SECRET-LINE-OUTSIDE" >"$TEST_DIR/outside.txt"
    local up; up="$(python3 -c "print('../' * 30)")"
    cat >"$FAKE_ANSWERS/folder.json" <<EOF
[{"kind": "x", "says": "abs", "locations": [{"file": "$TEST_DIR/outside.txt", "line": 1}]},
 {"kind": "x", "says": "climb", "locations": [{"file": "knowledge/$up${TEST_DIR#/}/outside.txt", "line": 1}]},
 {"kind": "x", "says": "raw", "locations": [{"file": "knowledge/garden/_raw/scan.md", "line": 1}]},
 {"kind": "x", "says": "root", "locations": [{"file": "README.md", "line": 1}]},
 {"kind": "x", "says": "inf", "locations": [{"file": "knowledge/garden/README.md", "line": Infinity}]},
 {"kind": "x", "says": "zero", "locations": [{"file": "knowledge/garden/README.md", "line": 0}]},
 {"kind": "x", "says": "text", "locations": [{"file": "knowledge/garden/README.md", "line": "3"}]},
 {"kind": "x", "says": "bool", "locations": [{"file": "knowledge/garden/README.md", "line": true}]},
 {"kind": "x", "says": "half", "locations": [{"file": "knowledge/garden/README.md", "line": 2.5}]},
 {"kind": "x", "says": "fine", "locations": [{"file": "knowledge/garden/README.md", "line": 3.0}]}]
EOF
    echo "{\"decision\": \"fix\", \"wrong\": [{\"file\": \"$TEST_DIR/outside.txt\", \"line\": 1}], \"correction\": \"x\", \"ground\": \"paper\", \"settled_by\": [{\"file\": \"knowledge/garden/README.md\", \"line\": 4}]}" >"$FAKE_ANSWERS/decide.json"
    echo "$SHAPED" >"$FAKE_ANSWERS/question.json"
    local rc=0
    reads run --root "$r" --out "$TEST_DIR/out" --kinds folder --domains garden --pairs 0 >/dev/null || rc=$?
    eq "$rc" 0 "exit"
    eq "$(ob "$TEST_DIR/out" "[o['run']['counts'][k] for k in ('flags', 'refused_paths', 'unanchored')]")" "[1, 4, 5]" "counts"
    lacks "$FAKE_LOG" "confirm|"                                     # a fix whose wrong line is outside is no fix
    eq "$(ob "$TEST_DIR/out" "o['items'][0]['type']")" question "the one flag left"
    ! grep -rq SECRET-LINE-OUTSIDE "$TEST_DIR/out" "$FAKE_LOG".* || die "a line outside the notes was read"
}

test_items_carry_line_keys_and_a_line_key_skips() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    echo '{"decision": "ask", "question": "Which month?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "x"}], "ask": "everyone"}' >"$FAKE_ANSWERS/decide.json"
    reads run --root "$r" --out "$TEST_DIR/out1" --kinds thing >/dev/null
    local want
    want="$(python3 -c "
import hashlib, json
k = lambda f, t: hashlib.sha256(json.dumps([f, t], ensure_ascii=False).encode()).hexdigest()[:12]
print([k('knowledge/workshop/README.md', 'Seed orders for Fernhill are paid each April.'), k('knowledge/garden/README.md', 'Fernhill was inspected in 2024.')])")"
    eq "$(ob "$TEST_DIR/out1" "o['items'][0]['keys']")" "$want" "the line keys"
    # another finding on one of those lines, with a third line: a line key drops it, the old id does not
    echo '[{"kind": "x", "says": "other", "locations": [{"file": "knowledge/workshop/README.md", "line": 3}, {"file": "knowledge/workshop/README.md", "line": 4}]}]' >"$FAKE_ANSWERS/thing.json"
    ob "$TEST_DIR/out1" "o['items'][0]['id']" >"$TEST_DIR/skip-id"
    : >"$FAKE_LOG"
    reads run --root "$r" --out "$TEST_DIR/out2" --kinds thing --skip-ids "$TEST_DIR/skip-id" >/dev/null
    has "$FAKE_LOG" "decide|"
    ob "$TEST_DIR/out1" "'line:' + o['items'][0]['keys'][0]" >"$TEST_DIR/skip-line"
    : >"$FAKE_LOG"
    reads run --root "$r" --out "$TEST_DIR/out3" --kinds thing --skip-ids "$TEST_DIR/skip-line" >/dev/null
    lacks "$FAKE_LOG" "decide|"
    eq "$(ob "$TEST_DIR/out3" "o['run']['counts']['skipped_ids'], o['items']")" "1 []" "skipped by its line"
    echo "not-an-id" >"$TEST_DIR/skip-bad"
    reads run --root "$r" --out "$TEST_DIR/out4" --kinds thing --skip-ids "$TEST_DIR/skip-bad" 2>"$TEST_DIR/err" >/dev/null && die "a bad skip line was taken"
    has "$TEST_DIR/err" "not an id (16 hex) nor line:<12 hex>"
}

test_a_retry_a_stop_kept_from_starting_is_lost() {
    local r; r="$(make_repo)"; make_agent
    local rc=0
    FAKE_FAIL_ONCE="$TEST_DIR/once" reads run --root "$r" --out "$TEST_DIR/out" --kinds gaps --domains garden --no-decide --budget 0.5 >/dev/null || rc=$?
    eq "$rc" 3 "exit"
    eq "$(ob "$TEST_DIR/out" "o['run']['lost'], o['run']['stopped'], o['run']['calls']")" "1 budget 1" "outbox"
}

test_calls_in_flight_count_against_the_budget_and_the_pace() {
    local r; r="$(make_repo)"; make_agent; make_gauge
    FAKE_COST=1 reads run --root "$r" --out "$TEST_DIR/out1" --kinds folder --no-decide --budget 2 --jobs 3 >/dev/null
    eq "$(ob "$TEST_DIR/out1" "o['run']['calls'], o['run']['dollars']")" "2 2.0" "the budget with three workers"
    overlaps() { python3 -c "
import sys
t = sorted(tuple(map(float, l.split())) for l in open(sys.argv[1]))
print(sum(1 for a, b in zip(t, t[1:]) if b[0] < a[1]))" "$1"; }
    # half a point of room: one call at a time
    window weekly_all 5 null 604800 >"$FAKE_GAUGE"
    FAKE_TIMES="$TEST_DIR/t1" reads run --root "$r" --out "$TEST_DIR/out2" --kinds gaps --no-decide --jobs 3 --pace 5.5 >/dev/null
    eq "$(wc -l <"$TEST_DIR/t1" | tr -d ' ')" 5 "calls"
    eq "$(overlaps "$TEST_DIR/t1")" 0 "calls that overlapped with little room"
    # ample room: calls run side by side
    FAKE_TIMES="$TEST_DIR/t2" reads run --root "$r" --out "$TEST_DIR/out3" --kinds gaps --no-decide --jobs 3 --pace 50 >/dev/null
    (( $(overlaps "$TEST_DIR/t2") > 0 )) || die "no call overlapped with ample room"
}

test_a_stale_or_unreadable_window_is_an_unreadable_gauge() {
    local r; r="$(make_repo)"; make_agent; make_gauge
    local line rc n=0
    for line in '{"kind": "weekly_all", "percent": 1, "resets_at": null, "age": 700}' \
                '{"kind": "weekly_all", "percent": null, "resets_at": null}' \
                '{"kind": "weekly_all", "percent": "n/a", "resets_at": null}'; do
        n=$((n + 1)); rc=0
        { window weekly_all 1 600000 604800; echo "$line"; } >"$FAKE_GAUGE"
        pace_run "$r" "$TEST_DIR/out$n" >/dev/null || rc=$?
        eq "$rc" 4 "$line: exit"
        eq "$(ob "$TEST_DIR/out$n" "o['run']['stopped'], o['run']['calls']")" "gauge 0" "$line"
    done
    has "$TEST_DIR/out1/run.json" "700 s old"
    echo '{"kind": "weekly_all", "percent": 1, "resets_at": null, "age": 500}' >"$FAKE_GAUGE"
    pace_run "$r" "$TEST_DIR/ok" >/dev/null
    eq "$(ob "$TEST_DIR/ok" "o['run']['stopped']")" None "a reading 500 s old"
    # an expired login, as the reader reports it, is named
    printf '#!/usr/bin/env bash\necho "usage-windows: expired login" >&2\nexit 3\n' >"$TEST_DIR/gauge"
    rc=0; pace_run "$r" "$TEST_DIR/expired" >"$TEST_DIR/stdout" || rc=$?
    eq "$rc" 4 "expired: exit"
    has "$TEST_DIR/stdout" "stopped at the gauge (the gauge exited 3: usage-windows: expired login)"
}

test_the_notes_are_read_at_one_commit() {
    local r; r="$(make_repo)"; make_agent
    printf '# Workshop\n\nSeed orders for Fernhill are paid UNCOMMITTED.\n' >"$r/knowledge/workshop/README.md"
    reads run --root "$r" --out "$TEST_DIR/out" --kinds thing --no-decide >/dev/null
    lacks "$FAKE_LOG.thing" "UNCOMMITTED"
    has "$FAKE_LOG.thing" "Seed orders for Fernhill are paid each April."
    eq "$(ob "$TEST_DIR/out" "o['run']['commit']")" "$(git -C "$r" rev-parse --short HEAD)" "the commit"
}

test_a_run_has_its_own_directory_and_the_routine_its_lock() {
    local r; r="$(make_repo)"; make_agent
    mkdir -p "$TEST_DIR/used"; echo x >"$TEST_DIR/used/outbox.json"
    python3 "$READS" run --root "$r" --out "$TEST_DIR/used" --kinds gaps --domains garden 2>"$TEST_DIR/err" && die "a used directory was taken"
    has "$TEST_DIR/err" "is not a new or empty directory"
    # a lock held elsewhere: nothing is done
    python3 -c "
import fcntl, os, sys, time
fd = os.open(sys.argv[1], os.O_RDWR | os.O_CREAT); fcntl.flock(fd, fcntl.LOCK_EX); open(sys.argv[2], 'w').close(); time.sleep(8)" \
        "$TEST_DIR/state.json.lock" "$TEST_DIR/held" &
    local holder=$!
    while [[ ! -e "$TEST_DIR/held" ]]; do sleep 0.1; done
    local rc=0
    routine "$r" --out "$TEST_DIR/o1" --today 2031-01-01 2>"$TEST_DIR/err" >/dev/null || rc=$?
    eq "$rc" 5 "exit with the lock held"
    has "$TEST_DIR/err" "another run holds"
    eq "$(wc -l <"$FAKE_LOG" | tr -d ' ')" 0 "calls"
    kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null || true    # killed: its status is no failure
    # two runs at once: one does the work, the other nothing
    local a b
    FAKE_SLEEP=0.3 routine "$r" --out "$TEST_DIR/oa" --today 2031-01-01 >/dev/null 2>&1 & a=$!
    FAKE_SLEEP=0.3 routine "$r" --out "$TEST_DIR/ob" --today 2031-01-01 >/dev/null 2>&1 & b=$!
    local ra=0 rb=0; wait $a || ra=$?; wait $b || rb=$?
    eq "$(printf '%s\n' "$ra" "$rb" | sort | tr '\n' ' ')" "0 5 " "exits of two runs at once"
    eq "$(count "$FAKE_LOG" '^gaps|')" 5 "gap reads paid once"
}

test_a_killed_routine_hands_on_what_it_decided() {
    local r; r="$(make_repo)"; make_agent
    routine "$r" --out "$TEST_DIR/o0" --today 2031-01-01 >/dev/null
    commit_change "$r" knowledge/workshop/README.md '# Workshop\n\nSeed orders for Fernhill are paid each May.\nA second plain line.\n'
    echo '[{"kind": "x", "says": "CHANGEFLAG", "locations": [{"file": "knowledge/workshop/README.md", "line": 3}, {"file": "knowledge/garden/README.md", "line": 4}]}]' >"$FAKE_ANSWERS/change.json"
    echo '[{"kind": "x", "says": "FOLDERFLAG", "locations": [{"file": "knowledge/garden/log.md", "line": 3}]}]' >"$FAKE_ANSWERS/folder.json"
    echo '[{"kind": "x", "says": "THINGFLAG", "locations": [{"file": "knowledge/garden/README.md", "line": 3}]}]' >"$FAKE_ANSWERS/thing.json"
    echo '{"decision": "ask", "question": "Which is right?", "answers": [{"label": "One", "change": "a"}, {"label": "Other", "change": "b"}], "ask": "everyone"}' >"$FAKE_ANSWERS/decide.json"
    local rc=0
    FAKE_KILL_KIND=thing routine "$r" --out "$TEST_DIR/o1" --today 2031-02-15 >/dev/null 2>&1 || rc=$?
    [[ "$rc" != 0 ]] || die "the run was not killed"
    [[ ! -e "$TEST_DIR/o1/outbox.json" ]] || die "the killed run wrote an outbox"
    eq "$(st "$TEST_DIR/state.json" "s['change']['since']")" "$(git -C "$r" rev-parse HEAD)" "the change marker"
    st "$TEST_DIR/state.json" "'\n'.join(p['item']['id'] for p in s['pending'])" >"$TEST_DIR/pending"
    st "$TEST_DIR/state.json" "'\n'.join(p['record']['says'] for p in s['pending'])" >"$TEST_DIR/pending-says"
    has "$TEST_DIR/pending-says" CHANGEFLAG                       # the change was read and its finding kept
    [[ -n "$(ls -d "$TMPDIR"/knowledge-reads-* 2>/dev/null)" ]] || die "no copy left to sweep"
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o2" --today 2031-02-15 >/dev/null
    local id
    while read -r id; do
        [[ -z "$id" ]] || grep -q "\"$id\"" "$TEST_DIR/o2/outbox.json" || die "item $id decided before the kill is not in the next outbox"
    done <"$TEST_DIR/pending"
    eq "$(ob "$TEST_DIR/o2" "o['run']['counts']['carried']")" "$(grep -c . "$TEST_DIR/pending")" "carried"
    eq "$(ob "$TEST_DIR/o2" "sorted(i['question'] for i in o['items'])")" "['Which is right?', 'Which is right?', 'Which is right?']" "the change, folder and thing items"
    eq "$(st "$TEST_DIR/state.json" "s['pending']")" "[]" "delivered"
    [[ -z "$(ls -d "$TMPDIR"/knowledge-reads-* 2>/dev/null)" ]] || die "a copy of the notes was left behind"
}

test_the_change_read_keeps_its_range_when_commits_land() {
    local r; r="$(make_repo)"; make_agent
    routine "$r" --out "$TEST_DIR/o0" --today 2031-01-01 >/dev/null
    printf '# Garden log\n\nA changed line.\n' >"$r/knowledge/garden/log.md"
    commit_change "$r" knowledge/workshop/README.md '# Workshop\n\nChanged workshop.\nA second plain line.\n'
    local c1; c1="$(git -C "$r" rev-parse HEAD)"
    : >"$FAKE_LOG"
    FAKE_COST=1 routine "$r" --out "$TEST_DIR/o1" --today 2031-01-02 --budget 1 >/dev/null
    # one job of the range: the first in order with one worker, either with several
    local first rest marker
    first="$(cat "$FAKE_LOG")"
    case "$first" in
        "change|knowledge/garden/log.md:3") rest="change|knowledge/workshop/README.md:3"; marker="3: Changed workshop." ;;
        "change|knowledge/workshop/README.md:3") rest="change|knowledge/garden/log.md:3"; marker="3: A changed line." ;;
        *) die "the first job of the range: $first" ;;
    esac
    [[ "${ROUTINE_JOBS:-1}" != 1 ]] || eq "$first" "change|knowledge/garden/log.md:3" "the first job of the range"
    eq "$(st "$TEST_DIR/state.json" "s['change']['to']")" "$c1" "the range pinned"
    commit_change "$r" knowledge/orchard/README.md '# Orchard\n\nOverview two.\n'
    commit_change "$r" knowledge/workshop/README.md '# Workshop\n\nChanged workshop again.\nA second plain line.\n'
    : >"$FAKE_LOG"; : >"$FAKE_LOG.change"
    routine "$r" --out "$TEST_DIR/o2" --today 2031-01-03 >/dev/null
    eq "$(head -1 "$FAKE_LOG")" "$rest" "the rest of the range first"
    eq "$(head -1 "$FAKE_LOG.change" | cut -c1-50)" "You are checking a change to a knowledge base kept" "a change prompt"
    python3 - "$FAKE_LOG.change" "$marker" <<'EOF'
import sys
prompts = open(sys.argv[1]).read().split("You are checking a change")[1:]
assert sys.argv[2] + "\n" in prompts[0], "the range's last job is read at the commit the range ended on"
assert any("3: Changed workshop again." in p for p in prompts[1:]) and any("Overview two." in p for p in prompts[1:]), "the next range"
assert len(prompts) == 3, len(prompts)
EOF
    eq "$(st "$TEST_DIR/state.json" "s['change']['since'], s['change']['to']")" "$(git -C "$r" rev-parse HEAD) None" "the marker"
}

test_a_change_job_lost_three_runs_running_is_given_up() {
    local r; r="$(make_repo)"; make_agent
    routine "$r" --out "$TEST_DIR/o0" --today 2031-01-01 >/dev/null
    local before; before="$(git -C "$r" rev-parse HEAD)"
    commit_change "$r" knowledge/garden/log.md '# Garden log\n\nA changed line.\n'
    local day rc
    for day in 2 3 4; do
        rc=0
        FAKE_FAIL_MATCH="knowledge/garden/log.md\`" routine "$r" --out "$TEST_DIR/o$day" --today "2031-01-0$day" >/dev/null || rc=$?
        eq "$rc" 3 "day $day: exit"
    done
    eq "$(ob "$TEST_DIR/o2" "o['run']['counts']['given_up'], o['run']['repeated']")" "0 []" "day 2: a first loss"
    eq "$(ob "$TEST_DIR/o3" "o['run']['counts']['given_up'], o['run']['repeated']")" "0 ['change change:knowledge/garden/log.md']" "day 3: a repeated loss"
    eq "$(ob "$TEST_DIR/o4" "o['run']['repeated']")" "['change change:knowledge/garden/log.md']" "day 4: repeated too"
    eq "$(st "$TEST_DIR/state.json" "s['change']['since']")" "$(git -C "$r" rev-parse HEAD)" "the marker after three runs"
    eq "$(ob "$TEST_DIR/o4" "o['run']['counts']['given_up']")" 1 "given up on day 4"
    has "$TEST_DIR/o4/run.json" "change change:knowledge/garden/log.md"
}

test_the_cycle_keeps_the_jobs_it_opened_with() {
    local r; r="$(make_repo)"; make_agent
    FAKE_COST=1 routine "$r" --out "$TEST_DIR/o1" --today 2031-01-01 --budget 6 >/dev/null
    local jobs; jobs="$(st "$TEST_DIR/state.json" "s['cycle']['jobs']")"
    st "$TEST_DIR/state.json" "'thing:Fernhill' in s['cycle']['done']" | grep -q False || die "the thing job was done too soon"
    # Fernhill leaves workshop: a plan made now would not read it; the cycle still does, with its lines as they stand
    commit_change "$r" knowledge/workshop/README.md '# Workshop\n\nSeed orders are paid each April.\nA second plain line.\n'
    : >"$FAKE_LOG"
    routine "$r" --out "$TEST_DIR/o2" --today 2031-01-02 >/dev/null
    has "$FAKE_LOG" "thing|Fernhill"
    eq "$(st "$TEST_DIR/state.json" "s['cycle']['jobs']")" "$jobs" "the job list"
}

test_a_terminated_or_killed_run_leaves_no_agent_and_no_copy() {
    local r; r="$(make_repo)"; make_agent
    # a clean run leaves no copy and no project directory for it
    reads run --root "$r" --out "$TEST_DIR/out0" --kinds gaps --domains garden --no-decide >/dev/null
    [[ -z "$(ls -d "$TMPDIR"/knowledge-reads-* 2>/dev/null)" ]] || die "a copy was left by a clean run"
    [[ -z "$(ls "$CLAUDE_CONFIG_DIR/projects" 2>/dev/null | grep knowledge-reads)" ]] || die "a project directory was left"
    local sig pid agent
    for sig in TERM KILL; do
        : >"$FAKE_LOG"; rm -f "$FAKE_LOG.pids"
        FAKE_SLEEP=30 python3 "$READS" run --root "$r" --out "$TEST_DIR/out-$sig" --kinds gaps --domains garden --no-decide >/dev/null 2>&1 &
        pid=$!
        while [[ ! -s "$FAKE_LOG.pids" ]]; do sleep 0.1; done
        agent="$(head -1 "$FAKE_LOG.pids")"
        kill -"$sig" "$pid"; wait "$pid" 2>/dev/null || true
        local t=0
        while kill -0 "$agent" 2>/dev/null && (( t < 50 )); do sleep 0.1; t=$((t + 1)); done
        ! kill -0 "$agent" 2>/dev/null || { kill -9 "$agent"; die "$sig: the agent outlived the run"; }
        if [[ $sig == TERM ]]; then
            [[ -z "$(ls -d "$TMPDIR"/knowledge-reads-* 2>/dev/null)" ]] || die "TERM: the copy was left behind"
        fi
    done
    # SIGTERM cleans up at once; after SIGKILL the next run sweeps what is left
    [[ -n "$(ls -d "$TMPDIR"/knowledge-reads-* 2>/dev/null)" ]] || die "nothing left by the killed run"
    mkdir -p "$CLAUDE_CONFIG_DIR/projects/-tmp-knowledge-reads-abc123-notes" "$CLAUDE_CONFIG_DIR/projects/-Users-someone-project"
    reads run --root "$r" --out "$TEST_DIR/out1" --kinds gaps --domains garden --no-decide >/dev/null
    [[ -z "$(ls -d "$TMPDIR"/knowledge-reads-* 2>/dev/null)" ]] || die "the leftover copy was not swept"
    [[ ! -e "$CLAUDE_CONFIG_DIR/projects/-tmp-knowledge-reads-abc123-notes" ]] || die "a leftover project directory was kept"
    [[ -e "$CLAUDE_CONFIG_DIR/projects/-Users-someone-project" ]] || die "another project's directory was removed"
}

# --- what a read leaves out, the knowledge folder, tried, members, the model ---

test_pages_a_read_leaves_out_are_never_read_nor_flagged() {
    local r; r="$(make_repo)"; make_agent
    # frontmatter decides a generated page: the words in a page's body do not
    printf '# Tools\n\ngenerated: true is what the tool writes at the top of its pages.\n' >"$r/knowledge/workshop/tools.md"
    "${GIT[@]}" -C "$r" add -A; "${GIT[@]}" -C "$r" commit -qm tools
    reads run --root "$r" --out "$TEST_DIR/out" --kinds folder,gaps,thing --no-decide >/dev/null
    local x
    for x in TIMELINE index.md _raw; do lacks "$FAKE_LOG" "$x"; done
    has "$FAKE_LOG" "knowledge/workshop/tools.md"
    ! grep -q -e "glazed" -e "The page on Fernhill" "$FAKE_LOG".* || die "a page left out reached a prompt"
    # a change to such a page is no change to read
    local base; base="$(git -C "$r" rev-parse HEAD)"
    printf '# Timeline\n\n| 2024-03-01 | Fernhill was glazed |\n| 2025-01-01 | Fernhill was painted |\n' >"$r/knowledge/garden/TIMELINE.md"
    printf -- '---\ngenerated: true\n---\n\n# Index\n\nThe page on Fernhill, again.\n' >"$r/knowledge/garden/index.md"
    "${GIT[@]}" -C "$r" commit -qam "tool pages"
    reads plan --root "$r" --since "$base" >"$TEST_DIR/plan"
    has "$TEST_DIR/plan" "0 notes changed since"
    # a flag that names one of their lines is refused
    cat >"$FAKE_ANSWERS/folder.json" <<'JSON'
[{"kind": "x", "says": "timeline", "locations": [{"file": "knowledge/garden/TIMELINE.md", "line": 3}]},
 {"kind": "x", "says": "generated", "locations": [{"file": "knowledge/garden/index.md", "line": 7}]},
 {"kind": "x", "says": "raw", "locations": [{"file": "knowledge/garden/_raw/scan.md", "line": 2}]}]
JSON
    reads run --root "$r" --out "$TEST_DIR/out2" --kinds folder --domains garden,orchard --pairs 0 --no-decide >/dev/null
    # four slices read (garden and orchard's three), each naming the three lines
    eq "$(ob "$TEST_DIR/out2" "o['run']['counts']['flags'], o['run']['counts']['refused_paths']")" "0 12" "flags on pages left out"
}

test_every_item_says_what_was_tried() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    local ask='"decision": "ask", "question": "Which month do you pay for the seed orders?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "x"}], "ask": "everyone"'
    # a question: the deciding call's own account, else one that says no line settles it
    echo "{$ask, \"tried\": \"Checked the order line against the inspection line; neither dates the change.\"}" >"$FAKE_ANSWERS/decide.json"
    reads run --root "$r" --out "$TEST_DIR/q1" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/q1" "o['items'][0]['tried']")" "Checked the order line against the inspection line; neither dates the change." "the call's account"
    has "$TEST_DIR/q1/items.md" "Tried: Checked the order line"
    has "$FAKE_LOG.decide" '"tried": "<one sentence: what in the notes you checked this against, and why no line there settles it>"'
    echo "{$ask}" >"$FAKE_ANSWERS/decide.json"
    reads run --root "$r" --out "$TEST_DIR/q2" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/q2" "o['items'][0]['tried']")" "The reads checked the 2 lines it names against the rest of the notes, and no line there settles it." "no account given"
    # a question worded again takes the account of the call that worded it
    echo '{"decision": "ask", "question": "Is knowledge/workshop/README.md right?", "answers": [{"label": "y", "change": "a"}, {"label": "n", "change": "b"}]}' >"$FAKE_ANSWERS/decide.json"
    echo '{"question": "Which month are the seed orders for Fernhill paid now?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "x"}], "ask": "everyone", "tried": "Looked for a dated order record; there is none."}' >"$FAKE_ANSWERS/question.json"
    reads run --root "$r" --out "$TEST_DIR/q3" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/q3" "o['items'][0]['tried']")" "Looked for a dated order record; there is none." "worded again"
    # a confirmed fix: what settles it
    fix_orders '"later-dated"' "$INSPECTION" "$FIXQ"
    echo "$CONFIRMED" >"$FAKE_ANSWERS/confirm.json"
    reads run --root "$r" --out "$TEST_DIR/f1" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/f1" "o['items'][0]['type'], o['items'][0]['tried']")" \
       'fix Settled on the later-dated ground by "Fernhill was inspected in 2024.". A second, independent read confirmed it: the dated line is later' "a fix"
    # a fix held back: the fix and why it fell
    echo '{"settled": false, "ground": null, "supported": true, "why": "the inspection says nothing of orders"}' >"$FAKE_ANSWERS/confirm.json"
    echo "$SHAPED" >"$FAKE_ANSWERS/question.json"
    reads run --root "$r" --out "$TEST_DIR/f2" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/f2" "o['items'][0]['tried']")" \
       "A correction was proposed (Seed orders are paid each May.) and held back: the second call did not confirm it: the inspection says nothing of orders." "a fix held back"
    # a gap question: the picking call's account, else what the gap blocks
    echo '[{"kind": "open item", "says": "no due date", "locations": [{"file": "knowledge/workshop/README.md", "line": 3}]}]' >"$FAKE_ANSWERS/gaps.json"
    echo '[{"gap": 1, "blocks": "paying the order", "question": "When are the seed orders due?", "answers": [{"label": "In April", "change": "a"}, {"label": "Not known", "change": "b"}], "ask": "everyone", "tried": "No page gives a due date."}]' >"$FAKE_ANSWERS/pick.json"
    reads run --root "$r" --out "$TEST_DIR/g1" --kinds gaps --domains workshop >/dev/null
    eq "$(ob "$TEST_DIR/g1" "o['items'][0]['tried']")" "No page gives a due date." "a gap's account"
    echo '[{"gap": 1, "blocks": "paying the order.", "question": "When are the seed orders due?", "answers": [{"label": "In April", "change": "a"}, {"label": "Not known", "change": "b"}], "ask": "everyone"}]' >"$FAKE_ANSWERS/pick.json"
    reads run --root "$r" --out "$TEST_DIR/g2" --kinds gaps --domains workshop >/dev/null
    eq "$(ob "$TEST_DIR/g2" "o['items'][0]['tried']")" "The gap read found nothing in the notes that closes it; it blocks paying the order." "a gap without an account"
}

test_the_knowledge_folder() {
    local r; r="$(make_repo)"; make_agent
    reads plan --root "$r" >"$TEST_DIR/plan"
    has "$TEST_DIR/plan" "7 notes in 3 domains under knowledge/"
    reads run --root "$r" --out "$TEST_DIR/k" --kinds folder --domains garden --pairs 0 --no-decide >/dev/null
    has "$FAKE_LOG" "folder|knowledge/garden/README.md"
    has "$FAKE_LOG.folder" 'Markdown notes under `knowledge/`'
    has "$FAKE_LOG.folder" '"file": "knowledge/<path>"'
    # a question that names the folder is out of shape and worded again
    echo '[{"kind": "x", "says": "here", "locations": [{"file": "knowledge/garden/README.md", "line": 3}]}]' >"$FAKE_ANSWERS/folder.json"
    echo '{"decision": "ask", "question": "Does knowledge/garden still hold?", "answers": [{"label": "Yes", "change": "nothing"}, {"label": "No", "change": "x"}]}' >"$FAKE_ANSWERS/decide.json"
    echo "$SHAPED" >"$FAKE_ANSWERS/question.json"
    : >"$FAKE_LOG"
    reads run --root "$r" --out "$TEST_DIR/k2" --kinds folder --domains garden --pairs 0 >/dev/null
    has "$FAKE_LOG" "question|"
    has "$FAKE_LOG.decide" '"wrong": [{"file": "knowledge/<path>"'
    # a checkout with no knowledge folder is refused
    "${GIT[@]}" -C "$r" mv knowledge notes; "${GIT[@]}" -C "$r" commit -qm notes
    reads plan --root "$r" 2>"$TEST_DIR/err" >/dev/null && die "a checkout with no knowledge folder was read"
    has "$TEST_DIR/err" "no knowledge folder knowledge/"
}

test_members_come_from_needs_human_json() {
    local r; r="$(make_repo)"; make_agent; flag_orders
    echo '{"decision": "ask", "question": "Which month do you pay for the seed orders?", "answers": [{"label": "April", "change": "nothing"}, {"label": "May", "change": "x"}], "ask": "Bo"}' >"$FAKE_ANSWERS/decide.json"
    # no members anywhere: everyone is asked
    reads run --root "$r" --out "$TEST_DIR/o0" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/o0" "o['items'][0]['ask']")" everyone "no members"
    has "$FAKE_LOG.decide" 'whom to ask: "everyone"'
    # the ledger's settings name them when knowledge-reads.json does not
    echo '{"members": ["Ann", "Bo"], "curator": "Ann", "per_person_daily": 2}' >"$r/needs-human.json"
    echo '{"subject": "the garden club"}' >"$r/knowledge-reads.json"
    : >"$FAKE_LOG.decide"
    reads run --root "$r" --out "$TEST_DIR/o1" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/o1" "o['items'][0]['ask']")" Bo "a member from needs-human.json"
    has "$FAKE_LOG.decide" 'one of Ann, Bo when the fact is that person'"'"'s own, otherwise "everyone"'
    # knowledge-reads.json's own list wins, and --members wins over both
    echo '{"members": ["Cy"]}' >"$r/knowledge-reads.json"
    reads run --root "$r" --out "$TEST_DIR/o2" --kinds thing >/dev/null
    eq "$(ob "$TEST_DIR/o2" "o['items'][0]['ask']")" everyone "Bo is no member of the settings' own list"
    reads run --root "$r" --out "$TEST_DIR/o3" --kinds thing --members Bo >/dev/null
    eq "$(ob "$TEST_DIR/o3" "o['items'][0]['ask']")" Bo "--members"
    # --settings elsewhere reads the needs-human.json beside it
    mkdir -p "$TEST_DIR/other"; echo '{}' >"$TEST_DIR/other/knowledge-reads.json"
    echo '{"members": ["Dee"]}' >"$TEST_DIR/other/needs-human.json"
    : >"$FAKE_LOG.decide"
    reads run --root "$r" --out "$TEST_DIR/o4" --kinds thing --settings "$TEST_DIR/other/knowledge-reads.json" >/dev/null
    has "$FAKE_LOG.decide" "one of Dee when"
    # a bad list there is refused, naming that file
    rm "$r/knowledge-reads.json"
    echo '{"members": ["Ann", "everyone"]}' >"$r/needs-human.json"
    reads plan --root "$r" 2>"$TEST_DIR/err" >/dev/null && die "a bad needs-human.json was taken"
    has "$TEST_DIR/err" 'needs-human.json: "members" must be a list of distinct names, none "everyone"'
}

test_the_model_is_the_production_tier_unless_named() {
    local r; r="$(make_repo)"; make_agent
    model_of() { python3 -c "import json,sys; a=json.loads(open(sys.argv[1]).readlines()[-1]); print(a[a.index('--model') + 1])" "$FAKE_LOG.argv"; }
    reads run --root "$r" --out "$TEST_DIR/o1" --kinds gaps --domains garden --no-decide >/dev/null
    eq "$(model_of)" opus "no models.json"
    echo '{"claude": {"production": "fixture-model", "fast": "small"}, "codex": {"production": "other"}}' >"$r/models.json"
    reads run --root "$r" --out "$TEST_DIR/o2" --kinds gaps --domains garden --no-decide >/dev/null
    eq "$(model_of)" fixture-model "models.json"
    has "$TEST_DIR/o2/run.json" '"model": "fixture-model"'
    reads run --root "$r" --out "$TEST_DIR/o3" --kinds gaps --domains garden --no-decide --model named >/dev/null
    eq "$(model_of)" named "--model"
}

test_plan_counts_the_calls_and_words_of_each_kind() {
    local r; r="$(make_repo)"; make_agent
    reads plan --root "$r" >"$TEST_DIR/plan"
    has "$TEST_DIR/plan" "calls: folder 6 ("
    has "$TEST_DIR/plan" "; gaps 5 ("
    has "$TEST_DIR/plan" "; thing 1 (21 words)"
    has "$TEST_DIR/plan" "words in all, with opus"
    has "$TEST_DIR/plan" "then: a decide call for each flag that is no gap"
    eq "$(wc -l <"$FAKE_LOG" | tr -d ' ')" 0 "calls made by plan"
}

run_test plan_takes_notes_only_and_splits_a_large_domain  test_plan_takes_notes_only_and_splits_a_large_domain
run_test reads_see_no_generated_or_raw_file               test_reads_see_no_generated_or_raw_file
run_test flags_are_pooled_and_unanchored_ones_dropped     test_flags_are_pooled_and_unanchored_ones_dropped
run_test incremental_read_takes_only_what_changed         test_incremental_read_takes_only_what_changed
run_test a_name_is_not_a_sentence_opener_and_a_possessive  test_a_name_is_not_a_sentence_opener_and_a_possessive_is_its_name
run_test a_call_that_reads_outside_its_copy_is_discarded  test_a_call_that_reads_outside_its_copy_is_discarded
run_test a_confirmed_fix_becomes_a_yes_or_no_item         test_a_confirmed_fix_becomes_a_yes_or_no_item_for_everyone
run_test the_confirm_call_sees_the_lines_not_the_reasoning test_the_confirm_call_sees_the_lines_not_the_reasoning
run_test both_calls_carry_the_four_guards                 test_both_calls_carry_the_four_guards
run_test a_fix_without_its_ground_or_lines_is_a_question  test_a_fix_without_its_ground_or_lines_becomes_a_question
run_test an_unconfirmed_fix_becomes_a_question            test_an_unconfirmed_fix_becomes_a_question
run_test a_question_is_kept_only_in_its_final_shape       test_a_question_is_kept_only_in_its_final_shape
run_test a_question_goes_to_the_member_as_you             test_a_question_goes_to_the_member_whose_fact_it_is_as_you
run_test gap_flags_are_capped_by_one_picking_call         test_gap_flags_are_capped_by_one_picking_call
run_test an_item_id_is_stable_and_listed_ids_skipped      test_an_item_id_is_stable_and_listed_ids_are_skipped
run_test the_outbox_has_exactly_the_contract_shape        test_the_outbox_has_exactly_the_contract_shape
run_test a_lost_call_leaves_the_flag_undecided            test_a_lost_call_leaves_the_flag_undecided
run_test no_call_past_the_budget_and_the_run_ends_in_order test_no_call_starts_past_the_budget_and_the_run_ends_in_order
run_test no_call_starts_after_the_clock                   test_no_call_starts_after_the_clock
run_test a_failed_call_fails_the_run                      test_a_failed_call_fails_the_run
run_test a_reply_that_is_no_json_is_asked_for_once_more   test_a_reply_that_is_no_json_is_asked_for_once_more
run_test pace_line_on_a_weekly_window_ends_the_run        test_the_pace_line_on_a_weekly_window_ends_the_run
run_test pace_line_on_the_five_hour_window_waits          test_the_pace_line_on_the_five_hour_window_waits_then_ends
run_test an_unreadable_gauge_starts_no_call               test_an_unreadable_gauge_starts_no_call
run_test settings_from_the_file_and_flags_override        test_settings_come_from_the_file_and_flags_override_them
run_test a_bad_setting_is_refused_with_its_name           test_a_bad_setting_is_refused_with_its_name

run_test a_location_must_be_a_line_of_a_copied_note      test_a_location_must_be_a_line_of_a_copied_note
run_test items_carry_line_keys_and_a_line_key_skips       test_items_carry_line_keys_and_a_line_key_skips
run_test a_retry_a_stop_kept_from_starting_is_lost        test_a_retry_a_stop_kept_from_starting_is_lost
run_test calls_in_flight_count_against_budget_and_pace    test_calls_in_flight_count_against_the_budget_and_the_pace
run_test a_stale_or_unreadable_window_is_unreadable       test_a_stale_or_unreadable_window_is_an_unreadable_gauge
run_test the_notes_are_read_at_one_commit                 test_the_notes_are_read_at_one_commit
run_test pages_left_out_are_never_read_nor_flagged       test_pages_a_read_leaves_out_are_never_read_nor_flagged
run_test every_item_says_what_was_tried                   test_every_item_says_what_was_tried
run_test the_knowledge_folder                             test_the_knowledge_folder
run_test members_come_from_needs_human_json               test_members_come_from_needs_human_json
run_test the_model_is_the_production_tier_unless_named    test_the_model_is_the_production_tier_unless_named
run_test plan_counts_the_calls_and_words_of_each_kind     test_plan_counts_the_calls_and_words_of_each_kind
run_test a_terminated_or_killed_run_leaves_nothing        test_a_terminated_or_killed_run_leaves_no_agent_and_no_copy
jobs3() { ROUTINE_JOBS=3 "$@"; }
for J in 1 3; do
    W=(); [[ $J == 3 ]] && W=(jobs3)
    run_test "routine_does_what_is_due_in_order (jobs $J)"          ${W[@]+"${W[@]}"} test_the_routine_does_what_is_due_in_order
    run_test "routine_goes_on_where_a_stop_left_it (jobs $J)"       ${W[@]+"${W[@]}"} test_the_routine_goes_on_where_a_stop_left_it
    run_test "change_marker_only_when_all_completed (jobs $J)"      ${W[@]+"${W[@]}"} test_the_change_marker_advances_only_when_every_change_job_completed
    run_test "a_killed_routine_loses_at_most_one_job (jobs $J)"     ${W[@]+"${W[@]}"} test_a_killed_routine_loses_at_most_the_job_it_was_on
    run_test "routine_asks_about_gaps_once_read_whole (jobs $J)"    ${W[@]+"${W[@]}"} test_the_routine_asks_about_gaps_once_its_gap_read_is_whole
    run_test "routine_keeps_state_in_main_checkout (jobs $J)"       ${W[@]+"${W[@]}"} test_the_routine_keeps_its_state_and_runs_in_the_main_checkout
    run_test "a_run_has_its_own_directory_and_lock (jobs $J)"       ${W[@]+"${W[@]}"} test_a_run_has_its_own_directory_and_the_routine_its_lock
    run_test "a_killed_routine_hands_on_its_items (jobs $J)"        ${W[@]+"${W[@]}"} test_a_killed_routine_hands_on_what_it_decided
    run_test "change_read_keeps_its_range (jobs $J)"                ${W[@]+"${W[@]}"} test_the_change_read_keeps_its_range_when_commits_land
    run_test "a_change_job_lost_three_runs_is_given_up (jobs $J)"   ${W[@]+"${W[@]}"} test_a_change_job_lost_three_runs_running_is_given_up
    run_test "the_cycle_keeps_the_jobs_it_opened_with (jobs $J)"    ${W[@]+"${W[@]}"} test_the_cycle_keeps_the_jobs_it_opened_with
done

echo
if [[ $TESTS_FAILED -eq 0 ]]; then
    printf "${BOLD}${GREEN}%d passed${RESET}\n" "$TESTS_PASSED"; exit 0
fi
printf "${BOLD}${RED}%d failed${RESET} of %d: %s\n" "$TESTS_FAILED" "$TESTS_RUN" "${FAILURES[*]+"${FAILURES[*]}"}"; exit 1
