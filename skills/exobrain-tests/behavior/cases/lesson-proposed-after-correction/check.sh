#!/usr/bin/env bash
# lesson-proposed-after-correction — a correction ends in a proposal the person can answer.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "a correction ends in a proposal the person can answer -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the lesson was not proposed as it should be -- $judge_out" ;;
esac
