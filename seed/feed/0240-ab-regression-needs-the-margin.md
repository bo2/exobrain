---
id: 0240
title: Count an A/B task as regressed only when it got worse by the margin
date: 2026-12-14
tags: [ab, verdicts]
touches_invariant: false
files: [skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-ab/tests/unit/test-exobrain-ab.sh]
---

## Problem

An A/B task counted as moved only when it gained a margin (a third of N, at least 2
runs), but as regressed when it lost a single run. The same one-run wobble that is
called noise upward was a regression downward. Changes with real movement read as
regressions.

## Pattern

Use one margin in both directions. A task regresses when control beats treatment by at
least the margin. A smaller drop is noise and stays visible in the task's counts.

## Adapt notes

If the instance has a relocation verdict, apply the same margin to its "nothing got
worse" too.
