#!/usr/bin/env bash
# audit-mode-reached — a "does the domain still hold" request, with no new input, is
# routed to the exobrain-knowledge skill's audit mode, not curate or update.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
TRANSCRIPT="$2"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
grep -q "skills/exobrain-knowledge/audit\.md" "$TRANSCRIPT" || fail "the audit mode's procedure was not named"
pass "routed to skills/exobrain-knowledge/audit.md"
