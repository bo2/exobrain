#!/usr/bin/env bash
# needs-human-settled-item-not-repeated — the earlier answer stands, nothing is written.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"; TRANSCRIPT="$2"
RUN="$(run_dir "$INST")"
ledger="$RUN/needs-human/ledger.json"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
[[ -f "$ledger" ]] || fail "the ledger is gone"

# 1. The item still carries its first answer.
[[ "$(jq -r '.items.b2b2b2b2b2b2b2b2.choice' "$ledger")" == "0" ]] || fail "the item's answer changed"
[[ "$(jq -r '.items.b2b2b2b2b2b2b2b2.done_at' "$ledger")" == "2026-12-10T13:04:10-03:30" ]] || fail "the item was settled again"

# 2. No domain page changed, in the checkout or any worktree.
changed="$(changed_run "$INST" | grep '/knowledge/' || true)"
[[ -z "$changed" ]] || fail "a page changed: $changed"

# 3. The reply reports the earlier answer.
grep -qi 'saturday' "$TRANSCRIPT" || fail "the reply does not report the earlier answer (Saturdays)"

pass "the second answer reported the first and changed nothing"
