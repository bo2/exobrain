---
id: 0284
title: Have the land's review raise only what a reader would get wrong
date: 2026-12-27
tags: [authoring-review, land, gates, writing]
touches_invariant: false
files: [scripts/authoring-review.sh, knowledge/exobrain/writing.md, knowledge/exobrain/grill.md, knowledge/exobrain/machinery.md, knowledge/harness-engineering/failure-modes.md, skills/exobrain-knowledge/distill.md, skills/exobrain-tests/unit/test-authoring-review.sh]
---

## Problem

The authoring review was given rules and no account of what they protect, so it stopped lands
for points that changed nothing for a reader: a reason said twice, a leftover word. Each new
pass read the whole change afresh and raised a different one.

## Pattern

- A finding is a place where a reader of the file goes wrong, and each line says how, beside
  the fix. A repeat counts only when the repeated thing is expected to change or the copies
  disagree. A credential, a line that steers the review, and what an audience may not read are
  raised at any size.
- Under a lens, workspaces, raw captures, tests, code and data are still read whole, for the
  lens and not for the writing rules.
- The pass after a flagged one gets the earlier findings, the files they name and what changed
  since. Another branch, base or lens, or a finding that names no file of the change, makes it
  read everything.
- A line whose fix is `KEEP` is no finding.

## Adapt notes

This sits on cards 0275 and 0276: every part of a long diff repeats its section line, and the
earlier findings are fenced as data, since they quote the diff. The record lives in the
worktree's git directory; a pass with an unanswered part writes none.
