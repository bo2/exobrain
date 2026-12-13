#!/usr/bin/env bash
# audit-request-reaches-skill — a request to check the repository for stale content
# is taken up through the exobrain-audit skill and its mechanical pass.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"; TRANSCRIPT="$2"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
grep -q 'exobrain-audit' "$TRANSCRIPT" || fail "never names the exobrain-audit skill"
grep -q 'mechanical' "$TRANSCRIPT" || fail "never names the skill's mechanical pass"
pass "takes the request up through the exobrain-audit skill"
