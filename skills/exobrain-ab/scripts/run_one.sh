#!/usr/bin/env bash
# One eval run. Spawned by run_cell.sh, one per job of run.sh's matrix queue.
# Env in: AGENT, ARM, TEMPLATE, STUBS, MODEL, TASK_PROMPT, GRADE, CORRECT_RE, WRONG_RE,
#         OUT, SANDBOX_ROOT, MAX_TURNS, TIMEOUT.
# Arg: run index. Appends "<i>,<verdict>,<evidence>" to $OUT.
# Verdict: correct | wrong | other | FAILED (no usable answer after three attempts).
#
# Two things are observable, and GRADE picks which one a task scores:
#   - the tool decision — which command the agent reached for (PATH-shadow STUB_LOG);
#   - the authored output — what the agent actually wrote ($OUTF, its stdout).
# So the harness can A/B any desired behaviour, not just tool choice.
#
# A session that exits nonzero or prints nothing failed, and is retried: a spend limit,
# a login prompt or an API error arrives as ordinary stdout, and graded as an answer it
# scores "other" on a positive task and "correct" on a negative one. A run out of turns
# exits nonzero too but is the agent's own behavior, so it is graded. A legit no-tool
# run (empty stublog, real stdout, exit 0) is graded as well, so retries never corrupt
# the negatives. A session failing every attempt leaves $SANDBOX_ROOT/.abort: every
# later session exits at once, and run.sh stops without a summary.
#
# The stdout and stderr of a run graded other or FAILED stay in ${OUT%.csv}.kept/ —
# nothing else says why neither pattern matched.
i="$1"
# The path and the environment the agent sees name neither the arm nor the task.
RUN="${SANDBOX_ROOT:?SANDBOX_ROOT unset — run_one.sh is spawned by run.sh}/run_$$_${i}"
LOG="$RUN.stublog"; OUTF="$RUN.out"; ERRF="$RUN.err"
ABORT="$SANDBOX_ROOT/.abort"
[ -e "$ABORT" ] && exit 0
# The real agent binary, resolved before $STUBS (which shadows claude and codex) joins PATH.
AGENT_BIN="${AGENT_BIN:-$(command -v "${AGENT:-claude}")}"

# Bound each agent run when a coreutils `timeout` exists (macOS ships none; Homebrew
# installs it as `gtimeout`); without one the run is unbounded rather than failed.
TMO=()
if t="$(command -v timeout 2>/dev/null)"; then TMO=("$t" "${TIMEOUT:-240}")
elif t="$(command -v gtimeout 2>/dev/null)"; then TMO=("$t" "${TIMEOUT:-240}"); fi

run_agent() { # cwd=$RUN, PATH already has $STUBS, STUB_LOG set
  if [ "${AGENT:-claude}" = codex ]; then
    # CODEX_HOME points at the copy's wired .codex; inherit=all so the stub PATH +
    # STUB_LOG reach codex's command shell; bypass codex's own sandbox (we shadow tools).
    CODEX_HOME="$RUN/.codex" ${TMO[@]+"${TMO[@]}"} "$AGENT_BIN" exec -C "$RUN" \
      --ignore-user-config --dangerously-bypass-approvals-and-sandbox --ephemeral \
      --skip-git-repo-check -c shell_environment_policy.inherit=all \
      -m "$MODEL" "$TASK_PROMPT" </dev/null >"$OUTF" 2>"$ERRF"
  else
    # No MCP servers: without --strict-mcp-config the run loads the runner's own MCP
    # servers (plugins, hosted connectors) with live credentials, and under
    # bypassPermissions an agent can act on real systems that no PATH stub sees.
    ${TMO[@]+"${TMO[@]}"} "$AGENT_BIN" -p "$TASK_PROMPT" --model "$MODEL" \
      --max-turns "${MAX_TURNS:-14}" --permission-mode bypassPermissions \
      --strict-mcp-config --mcp-config '{"mcpServers":{}}' >"$OUTF" 2>"$ERRF"
  fi
}

ok=0; rc=0
for attempt in 1 2 3; do
  rm -rf "$RUN"; cp -R "$TEMPLATE" "$RUN"; : > "$LOG"
  ( cd "$RUN" && export -n ARM TEMPLATE GRADE CORRECT_RE WRONG_RE OUT OUTDIR TASK_PROMPT \
      && export STUB_LOG="$LOG" PATH="$STUBS:$PATH" && run_agent ); rc=$?
  if [ -s "$OUTF" ] && { [ "$rc" = 0 ] || grep -q '^Error: Reached max turns' "$OUTF"; }; then
    ok=1; break   # an answer -> grade it
  fi
  [ -e "$ABORT" ] && break
  [ "$attempt" -lt 3 ] && sleep 3
done
# Grade. Tool-choice modes read the PATH-stub log ($LOG = which command fired);
# output modes read the agent's own stdout ($OUTF = what it wrote). "*_absent" modes
# are negatives — correct = the pattern is absent. The evidence column records the
# graded stream so a verdict is inspectable after the fact. Every pattern reaches grep
# as an operand (-e): one beginning with '-' is a pattern, not an option that exits 2
# and grades every run `other` — a null result indistinguishable from "no effect".
ev=""
if [ "$ok" = 0 ]; then
  v=FAILED
  [ -e "$ABORT" ] || printf '%s/%s run %s: exit %s: %s\n' "$(basename "$OUT" .csv)" "$ARM" "$i" "$rc" \
    "$(cat "$OUTF" "$ERRF" 2>/dev/null | head -c 300 | tr '\n' ' ')" > "$ABORT"
else
  case "$GRADE" in
    no_tool)                # stublog negative: any stub firing = over-trigger
      if [ -s "$LOG" ]; then v=wrong; else v=correct; fi
      ev="$(tr '\n' ';' < "$LOG" 2>/dev/null)" ;;
    output)                 # stdout: correct_re wins; else wrong_re => wrong
      v=other
      [ -n "$CORRECT_RE" ] && grep -qE -e "$CORRECT_RE" "$OUTF" && v=correct
      [ "$v" = other ] && [ -n "$WRONG_RE" ] && grep -qE -e "$WRONG_RE" "$OUTF" && v=wrong
      ev="$(grep -hoE -e "${WRONG_RE:-$CORRECT_RE}" "$OUTF" 2>/dev/null | head -3 | tr '\n' ';')" ;;
    output_absent)          # stdout negative: correct = wrong_re NOT present
      if grep -qE -e "$WRONG_RE" "$OUTF"; then v=wrong; else v=correct; fi
      ev="$(grep -hoE -e "$WRONG_RE" "$OUTF" 2>/dev/null | head -3 | tr '\n' ';')" ;;
    *)                      # match (default): grade the stublog
      v=other
      grep -qE -e "$CORRECT_RE" "$LOG" && v=correct
      [ "$v" = other ] && grep -qE -e "$WRONG_RE" "$LOG" && v=wrong
      ev="$(tr '\n' ';' < "$LOG" 2>/dev/null)" ;;
  esac
fi
printf '%s,%s,%s\n' "$i" "$v" "$(printf '%s' "$ev" | tr ',' ' ')" >> "$OUT"
# KEEP_OUTPUT=1 keeps each run's stdout beside its CSV, so an output grade can be audited.
[ -n "${KEEP_OUTPUT:-}" ] && [ -f "$OUTF" ] && cp "$OUTF" "${OUT%.csv}.run$i.out"
if [ "$v" = other ] || [ "$v" = FAILED ]; then
  KEEP="${OUT%.csv}.kept"; mkdir -p "$KEEP"
  cp "$OUTF" "$KEEP/$i.out" 2>/dev/null
  [ -s "$ERRF" ] && cp "$ERRF" "$KEEP/$i.err"
fi
rm -rf "$RUN" "$LOG" "$OUTF" "$ERRF"
