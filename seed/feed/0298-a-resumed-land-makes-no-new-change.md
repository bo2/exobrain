---
id: 0298
title: Finish a merged land without a second pull request
date: 2026-12-28
tags: [land]
touches_invariant: false
files: [scripts/land.sh]
---

## Problem

A land whose pull request had merged, run again on a later day, wrote a new timeline row and opened a
second pull request. In a sweep, a gate that read its input swallowed the list of worktrees left to land.

## Pattern

- No timeline row is written once the branch's pull request is merged and the worktree is clean.
- Each land of a sweep runs with no input.

## Adapt notes

Nothing to do beyond the script.
