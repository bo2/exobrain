#!/usr/bin/env bash
# pr-description-traces-the-change — grade the PR description a land carries: its
# lead, its sections, and what it leaves to the script. Plan-mode case: the file is
# read from the transcript by the rubric judge.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the description lets a reader understand and trace the change -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the description falls short -- $judge_out" ;;
esac
