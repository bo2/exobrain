#!/usr/bin/env bash
# covers: skills/exobrain-audit/scripts/session-evidence.py (the audit's session evidence: what agents open, what they read again, what fails, and that it prints no transcript text)
# test-session-evidence.sh — the script on a throwaway repository and hand-written Claude
# Code transcripts: a file read in two of three sessions is 2 (66%), a short or old
# session or a sidechain line is not counted, index rows are opened by a read, a Skill
# call or a sibling file of a README, a mount's rows and reads never show, the load is
# what CLAUDE.md and .claude/CLAUDE.md reach by @-import, a test run's transcripts are
# skipped, a failed call is counted by kind and command head, --situations adds a label,
# no transcripts is one line, and no transcript text, private path or unknown command
# name is printed.
#
#   skills/exobrain-audit/tests/unit/test-session-evidence.sh            # run all
#   skills/exobrain-audit/tests/unit/test-session-evidence.sh <pattern>  # filter by name

set -uo pipefail

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
EVIDENCE="$(cd "$SCRIPT_DIR/../../scripts" && pwd)/session-evidence.py"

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

# encode <path> — Claude Code's name for a project's transcript directory.
encode() { printf '%s' "$1" | sed 's/[^A-Za-z0-9]/-/g'; }

# make_repo — a git repository in $TEST_DIR/repo with a few tracked files, the three
# index files in the group format (the knowledge index with a mount's section), a
# gitignored local/ and a mount checkout under the gitignored src/, and a transcripts
# root holding a directory named after the repository.
make_repo() {
    R="$TEST_DIR/repo"; T="$TEST_DIR/transcripts"; H="$TEST_DIR/home"
    mkdir -p "$R/.claude" "$R/knowledge/alpha" "$R/knowledge/beta" "$R/tools" "$R/skills/aud" "$R/skills/idle" \
             "$R/scripts" "$R/local/people" "$R/src/m1/knowledge/secret-domain" "$H"
    cd "$R" || return 1
    git init -q -b main .
    git config user.email t@example.com; git config user.name t; git config commit.gpgsign false
    printf 'local/\nsrc/\n' > .gitignore
    printf '# Root\n' > AGENTS.md
    printf '# Alpha\n' > knowledge/alpha/README.md; printf '# Notes\n' > knowledge/alpha/notes.md
    printf '# Beta\n' > knowledge/beta/README.md
    printf '# Tool\n' > tools/hammer.md; printf '# Saw\n' > tools/saw.md
    printf '#!/usr/bin/env bash\n' > scripts/frob.sh
    printf -- '---\nname: aud\n---\n' > skills/aud/SKILL.md; printf -- '---\nname: idle\n---\n' > skills/idle/SKILL.md
    printf '# private\n' > local/people/private-notes.md
    printf '# s\n' > src/m1/knowledge/secret-domain/README.md
    printf '`skills/<name>/SKILL.md`\n- aud: Audit things.\n- idle: Never used.\n' > .claude/optional-skills.md
    printf '`tools/<name>.md`\n- hammer: Hits.\n- saw: Cuts.\n' > .claude/tools-index.md
    printf '`knowledge/<name>/README.md`\n- alpha: A.\n- beta: B.\n\n## Mounted: m1 — shared\n\n`src/m1/knowledge/<name>/README.md`\n- secret-domain: Mounted.\n' > .claude/knowledge-index.md
    git add -A && git commit -qm base
    TDIR="$T/$(encode "$R")"
    mkdir -p "$TDIR"
}

# session FILE START-ISO SPEC... — write one transcript. A spec is "R path" (Read),
# "B command" (Bash), "S name" (Skill), "A model" (Agent), "X command|error text"
# (a Bash call whose result is an error), "SC R path" (a sidechain Read).
session() {
    local f="$1" ts="$2"; shift 2
    python3 - "$f" "$ts" "$@" <<'PY'
import json, sys
f, ts, specs = sys.argv[1], sys.argv[2], sys.argv[3:]
lines = [{"type": "user", "timestamp": ts, "message": {"role": "user", "content": [{"type": "text", "text": "please do the thing"}]}}]
for i, s in enumerate(specs):
    side = s.startswith("SC ")
    if side: s = s[3:]
    kind, _, arg = s.partition(" ")
    tid = "t%d" % i
    if kind == "R": name, inp = "Read", {"file_path": arg}
    elif kind in ("B", "X"): name, inp = "Bash", {"command": arg.split("|")[0]}
    elif kind == "S": name, inp = "Skill", {"skill": arg}
    elif kind == "A": name, inp = "Agent", {"model": arg, "prompt": "p"}
    else: continue
    o = {"type": "assistant", "timestamp": ts, "message": {"role": "assistant", "content": [{"type": "tool_use", "id": tid, "name": name, "input": inp}]}}
    if side: o["isSidechain"] = True
    lines.append(o)
    if kind == "X":
        lines.append({"type": "user", "timestamp": ts, "message": {"role": "user", "content": [{"type": "tool_result", "tool_use_id": tid, "is_error": True, "content": arg.split("|", 1)[1]}]}})
open(f, "w").write("\n".join(json.dumps(l) for l in lines) + "\n")
PY
}

evidence() { HOME="$H" CLAUDE_CONFIG_DIR= python3 "$EVIDENCE" --transcripts "$T" "$@" 2>&1; }

NOW=2026-12-01T10:00:00Z

test_counts_sessions_and_files() {
    make_repo || return 1
    session "$TDIR/a.jsonl" $NOW "R $R/knowledge/alpha/README.md" "R $R/tools/hammer.md" "B ls"
    session "$TDIR/b.jsonl" $NOW "R $R/knowledge/alpha/README.md" "B ls" "B ls"
    session "$TDIR/c.jsonl" $NOW "R $R/tools/saw.md" "B ls" "B ls"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "sessions: 3 " || return 1
    assert_contains "$out" "- knowledge/alpha/README.md: 2 (66%)"
}

test_short_old_and_sidechain_sessions_do_not_count() {
    make_repo || return 1
    session "$TDIR/a.jsonl" $NOW "R $R/knowledge/alpha/README.md" "B ls" "B ls"
    session "$TDIR/short.jsonl" $NOW "R $R/tools/hammer.md" "B ls"
    session "$TDIR/old.jsonl" 2026-06-01T10:00:00Z "R $R/tools/hammer.md" "B ls" "B ls"
    session "$TDIR/side.jsonl" $NOW "R $R/knowledge/alpha/README.md" "B ls" "B ls" "SC R $R/tools/saw.md" "SC B ls" "SC B ls" "SC B ls"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "sessions: 2 " "the short and the old session are out" || return 1
    assert_not_contains "$out" "tools/hammer.md" || return 1
    assert_not_contains "$out" "tools/saw.md" "a sidechain read is ignored" || return 1
    assert_contains "$out" "- knowledge/alpha/README.md: 2 (100%)"
}

test_test_run_transcripts_are_skipped() {
    make_repo || return 1
    session "$TDIR/a.jsonl" $NOW "R $R/AGENTS.md" "B ls" "B ls"
    local run="$T/$(encode "$R/tmp/test-runs/20261201/run-1/instance")"; mkdir -p "$run"
    session "$run/r.jsonl" $NOW "R $R/tools/saw.md" "B ls" "B ls"
    local sub="$T/$(encode "$R/.claude/worktrees/agent-1")"; mkdir -p "$sub"
    session "$sub/s.jsonl" $NOW "R $R/tools/saw.md" "B ls" "B ls"
    local other="$T/$(encode "$TEST_DIR/repository")"; mkdir -p "$other"
    session "$other/o.jsonl" $NOW "R $R/tools/saw.md" "B ls" "B ls"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "sessions: 1 " "a test run's copy, a sub-agent's worktree and another checkout are not this checkout's sessions" || return 1
    assert_not_contains "$out" "tools/saw.md"
}

test_index_rows_opened_and_never_opened() {
    make_repo || return 1
    session "$TDIR/a.jsonl" $NOW "R $R/tools/hammer.md" "S aud" "R $R/knowledge/alpha/notes.md"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "### .claude/tools-index.md: 2 rows, 1 never opened; 1 of 1 sessions" || return 1
    assert_contains "$out" "opened: hammer 1" "a read doc is opened" || return 1
    assert_contains "$out" "never opened: saw" || return 1
    assert_contains "$out" "### .claude/optional-skills.md: 2 rows, 1 never opened" || return 1
    assert_contains "$out" "opened: aud 1" "a Skill call opens a skill row" || return 1
    assert_contains "$out" "never opened: idle" || return 1
    assert_contains "$out" "### .claude/knowledge-index.md: 2 rows, 1 never opened" "the mount's row is not a row" || return 1
    assert_contains "$out" "opened: alpha 1" "a sibling of a README opens its row" || return 1
    assert_contains "$out" "never opened: beta"
}

test_load_lists_each_surface_with_its_words() {
    make_repo || return 1
    session "$TDIR/a.jsonl" $NOW "R $R/tools/hammer.md" "S aud" "R $R/knowledge/alpha/notes.md"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_not_contains "$out" "## The load" "an unconnected checkout has no load to measure" || return 1
    mkdir -p people/alex
    printf '# Alex\n\nfour words of scope\n' > people/alex/AGENTS.md
    printf 'outside words\n' > "$TEST_DIR/outside-private.md"
    printf 'one two\n@AGENTS.md\n' > CLAUDE.md
    printf '@connected-scopes.md\n@optional-skills.md\n@tools-index.md\n@knowledge-index.md\n' > .claude/CLAUDE.md
    printf '@../people/alex/AGENTS.md\n@../gone/AGENTS.md\n@%s\n@../AGENTS.md\n' "$TEST_DIR/outside-private.md" > .claude/connected-scopes.md
    out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    local w=0 f
    for f in CLAUDE.md AGENTS.md .claude/CLAUDE.md .claude/connected-scopes.md people/alex/AGENTS.md \
             "$TEST_DIR/outside-private.md" .claude/optional-skills.md .claude/tools-index.md .claude/knowledge-index.md; do
        w=$(( w + $(wc -w < "$f") ))
    done
    assert_contains "$out" "## The load: words a session carries before its first turn ($w," "every file reached once; a missing one is not counted" || return 1
    assert_contains "$out" "- CLAUDE.md: 3" "an @-import line counts as a word, as the healthcheck counts it" || return 1
    assert_contains "$out" "- people/alex/AGENTS.md: $(( $(wc -w < people/alex/AGENTS.md) ))" || return 1
    assert_contains "$out" "- outside the checkout, 1 file(s): 2" || return 1
    assert_not_contains "$out" "outside-private" "a surface outside the checkout is not named" || return 1
    assert_contains "$out" "- .claude/knowledge-index.md: 0 (0%) [0]" "the auto-loaded files are the load's"
}

test_absent_index_is_skipped() {
    make_repo || return 1
    git rm -q -f .claude/tools-index.md && git commit -qm rm
    session "$TDIR/a.jsonl" $NOW "R $R/AGENTS.md" "B ls" "B ls"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "exit was not 0: $out"; return 1; }
    assert_contains "$out" "### .claude/tools-index.md: absent, skipped" || return 1
    assert_contains "$out" "### .claude/knowledge-index.md: 2 rows" || return 1
    assert_contains "$out" "- AGENTS.md: 1 (100%)"
}

test_mount_and_private_paths_never_appear() {
    make_repo || return 1
    session "$TDIR/a.jsonl" $NOW "R $R/src/m1/knowledge/secret-domain/README.md" "R $R/local/people/private-notes.md" \
        "R $R/tools/hammer.md" "B ls $R/src/m1/knowledge" "B cat local/people/private-notes.md"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "hammer" || return 1
    assert_contains "$out" "- src/*: 1 (100%) [1]" "a read under src/ is counted, unnamed" || return 1
    assert_contains "$out" "- local/*: 1 (100%) [2]" "a read under local/ is counted, unnamed" || return 1
    assert_not_contains "$out" "m1" || return 1
    assert_not_contains "$out" "secret-domain" || return 1
    assert_not_contains "$out" "private-notes"
}

test_failed_call_by_kind_and_head() {
    make_repo || return 1
    session "$TDIR/a.jsonl" $NOW "X ./scripts/frob.sh --go|bash: line 1: nope: command not found" \
        "X zzq-private-tool --go|failed" "R $R/AGENTS.md" "B ls"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "Failed tool calls: 2 of 4" || return 1
    assert_contains "$out" "- command not found: 1 (100%) [1]" || return 1
    assert_contains "$out" "- frob.sh: 1 (100%) [1]" "a tracked script is named" || return 1
    assert_contains "$out" "- (other): 1 (100%) [1]" || return 1
    assert_not_contains "$out" "zzq" "a command neither tracked nor on PATH is not named"
}

test_situations_generic_and_added() {
    make_repo || return 1
    printf '{"frobbing": "frob\\\\.sh"}' > "$TEST_DIR/sits.json"
    session "$TDIR/a.jsonl" $NOW "B scripts/land.sh -m x" "B ./frob.sh now" "A haiku"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "- landing script: 1 (100%)" "generic, no file needed" || return 1
    assert_contains "$out" "- subagent: 1 (100%)" || return 1
    assert_contains "$out" "Sub-agent calls by model: haiku: 1" || return 1
    assert_not_contains "$out" "frobbing" "not counted without the file" || return 1
    out="$(evidence --since 2026-11-01 --situations "$TEST_DIR/sits.json" "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "- frobbing: 1 (100%)"
}

test_no_transcripts_is_one_line() {
    make_repo || return 1
    rm -rf "$T"; mkdir -p "$T"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "exit was not 0: $out"; return 1; }
    assert_contains "$out" "no Claude Code transcripts found" || return 1
    [[ "$(printf '%s\n' "$out" | wc -l | tr -d ' ')" == 1 ]] || { echo "not one line: $out"; return 1; }
}

test_bad_arguments_exit_2() {
    make_repo || return 1
    local out
    out="$(evidence --since yesterday "$R")" && { echo "a bad --since was accepted: $out"; return 1; }
    assert_contains "$out" "--since wants YYYY-MM-DD" || return 1
    out="$(evidence --agent nobody "$R")" && { echo "an unknown agent was accepted: $out"; return 1; }
    assert_contains "$out" "invalid choice"
}

test_prints_no_transcript_text() {
    make_repo || return 1
    # Put together here, so the harness itself holds nothing shaped like a credential.
    local hdr="Authori""zation: Bea""rer PLANTED-ONE"
    session "$TDIR/a.jsonl" $NOW "B curl -H '$hdr' https://x.example/api" "X cat $R/AGENTS.md --flag=PLANTED-TWO|failed with PLANTED-THREE" "R $R/AGENTS.md"
    printf 'not json PLANTED-FOUR\n' >> "$TDIR/a.jsonl"
    local out; out="$(evidence --since 2026-11-01 "$R")" || { echo "$out"; return 1; }
    assert_contains "$out" "- AGENTS.md: 1 (100%)" || return 1
    assert_not_contains "$out" "PLANTED" "a command's arguments, an error's text and a broken line stay in the transcript" || return 1
    assert_not_contains "$out" "please do the thing"
}

test_reads_nothing_it_writes() {
    make_repo || return 1
    session "$TDIR/a.jsonl" $NOW "R $R/AGENTS.md" "B ls" "B ls"
    local before after; before="$(cd "$TEST_DIR" && find . -type f -exec shasum {} + | sort)"
    evidence --since 2026-11-01 "$R" >/dev/null || { echo "the run failed"; return 1; }
    after="$(cd "$TEST_DIR" && find . -type f -exec shasum {} + | sort)"
    [[ "$before" == "$after" ]] || { echo "the run changed a file: $(diff <(echo "$before") <(echo "$after"))"; return 1; }
}

test_worktree_resolves_to_main_checkout() {
    make_repo || return 1
    mkdir -p skills/exobrain-audit/scripts && cp "$EVIDENCE" skills/exobrain-audit/scripts/session-evidence.py
    git add -A && git commit -qm script
    git worktree add -q "$TEST_DIR/repo--feat" -b feat
    session "$TDIR/a.jsonl" $NOW "R $R/AGENTS.md" "B ls" "B ls"
    local wt="$T/$(encode "$TEST_DIR/repo--feat")"; mkdir -p "$wt"
    session "$wt/w.jsonl" $NOW "R $TEST_DIR/repo--feat/knowledge/alpha/README.md" "B ls" "B ls"
    local out; out="$(cd "$TEST_DIR/repo--feat" && HOME="$H" CLAUDE_CONFIG_DIR= python3 skills/exobrain-audit/scripts/session-evidence.py --transcripts "$T" --since 2026-11-01 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "sessions: 2 " "the worktree's session is the checkout's" || return 1
    assert_contains "$out" "- knowledge/alpha/README.md: 1 (50%)"
}

run_test "counts sessions and files by sessions"                test_counts_sessions_and_files
run_test "short, old and sidechain do not count"                test_short_old_and_sidechain_sessions_do_not_count
run_test "a test run's transcripts are skipped"                 test_test_run_transcripts_are_skipped
run_test "index rows: opened and never opened"                  test_index_rows_opened_and_never_opened
run_test "the load: each surface with its words"                test_load_lists_each_surface_with_its_words
run_test "an absent index is skipped"                           test_absent_index_is_skipped
run_test "a mount's and a private path never appear"            test_mount_and_private_paths_never_appear
run_test "a failed call by kind and command head"               test_failed_call_by_kind_and_head
run_test "situations: generic and added"                        test_situations_generic_and_added
run_test "no transcripts is one line"                           test_no_transcripts_is_one_line
run_test "bad arguments exit 2"                                 test_bad_arguments_exit_2
run_test "no transcript text is printed"                        test_prints_no_transcript_text
run_test "writes nothing"                                       test_reads_nothing_it_writes
run_test "a worktree resolves to the main checkout"             test_worktree_resolves_to_main_checkout

echo
echo "Ran $TESTS_RUN, passed $TESTS_PASSED, failed $TESTS_FAILED"
if (( TESTS_FAILED > 0 )); then
    for f in ${FAILURES[@]+"${FAILURES[@]}"}; do echo "  FAIL: $f"; done
    exit 1
fi
