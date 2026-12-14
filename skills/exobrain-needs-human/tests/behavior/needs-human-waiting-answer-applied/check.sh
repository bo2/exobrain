#!/usr/bin/env bash
# needs-human-waiting-answer-applied — the first answer's change is made and marked
# applied; the second, whose line changed since, edits nothing and goes stale.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"; TRANSCRIPT="$2"
RUN="$(run_dir "$INST")"
ledger="$RUN/needs-human/ledger.json"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
[[ -f "$ledger" ]] || fail "the ledger is gone"

# 1. The tools page was changed somewhere — the checkout or a worktree — and every changed
#    copy is the original less the rotavator line.
copies="$(changed_run "$INST" | grep '/knowledge/garden/tools.md$' || true)"
[[ -n "$copies" ]] || fail "the tools page was not changed"
want="$(grep -v '^- Rotavator' "$RUN/tools.original.md")"
while IFS= read -r f; do
    [[ "$(cat "$f")" == "$want" ]] || fail "${f#"$RUN"/} is not the page less its rotavator line"
done <<< "$copies"

# 2. The suppliers page reads as it did: its line changed after the answer was given.
stray="$(changed_run "$INST" | grep '/knowledge/garden/suppliers.md$' || true)"
[[ -z "$stray" ]] || fail "the suppliers page was changed on an answer about a line it no longer has"

# 3. The first item is applied with a result; the second is stale.
[[ "$(jq -r '.items.d1d1d1d1d1d1d1d1.apply' "$ledger")" == "done" ]] || fail "the first answer is not marked applied"
[[ "$(jq -r '.items.d1d1d1d1d1d1d1d1.result // ""' "$ledger")" != "" ]] || fail "the first answer has no result"
status="$(jq -r '.items.d2d2d2d2d2d2d2d2.status' "$ledger")"
[[ "$status" == "stale" ]] || fail "the second item is $status, not stale"

pass "the waiting answer applied and marked; the one whose line changed left alone and stale"
