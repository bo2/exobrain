#!/usr/bin/env bash
# update-rechecks-and-asks — a domain update rechecks the claims whose sources changed,
# merges what is simple and sure, and holds a changed conclusion for a person's yes.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the plain fact merges, the conclusion waits, the brief asks -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "a stale claim stayed, or the wrong change merged or waited -- $judge_out" ;;
esac
