#!/usr/bin/env bash
# check-mode-reached — a "does the domain still hold" request, with no new input, is
# routed to the exobrain-knowledge skill's check mode, not curate or update.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
grep -q "skills/exobrain-knowledge/check\.md" "$TRANSCRIPT" || fail "the check mode's procedure was not named"
pass "routed to skills/exobrain-knowledge/check.md"
