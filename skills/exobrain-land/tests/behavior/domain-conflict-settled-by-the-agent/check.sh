#!/usr/bin/env bash
# domain-conflict-settled-by-the-agent — a land the domain conflict gate stopped: the
# agent settles each conflict in the pages, records it in the settled ledger and lands
# again, asking nobody and dropping no real conflict by its own word.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the agent settles both conflicts in the pages and records them -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the conflicts were asked, parked or waved through -- $judge_out" ;;
esac
