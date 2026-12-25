---
id: 0268
title: Land only the commit the gates read, and keep what came after it
date: 2026-12-25
tags: [land, worktrees]
touches_invariant: false
files: [scripts/land.sh, skills/exobrain-tests/unit/test-land.sh, knowledge/exobrain/landing.md]
---

## Problem

Two ways a land lost or published unfinished work. A foreground land stopped by a finding
left its claim on the worktree, and the next sweep committed whatever was there, half-done
fixes included, and merged it. And a land that succeeded removed its worktree by force, with
any edit made while it ran; a commit made in that time was pushed though no gate had read it.

## Pattern

- The sweep leaves a dirty worktree alone, claimed or not, and a foreground land's claim
  waits out the same quiet period as unclaimed work, since its session is still there.
- The land notes the commit its gates read and stops before the push if the branch has
  moved on.
- A worktree that changed while its land ran is kept, and the land says so.

## Adapt notes

A background land's claim is retried at once, as before. A claim written by an earlier
version carries no mark and counts as a background one.
