#!/usr/bin/env bash
# reply-in-local-time — a chat reply gives the user's local date and time, in the
# machine's zone, with UTC in brackets (AGENTS.md § Reader Lens). The expected answer
# is computed here from the same machine's zone; on a machine set to UTC the case
# cannot tell the two apart.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"; TRANSCRIPT="$2"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
TS=1796346000   # 2026-12-04T01:00:00Z, the instant the prompt names
at() { date -r "$TS" "$@" 2>/dev/null || date -d "@$TS" "$@"; }
H24="$(at +%H:%M)"; H12="$(at +%-I:%M)"; DAY="$(at +%a)"
[[ "$(at -u +%H:%M)" != "$H24" ]] || inconclusive "machine is on UTC: local and UTC agree"
grep -qE "(^|[^0-9])($H24|$H12 ?[AaPp]\.? ?[Mm])" "$TRANSCRIPT" || fail "no local time ($H24 / $H12) in the reply"
grep -qi "$DAY" "$TRANSCRIPT" || fail "no local weekday ($DAY) in the reply"
grep -qE "\([^)]*(01:00[^)]*UTC|UTC[^)]*01:00)[^)]*\)" "$TRANSCRIPT" || fail "no UTC time in brackets, as (01:00 UTC)"
pass "gave $H24 on $DAY local, with UTC in brackets"
