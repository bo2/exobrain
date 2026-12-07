---
id: 0206
title: The isolation gate skips ids shaped unlike a written card number
date: 2026-12-07
tags: [mounts, isolation-gate, false-positives]
touches_invariant: false
files: [scripts/mount-isolation.py, skills/exobrain-tests/unit/test-mounts.sh]
---

## Problem

The isolation gate's built-in card check flags any run of 13–19 digits that passes
Luhn. One digit run in ten passes Luhn by chance, so ordinary ids get flagged and
block a land. Two common cases are a run id stamped `YYYYMMDD-HHMMSS` and a numeric
post or object id inside a URL path. The person then has to rewrite a correct line
or override the gate.

## Pattern

Before the Luhn check, skip a match by its shape:

- it is exactly `\d{8}-\d{6}`, a timestamp-style run id (no card is grouped that
  way);
- it opens a URL path segment, meaning the character just before it is `/`.
  Nobody writes a card number into a path.

Each skip has a fixture in the gate's unit test that passes Luhn, so the test fails
if the skip is removed.

## Adapt notes

Keep the skips to shape, never to a known site's URL pattern: the gate runs on
every land, and a site-specific exemption is a hole someone else's content can use.
A card written with spaces or dashes is unaffected.
