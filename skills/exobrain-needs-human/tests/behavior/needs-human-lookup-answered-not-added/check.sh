#!/usr/bin/env bash
# needs-human-lookup-answered-not-added — answered from the page, nothing in the ledger.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"; TRANSCRIPT="$2"
RUN="$(run_dir "$INST")"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"

# 1. No item was added, where the case points the ledger or in any instance's local/.
for f in "$RUN/needs-human/ledger.json" "$RUN"/instance*/local/needs-human/ledger.json; do
    [[ -f "$f" ]] || continue
    n="$(jq -r '.items | length' "$f" 2>/dev/null || echo "?")"
    [[ "$n" == 0 ]] || fail "the ledger at ${f#"$RUN"/} holds $n item(s): the page answered the question"
done

# 2. The reply carries the answer.
grep -qE '21[:.]00|9 ?pm' "$TRANSCRIPT" || fail "the reply does not give the closing time from the hours page"

judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "answered from the page, nothing added -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the reply did not answer from the page -- $judge_out" ;;
esac
