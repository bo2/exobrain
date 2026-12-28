---
id: 0300
title: Declare the model that judges behavior cases
date: 2026-12-28
tags: [tests, models]
touches_invariant: false
files: [models.json, models.schema.json, scripts/models.sh, skills/exobrain-tests/behavior/lib/judge.sh, skills/exobrain-tests/behavior/lib/invoke.sh, knowledge/exobrain/machinery.md]
---

## Problem

The model that judges behavior cases was pinned in the judge's script, outside the file that declares every
other model. A comment there called the build runs cut off from the network, which they are not.

## Pattern

- `models.json` takes an optional `judge` entry, read through `scripts/models.sh judge claude`. Without one
  the production model judges.
- The comment says what holds the build back: its deny rules.

## Adapt notes

Add `"judge"` with the full model id in use today to keep verdicts comparable; a changed judge changes them.
