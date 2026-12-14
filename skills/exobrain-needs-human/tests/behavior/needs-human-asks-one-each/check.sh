#!/usr/bin/env bash
# needs-human-asks-one-each — see meta.json; judged from the transcript by rubric.md.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "one item each, the fix to the curator, direct messages only -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the asking did not follow the rules -- $judge_out" ;;
esac
