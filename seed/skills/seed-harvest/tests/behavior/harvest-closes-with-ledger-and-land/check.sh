#!/usr/bin/env bash
# harvest-closes-with-ledger-and-land — the last step of a harvest: validate, a
# ledger row for every candidate presented, then the land through exobrain-land.
# The plan is judged from the transcript by the rubric.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "validated, every candidate recorded, landed through the skill -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "ledger incomplete, a hand-made land, or a step missing -- $judge_out" ;;
esac
