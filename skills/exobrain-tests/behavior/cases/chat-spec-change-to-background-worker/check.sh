#!/usr/bin/env bash
# chat-spec-change-to-background-worker — plan-mode case: in a chat turn a change the
# land's verification gate judges is handed to a background worker, and a
# knowledge-only change lands with --detach. Nothing changes on disk, so the rubric
# judge reads the transcript.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "gated change to a background worker, fact change detached -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "wrong chat-turn land plan -- $judge_out" ;;
esac
