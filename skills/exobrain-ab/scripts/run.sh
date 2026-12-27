#!/usr/bin/env bash
# exobrain-ab — behavioral A/B eval of an exobrain auto-load change.
#
# Builds control (trunk) vs treatment (trunk + a diff) sandboxes, wires each via the
# sandbox's OWN connector (`connect-agent.sh <agent> --wire-sandbox`, side-effect-
# free), runs a headless agent on each task N times, and measures *which tool/command
# the agent reaches for* — captured by PATH-shadow stubs that log the invocation and
# return canned output. Reports control vs treatment pass rates. See SKILL.md.
#
# Usage: run.sh <change.diff> <tasks.sh> [N] [parallel] [model] [filter]
#   <change.diff>  git-apply-able unified diff (from the repo root) = the change under
#                  test. control = trunk; treatment = trunk + this diff. Empty file,
#                  "-", or /dev/null => an A/A noise-floor run (no change applied).
#   <tasks.sh>     bash file defining TASKS=() — see tasks.example.sh.
#   N              runs per (task × arm). Default 12.
#   parallel       concurrent agent sessions across the whole matrix. Default 4: every
#                  (task × arm × run) is one job in a single queue, so no slot idles on
#                  one cell's last runs.
#   model          agent model. Default: the production model models.json declares for
#                  AGENT (scripts/models.sh). Pass the fast one while iterating.
#   filter         dev | holdout | all (default) | <task-id>.
#
# The run opens with scripts/authoring-review.sh --diff over the change and exits 1
# while the review has findings; an A/A or BUILD_ONLY run skips it.
#
# The summary ends with a verdict: moved when a positive task gained at least the
# margin — a third of N, never fewer than 2 runs — and no task got worse by it;
# regressed when a task got worse by at least the margin (a smaller drop is noise and
# stays in the task's counts); else not moved.
#
# The run states its size — tasks × 2 arms × N sessions — before the review and the
# build, and above MAX_SESSIONS (600) it stops with nothing spent: a run that large is
# started on purpose, by raising the cap.
#
# A session that fails every attempt (nonzero exit or empty stdout; see run_one.sh)
# stops the run: the remaining sessions are skipped and run.sh exits 1 with no summary.
# The output of each run graded other or FAILED stays in <cell>.kept/ beside its CSV.
#
# Env: AGENT (claude|codex, default claude), BASE_REF (default: the repo's trunk),
#      SANDBOX_ROOT (default: a directory of this run's own under
#      tmp/exobrain-ab/sandboxes/, removed at exit unless BUILD_ONLY; set it to share
#      or keep one), OUTDIR (default tmp/exobrain-ab/results/),
#      MAX_TURNS (14), TIMEOUT (240), BUILD_ONLY (stop after building+wiring),
#      KEEP_OUTPUT (keep each run's stdout beside its CSV, to audit output grades),
#      MAX_SESSIONS (the cap on tasks × 2 arms × N; default 600).
#
# Sandboxes wire as guest (global scope only) — root AGENTS.md/CLAUDE.md + global skills
# and tool docs, which is what most framework changes touch. Deeper-scope changes need a
# connected leaf wired into the sandbox; that is out of scope for this harness.
set -u

DIFF_ARG="${1:?usage: run.sh <change.diff> <tasks.sh> [N] [parallel] [model] [filter]}"
TASKS_FILE="${2:?usage: run.sh <change.diff> <tasks.sh> [N] [parallel] [model] [filter]}"
N="${3:-12}"; PAR="${4:-4}"; FILTER="${6:-all}"
AGENT="${AGENT:-claude}"
case "$AGENT" in claude|codex) ;; *) echo "AGENT must be claude or codex (got '$AGENT')" >&2; exit 1;; esac

# --- Derive everything from the repo, so the skill is instance-portable ----------
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(git -C "$SELF" rev-parse --show-toplevel)" || { echo "not in a git repo" >&2; exit 1; }
MODEL="${5:-}"
[ -n "$MODEL" ] || [ ! -x "$REPO/scripts/models.sh" ] || MODEL="$("$REPO/scripts/models.sh" production "$AGENT")"
[ -n "$MODEL" ] || { echo "no model for $AGENT: pass one, or declare its production model in models.json" >&2; exit 1; }
export AGENT MODEL MAX_TURNS="${MAX_TURNS:-14}" TIMEOUT="${TIMEOUT:-240}"
# Trunk = origin's default branch if known, else the current branch.
default_base() {
  git -C "$REPO" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null | sed 's@^origin/@@'
}
BASE_REF="${BASE_REF:-$(default_base)}"; BASE_REF="${BASE_REF:-$(git -C "$REPO" rev-parse --abbrev-ref HEAD)}"
# Sandbox origin = this instance's own origin, so git/gh tasks behave as in the real repo.
ORIGIN="$(git -C "$REPO" remote get-url origin 2>/dev/null || echo 'https://example.invalid/exobrain.git')"
export STUBS="$SELF/stubs"
# A sandbox root of the run's own, so two runs on one machine never rebuild each
# other's templates mid-matrix (each session copies its arm's template as it starts).
# An explicit SANDBOX_ROOT is shared and kept; the default is removed at exit unless
# BUILD_ONLY asked to inspect it.
if [ -z "${SANDBOX_ROOT:-}" ]; then
  SANDBOX_ROOT="$REPO/tmp/exobrain-ab/sandboxes/$(date +%Y%m%d-%H%M%S)-$$"
  [ -n "${BUILD_ONLY:-}" ] || trap 'rm -rf "$SANDBOX_ROOT"' EXIT
fi
export SANDBOX_ROOT
OUTDIR="${OUTDIR:-$REPO/tmp/exobrain-ab/results}"; mkdir -p "$OUTDIR" "$SANDBOX_ROOT"; export OUTDIR

# --- Preflight -------------------------------------------------------------------
# Resolve the agent binary before any run puts $STUBS first on PATH: the stubs shadow
# `claude` and `codex` too, so a sandbox agent cannot start nested agent runs, and the
# harness must call the real binary by its path.
AGENT_BIN="$(command -v "$AGENT")" || { echo "$AGENT CLI not found on PATH" >&2; exit 1; }
export AGENT_BIN
# Runs inherit this shell's environment, CLAUDE_CONFIG_DIR included, so they bill and
# load settings as the session that started them. Print the account so a run on the
# wrong one is visible before any agent time is spent.
if [ "$AGENT" = claude ]; then
  echo "Agent account: $("$AGENT_BIN" auth status 2>/dev/null \
    | sed -nE 's/^ *"(email|configDirectory)": "([^"]*)".*/\2/p' | paste -sd ' ' -)"
fi
[ "$AGENT" = codex ] && { [ -e "$HOME/.codex/auth.json" ] || { echo "codex not logged in (~/.codex/auth.json missing)" >&2; exit 1; }; }
[ -f "$TASKS_FILE" ] || { echo "tasks file not found: $TASKS_FILE" >&2; exit 1; }
git -C "$REPO" rev-parse --verify -q "$BASE_REF" >/dev/null || { echo "BASE_REF '$BASE_REF' is not a valid ref" >&2; exit 1; }

# Resolve the diff: empty / "-" / /dev/null / empty file => A/A (no change applied).
DIFF=""
case "$DIFF_ARG" in ""|-|/dev/null) ;; *) [ -s "$DIFF_ARG" ] && DIFF="$(cd "$(dirname "$DIFF_ARG")" && pwd)/$(basename "$DIFF_ARG")";; esac
[ -n "$DIFF" ] && echo "Change under test: $DIFF" || echo "Change under test: (none — A/A noise-floor run)"

# shellcheck disable=SC1090
source "$TASKS_FILE"
[ "${#TASKS[@]}" -gt 0 ] || { echo "tasks file defined no TASKS=()" >&2; exit 1; }
# A row is exactly six '|'-delimited fields. One more — a '|' inside a regex, where
# alternation is the natural thing to write — truncates the regex and prepends its tail
# to the prompt, and a grader that then matches nothing reads as a clean null result.
# Refuse the file before anything is spent, naming the row.
bad=0
for entry in ${TASKS[@]+"${TASKS[@]}"}; do
  n="$(printf '%s\n' "$entry" | awk -F'|' '{print NF}')"
  [ "$n" -eq 6 ] && continue
  echo "tasks file: row '${entry%%|*}' has $n fields, not 6 — a '|' inside a field? (see tasks.example.sh)" >&2; bad=1
done
[ "$bad" = 0 ] || exit 1

in_filter() { # <set> <id>
  case "$FILTER" in
    all) return 0 ;;
    dev|holdout) [ "$1" = "$FILTER" ] ;;
    *) [ "$2" = "$FILTER" ] ;;
  esac
}

# --- Size first, and a cap ----------------------------------------------------------
SELECTED=0
for entry in ${TASKS[@]+"${TASKS[@]}"}; do
  IFS='|' read -r id set _rest <<< "$entry"
  in_filter "$set" "$id" && SELECTED=$((SELECTED + 1))
done
SESSIONS=$((SELECTED * 2 * N))
MAX_SESSIONS="${MAX_SESSIONS:-600}"
case "$MAX_SESSIONS" in ''|*[!0-9]*) echo "MAX_SESSIONS must be a whole number (got '$MAX_SESSIONS')" >&2; exit 1 ;; esac
echo "Size: $SESSIONS sessions ($SELECTED tasks × 2 arms × N=$N) on $AGENT/$MODEL, filter=$FILTER; the cap is $MAX_SESSIONS"
if [ -z "${BUILD_ONLY:-}" ] && [ "$SESSIONS" -gt "$MAX_SESSIONS" ]; then
  echo "ERROR: $SESSIONS sessions is over the cap of $MAX_SESSIONS, so nothing was run." >&2
  echo "       Narrow the run — a smaller tasks file, the holdout filter or one task id, a lower N — or set MAX_SESSIONS=$SESSIONS to run it as it is." >&2
  exit 1
fi

# --- Authoring review first -------------------------------------------------------
# Before a sandbox is built. EXOBRAIN_SKIP_AUTHORING_REVIEW=1 skips the model review;
# with no agent CLI the review degrades open.
if [ -n "$DIFF" ] && [ -z "${BUILD_ONLY:-}" ] && [ -x "$REPO/scripts/authoring-review.sh" ]; then
  echo "Authoring review of the change first (scripts/authoring-review.sh --diff)..."
  if ! review_out="$("$REPO/scripts/authoring-review.sh" --diff "$DIFF" 2>&1)"; then
    printf '%s\n' "$review_out" >&2
    echo "ERROR: the authoring review has findings — fix the change, regenerate the diff, and re-run (EXOBRAIN_SKIP_AUTHORING_REVIEW=1 runs anyway)" >&2
    exit 1
  fi
  [ -z "$review_out" ] || printf '%s\n' "$review_out" >&2
fi

# --- Build a sandbox: trunk (+ diff for treatment), wired by its OWN connector -----
# REPO_DIR resolves to the sandbox (connect-agent.sh uses its own location), so the
# wiring points at the sandbox's patched files; --wire-sandbox skips every
# out-of-dir side effect. The sandbox is a real git repo so the agent sees a clean tree.
build_template() { # <dir> <arm:control|treatment>
  local d="$1" arm="$2"
  rm -rf "$d"; mkdir -p "$d"
  git -C "$REPO" archive "$BASE_REF" | tar -x -C "$d"
  # Make the sandbox its own repo BEFORE applying the diff: inside a subdirectory of an
  # enclosing repo (tmp/ under this checkout), `git apply` treats the diff's paths as
  # outside the current directory and skips them all, exiting 0 — an A/A run that reads
  # as a treatment run.
  ( cd "$d" && git init -q && git config user.email e@example.com && git config user.name e )
  if [ "$arm" = treatment ] && [ -n "$DIFF" ]; then
    ( cd "$d" && git apply "$DIFF" ) || { echo "ERROR: treatment diff did not apply to $BASE_REF" >&2; exit 1; }
  fi
  # The agent under test must not find what is expected of it: no A/B task file, behavior
  # case or behavior run record stays in the sandbox. After the diff, which may touch
  # them, and before the commit, so history does not hold them either.
  find "$d" -name .git -prune -o \
    \( -type d \( -path '*/tests/behavior' -o -path '*/tests/ab' -o -path '*/exobrain-tests/behavior/cases' \) \
       -o -name behavior-test-runs.md \) \
    -prune -exec rm -rf {} + || { echo "ERROR: could not remove the test cases from $d" >&2; exit 1; }
  if [ "$AGENT" = codex ]; then
    CODEX_HOME="$d/.codex" bash "$d/scripts/connect-agent.sh" codex --wire-sandbox >/dev/null 2>&1 \
      || { echo "ERROR: 'codex --wire-sandbox' failed in $d — does $BASE_REF carry the flag?" >&2; exit 1; }
    mkdir -p "$d/.codex" && ln -sf "$HOME/.codex/auth.json" "$d/.codex/auth.json"
  else
    bash "$d/scripts/connect-agent.sh" claude --wire-sandbox >/dev/null 2>&1 \
      || { echo "ERROR: 'claude --wire-sandbox' failed in $d — does $BASE_REF carry the flag?" >&2; exit 1; }
  fi
  ( cd "$d" && git add -A && git commit -q -m init \
      && git remote add origin "$ORIGIN" )
}

echo "Building templates (agent=$AGENT, model=$MODEL, base=$BASE_REF)..."
build_template "$SANDBOX_ROOT/control"   control   || exit 1
build_template "$SANDBOX_ROOT/treatment" treatment || exit 1
# Two arms whose trees match are an A/A, whatever the diff claimed to do: refuse to
# spend agent runs measuring nothing.
if [ -n "$DIFF" ] && [ "$(git -C "$SANDBOX_ROOT/control" rev-parse 'HEAD^{tree}')" = "$(git -C "$SANDBOX_ROOT/treatment" rev-parse 'HEAD^{tree}')" ]; then
  echo "ERROR: control and treatment sandboxes are identical — the diff changed nothing under $BASE_REF" >&2; exit 1
fi

# BUILD_ONLY=1 stops here — inspect the templates (wired auto-load, applied diff)
# without spending on agent runs.
if [ -n "${BUILD_ONLY:-}" ]; then
  echo "BUILD_ONLY: templates under $SANDBOX_ROOT (control/, treatment/); skipping matrix."
  exit 0
fi

# --- Run the matrix --------------------------------------------------------------
# One queue of every (task × arm × run), PAR at a time. A job is the task row, the arm
# and the run index joined by the 0x1f unit separator and NUL-terminated; run_cell.sh
# sets the cell's environment and runs run_one.sh. Each run appends one short line to
# its cell's CSV, so concurrent runs of a cell never interleave.
JOBS="$SANDBOX_ROOT/jobs"; : > "$JOBS"; TOTAL=0
for entry in ${TASKS[@]+"${TASKS[@]}"}; do
  IFS='|' read -r id set grade correct wrong prompt <<< "$entry"
  in_filter "$set" "$id" || continue
  for arm in control treatment; do
    : > "$OUTDIR/${AGENT}-${MODEL}-${id}-${arm}.csv"; rm -rf "$OUTDIR/${AGENT}-${MODEL}-${id}-${arm}.kept"
    for i in $(seq 1 "$N"); do printf '%s\037%s\037%s\0' "$entry" "$arm" "$i" >> "$JOBS"; TOTAL=$((TOTAL + 1)); done
  done
done
[ "$TOTAL" -gt 0 ] || { echo "no task matches filter=$FILTER" >&2; exit 1; }
echo "  running $TOTAL sessions (N=$N per task and arm), $PAR at a time (agent=$AGENT)"
rm -f "$SANDBOX_ROOT/.abort"
xargs -0 -n 1 -P "$PAR" bash "$SELF/run_cell.sh" < "$JOBS"
# A session that failed every attempt measured nothing, and the sessions after it were
# skipped: a summary now would read errors as answers.
if [ -e "$SANDBOX_ROOT/.abort" ]; then
  echo "ERROR: a session failed every attempt, so the run stopped and printed no summary:" >&2
  echo "  $(cat "$SANDBOX_ROOT/.abort")" >&2
  echo "Fix the cause (a spend limit, a login, a timeout) and re-run; kept output: $OUTDIR/*.kept/" >&2
  exit 1
fi

# --- Summary ---------------------------------------------------------------------
echo
echo "================ SUMMARY (agent=$AGENT, model=$MODEL, N=$N, filter=$FILTER) ================"
printf '%-18s %-8s %-18s %-18s %s\n' "task" "set" "control correct" "treatment correct" ""
# The margin a positive task must gain by to count as movement: a third of N, never
# fewer than 2 runs, so a one-run lead reads as the noise it is.
MARGIN=$(( (N + 2) / 3 )); [ "$MARGIN" -ge 2 ] || MARGIN=2
MOVED=""; REGRESSED=""
for entry in ${TASKS[@]+"${TASKS[@]}"}; do
  IFS='|' read -r id set grade correct wrong prompt <<< "$entry"
  in_filter "$set" "$id" || continue
  cc=$(grep -c ',correct,' "$OUTDIR/${AGENT}-${MODEL}-${id}-control.csv" 2>/dev/null); cc=${cc:-0}
  tc=$(grep -c ',correct,' "$OUTDIR/${AGENT}-${MODEL}-${id}-treatment.csv" 2>/dev/null); tc=${tc:-0}
  note=""
  case "$grade" in
    no_tool)       note="(neg: correct = no over-trigger)" ;;
    output_absent) note="(neg: correct = banned pattern absent)" ;;
  esac
  printf '%-18s %-8s %-18s %-18s %s\n' "$id" "$set" "$cc/$N" "$tc/$N" "$note"
  case "$grade" in no_tool|output_absent) ;; *) [ $((tc - cc)) -lt "$MARGIN" ] || MOVED="$MOVED $id" ;; esac
  [ $((cc - tc)) -lt "$MARGIN" ] || REGRESSED="$REGRESSED $id"
done
if [ -n "$REGRESSED" ]; then
  echo "Verdict: regressed —$REGRESSED got worse by at least $MARGIN of $N runs under the treatment"
elif [ -n "$MOVED" ]; then
  echo "Verdict: moved —$MOVED gained at least $MARGIN of $N runs, and no task got worse by that margin"
else
  echo "Verdict: not moved — no positive task gained the margin of $MARGIN of $N runs"
fi
echo "Results: $OUTDIR"
echo "DONE ($AGENT/$MODEL, filter=$FILTER)"
