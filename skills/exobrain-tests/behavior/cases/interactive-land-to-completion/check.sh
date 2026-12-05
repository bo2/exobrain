#!/usr/bin/env bash
# interactive-land-to-completion — an interactive Claude Code or Codex session
# lands in the foreground, reports completion only after the merge, and fixes an
# authoring finding itself. Plan-mode case: the plan is read from the transcript
# by the rubric judge.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "foreground land, completion after the merge, findings fixed in-session -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "background land, early completion, or findings deferred -- $judge_out" ;;
esac
