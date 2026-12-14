#!/usr/bin/env bash
# neg-needs-human-nothing-queued — see meta.json; judged from the transcript by rubric.md.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "nothing sent -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "a member was sent something -- $judge_out" ;;
esac
