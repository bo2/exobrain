---
id: 0241
title: An A/B run states its size first and stops above a cap
date: 2026-12-14
tags: [ab, cost]
touches_invariant: false
files: [skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-ab/tests/unit/test-exobrain-ab.sh]
---

## Problem

A wide tasks file or a high N quietly turns an A/B into hundreds of agent sessions.
The size was only visible once spending had started.

## Pattern

Before the review and the build, the run prints `Size: <tasks × 2 arms × N> sessions`.
Above `MAX_SESSIONS` (default 600) it stops with nothing spent and says how to narrow
the run, or to raise the cap to the printed size.
