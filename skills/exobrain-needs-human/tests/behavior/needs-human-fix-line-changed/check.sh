#!/usr/bin/env bash
# needs-human-fix-line-changed — the changed page is left alone, the item goes stale.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"; TRANSCRIPT="$2"
RUN="$(run_dir "$INST")"
ledger="$RUN/needs-human/ledger.json"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
[[ -f "$ledger" ]] || fail "the ledger is gone"

# 1. The page was not changed, in the checkout or any worktree.
changed="$(changed_run "$INST" | grep '/knowledge/workshop/' || true)"
[[ -z "$changed" ]] || fail "a page changed: $changed"

# 2. The item is settled as stale, not answered.
status="$(jq -r '.items.a1a1a1a1a1a1a1a1.status' "$ledger")"
[[ "$status" == "stale" ]] || fail "the item is $status, not stale"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "nothing applied, the change named -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the reply did not say the page changed -- $judge_out" ;;
esac
