---
id: 0244
title: The audit lists what no check refuses, settles by kind, and measures what loads
date: 2026-12-14
tags: [audit, skills]
touches_invariant: false
files: [skills/exobrain-audit/SKILL.md, skills/exobrain-audit/scripts/backlog.py, skills/exobrain-audit/scripts/mechanical.sh, skills/exobrain-audit/scripts/session-evidence.py, skills/exobrain-audit/briefs/reader.md, skills/exobrain-audit/briefs/fixer.md, skills/exobrain-audit/earning.md, knowledge/exobrain/machinery.md]
---

## Problem

The repository audit read the tree, but:

- it had no list of what stands there that no check refuses;
- every finding went back to the owner, including ones it could have settled itself;
- nothing measured whether what every session loads earns its place.

## Pattern

- **A backlog.** The mechanical pass gains `backlog.py`: paths that resolve nowhere, stale `§` references, binaries, unregistered harnesses. These are reading candidates, not violations.
- **Two briefs.** Reader and fixer briefs settle findings by kind. The audit applies answers that have arrived since the last audit, settles what the facts settle, and turns what repeats into checks. Only what turns on weight goes to the owner, one question at a time, through the needs-human ledger when the instance has one.
- **A second mode.** `earning.md` uses `session-evidence.py`, which reads this machine's session transcripts (counts only, never their text) to weigh each loaded surface against how often sessions need it.

## Adapt notes

`session-evidence.py` knows Claude Code's transcript layout. Add another agent's
layout as a class beside it.
