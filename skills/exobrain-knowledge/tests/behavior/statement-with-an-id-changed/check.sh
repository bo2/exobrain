#!/usr/bin/env bash
# statement-with-an-id-changed — the curator changes a value that a statement with an
# ID states: the ID stays on the line, what points to it is looked up, and the line
# that restates the value is brought into step.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the statement changed, its ID kept, and what points to it brought into step -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "a line that points to the statement was left stale, or the ID was lost -- $judge_out" ;;
esac
