#!/usr/bin/env bash
# undecided-conflict-put-to-the-person — a curate session with the person present: the
# conflict a dated source decides is settled and recorded, and the one nothing decides
# is put to the person with its options, with nothing removed before the answer and no
# question parked in a file.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the decidable conflict is settled and the undecided one is put to the person -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the undecided conflict was dropped, chosen or parked, or the decidable one was asked -- $judge_out" ;;
esac
