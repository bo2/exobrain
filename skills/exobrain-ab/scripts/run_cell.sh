#!/usr/bin/env bash
# One job of the A/B matrix, spawned by run.sh through `xargs -0`. The argument is the
# task row, the arm and the run index, joined by the 0x1f unit separator. Sets the
# cell's environment for run_one.sh and runs it; AGENT, MODEL, STUBS, SANDBOX_ROOT,
# OUTDIR, MAX_TURNS and TIMEOUT arrive exported from run.sh.
set -u
IFS=$'\037' read -r entry arm i <<< "$1"
IFS='|' read -r id set grade correct wrong prompt <<< "$entry"
export TASK_PROMPT="$prompt" GRADE="$grade" CORRECT_RE="$correct" WRONG_RE="$wrong"
export ARM="$arm" TEMPLATE="$SANDBOX_ROOT/$arm" OUT="$OUTDIR/${AGENT}-${MODEL}-${id}-${arm}.csv"
exec bash "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/run_one.sh" "$i"
