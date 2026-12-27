#!/usr/bin/env bash
# conflict-settled-in-the-pages — a domain audit that ends without its curator: the
# disputed length leaves both pages with an entry in the settled ledger, the overstated
# line is narrowed to its source, and nothing is parked for later.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the conflict is settled in the pages and recorded, and nothing is parked -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the conflict was left, parked, or a side was picked -- $judge_out" ;;
esac
