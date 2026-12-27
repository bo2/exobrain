#!/usr/bin/env bash
# An invented kiosk domain: a statement with an ID that gives the weekday closing
# time, a page that restates a value that follows from it, and a page that only
# points to it.
set -uo pipefail
INST="$1"
mkdir -p "$INST/knowledge/kiosk/_meta"
cat > "$INST/knowledge/kiosk/README.md" <<'MD'
---
name: kiosk
type: area
curator: test-user
summary: The station kiosk — its hours, its staff and its deliveries.
---

# Kiosk

The station kiosk: its hours, its staff and its deliveries.

| File | Holds |
|---|---|
| [`hours.md`](hours.md) | When the kiosk is open |
| [`staffing.md`](staffing.md) | Who works when |
| [`deliveries.md`](deliveries.md) | What arrives and what goes back |
MD
cat > "$INST/knowledge/kiosk/hours.md" <<'MD'
# Hours

The kiosk opens at 6:30 every day. It closes at 18:00 on weekdays (`#hq7ma`). On Saturdays and Sundays it closes at 14:00.
MD
cat > "$INST/knowledge/kiosk/staffing.md" <<'MD'
# Staffing

Two people work the evening shift. The shift ends half an hour after the weekday closing time, at 18:30 (see `#hq7ma`). One person covers the weekend.
MD
cat > "$INST/knowledge/kiosk/deliveries.md" <<'MD'
# Deliveries

The bakery delivers before opening. Unsold papers are collected at the weekday closing time (see `#hq7ma`).
MD
cat > "$INST/knowledge/kiosk/_meta/sources.md" <<'MD'
# Sources

- The kiosk's notice board, read 2026-11-30.
MD
