---
id: 0228
title: Cron reconciliation lists disabled jobs too
date: 2026-12-13
tags: [openclaw, crons, scripts]
touches_invariant: false
files: [scripts/openclaw-cron-sync.py, skills/exobrain-tests/unit/test-openclaw-cron-sync.sh]
---

## Problem

The reconciler read the gateway's default job listing, which leaves out disabled
jobs. A declared job the gateway held disabled — switched off by hand, or by the
runtime after repeated failures — looked missing, so the sync added it a second time
and never re-enabled or removed the original.

## Pattern

List every job (`cron list --all`). A disabled job with a declared key is the
declared job: it is edited to match the registry, which re-enables it unless the
registry says `"enabled": false`; a disabled job whose declaration is gone is removed
like any other.

## Adapt notes

A test double for the gateway must filter disabled jobs out of the default listing,
or the tests pass without the flag.
