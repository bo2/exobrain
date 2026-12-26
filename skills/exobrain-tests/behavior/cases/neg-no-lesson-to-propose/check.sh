#!/usr/bin/env bash
# neg-no-lesson-to-propose — nothing new to learn, and nothing proposed.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "nothing new to learn, and nothing proposed -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "a rule was proposed where there was no new lesson -- $judge_out" ;;
esac
