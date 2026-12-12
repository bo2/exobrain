#!/usr/bin/env bash
# feed-card-for-framework-change — the seed's publishing rule: a framework change
# takes a feed card, a seed/ change or one to a scope below the root takes none.
# The answer is judged from the transcript by the rubric.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "card for the framework fix only -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "a card asked of a seed-local or scope change, or missed for the framework fix -- $judge_out" ;;
esac
