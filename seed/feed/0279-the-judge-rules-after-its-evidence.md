---
id: 0279
title: Let the rubric judge give its evidence before its verdict
date: 2026-12-26
tags: [behavior-tests, judge]
touches_invariant: false
files: [skills/exobrain-tests/behavior/lib/judge.sh, skills/exobrain-tests/unit/test-judge.sh]
---

## Problem

The behavior suite's judge failed sound answers. Asked for its verdict first, it wrote FAIL
and then reasoned its way to PASS. It ran in plan mode, whose own instructions ask for a
plan file, and faulted the answer for lacking one. It also held answers to requirements the
criteria did not state.

## Pattern

- The judge writes its evidence for each criterion, then the verdict as the last line, and
  the last verdict line counts.
- It runs without plan mode. It has no tools, so there is nothing to confine.
- It is told to hold an answer to the criteria as written.

## Adapt notes

A case that failed now and then may have been the judge: run it again before changing the
spec it covers.
