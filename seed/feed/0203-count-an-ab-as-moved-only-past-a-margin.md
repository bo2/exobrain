---
id: 0203
title: Count an A/B as moved only past a margin, with no task regressing
date: 2026-12-05
tags: [ab, behavior-tests, harness]
touches_invariant: false
files: [skills/exobrain-ab/SKILL.md, skills/exobrain-ab/scripts/run.sh, skills/exobrain-tests/unit/test-exobrain-ab.sh, skills/exobrain-persist/SKILL.md]
---

## Problem

An A/B summary showed per-task counts and left the reading to the author, who
would take a one-run lead at N=6 — run-to-run variation — as proof a change moves
behavior, and could miss a negative task that got worse.

## Pattern

A change counts as **moved** only when a positive task gains at least
max(2, ⌈N/3⌉) runs over control and no task, negatives included, got worse. The
runner's summary ends with one verdict line applying that rule — moved (naming the
tasks and the margin), regressed (naming the tasks that got worse), or not moved.
The A/B stays advisory: the verdict informs the author; no gate reads it.

## Adapt notes

Treat the margin as a floor; small N still needs an A/A noise-floor run before a
narrow margin is trusted.
