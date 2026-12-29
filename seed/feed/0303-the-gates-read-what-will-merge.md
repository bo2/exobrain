---
id: 0303
title: Have the land judge the branch as it will merge
date: 2026-12-29
tags: [land, gates]
touches_invariant: false
files: [scripts/land.sh, scripts/domain-conflicts.py, skills/exobrain-land/SKILL.md, knowledge/exobrain/landing.md, skills/exobrain-tests/unit/test-land.sh, skills/exobrain-tests/unit/test-domain-conflicts.sh]
---

## Problem

The land checked a branch as it stood when it forked. Two changes that contradict each other without a
text conflict could both land, and after a refused merge the land merged the default branch in, marked the
new head as passed and merged it, though no gate had read it.

## Pattern

- The land merges the default branch into the branch before the first gate, with hooks off. The
  verification gate looks again after that merge, since a spec both sides changed is not the one a run tested.
- Before the push, and again before the merge, it fetches. If the default branch has moved, the land runs
  again from the top, at most three times, then stops and asks for a re-run.
- A merge refused with the branch up to date is retried once.
- A land resumed after its pull request merged skips the sync.
- The conflict read is kept by the knowledge folder's tree at the merge base and at HEAD, so a default
  branch that moved elsewhere costs no second read.

## Adapt notes

A busy default branch makes lands longer: each move repeats the gates, the authoring review included. Keep
the lock across passes, and clear what the previous pass collected for the pull request's gates table.
