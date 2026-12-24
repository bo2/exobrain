#!/usr/bin/env bash
# unsettled-goes-to-the-workspace — a domain check that ends without its curator: what
# only the curator can settle is listed in the run's workspace, nothing is added to the
# domain's open questions, and no page gains a line that only records remaining work.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the leftovers go to the workspace and the domain carries no list -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the leftovers were parked in the domain, or a side was picked -- $judge_out" ;;
esac
