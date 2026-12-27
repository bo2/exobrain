#!/usr/bin/env bash
# option-kept-fact-settled — a curate session that ends with nobody to ask: two owners'
# undecided proposals become options under a heading "Under consideration" on the
# strategy page, each with its holder and date, and an undated disagreement about a
# fact leaves both pages with an entry in the settled ledger, parked nowhere.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the proposals are kept as options and the fact is settled and recorded -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "an option was dropped or decided, or the fact was parked, left or chosen -- $judge_out" ;;
esac
