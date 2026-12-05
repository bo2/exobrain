---
id: 0189
title: The session-start healthcheck prints the person's clock
date: 2026-12-05
tags: [healthcheck, time, session-start]
touches_invariant: false
files: [scripts/exobrain-healthcheck.sh, skills/exobrain-tests/unit/test-healthcheck-clock.sh, skills/exobrain-tests/unit/run.sh, knowledge/exobrain/machinery.md]
---

## Problem

An agent's context carries today's date but not the time of day or the person's
time zone. Asked "what time is that for me?" or handed a UTC timestamp from a
tool, it guesses the zone, runs `date -u` and reports UTC, or calls a late-evening
event "tomorrow" because UTC has already rolled over.

## Pattern

The session-start healthcheck prints one line first, on every run — early exits
included — with the machine's local date, time, and zone abbreviation, its UTC
offset (keeping a half-hour's minutes), and the UTC time beside it:

```
Local time: Sun 6 Dec 2026 01:16 IST, UTC+5:30 (Sat 5 Dec 19:46 UTC)
```

The machine's zone stands in for the person's; the agent reads both from this
line instead of probing the clock. A unit harness pins `TZ` to zones without
daylight saving time (whole-hour, half-hour, negative, zero) and checks the
shape, the offset, the gap between the two times, and the line on an early exit.

## Adapt notes

Print it before any early exit, or a not-yet-connected checkout loses it. The
line pairs with a reply rule for dates and times (local first, UTC in brackets);
it is useful on its own, but the rule is what makes agents use it.
