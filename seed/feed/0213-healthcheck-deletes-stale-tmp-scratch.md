---
id: 0213
title: The healthcheck deletes tmp/ scratch left untouched past its window
date: 2026-12-12
tags: [healthcheck, scratch, security]
touches_invariant: false
optional: true
files: [scripts/exobrain-healthcheck.sh, skills/exobrain-tests/unit/run.sh, skills/exobrain-tests/unit/test-scratch-retention.sh, AGENTS.md, knowledge/exobrain/security.md, knowledge/exobrain/entities.md, knowledge/exobrain/machinery.md]
---

## Problem

The healthcheck named stale scratch at every session start, and the list kept
growing: nobody acts on an advisory that never changes. A working copy in `tmp/`, such
as a dump or an export, stays as exposed as the machine it sits on. For people who
would rather the healthcheck stayed strictly read-only, this card is optional.

## Pattern

A `tmp/` entry with no file touched inside `EXOBRAIN_SCRATCH_DAYS` is deleted and
named, with its age and size. `EXOBRAIN_SCRATCH_PRUNE=0`, or a window that is not a
whole number of days ≥ 1, keeps it and names it instead. A symlink is never
followed. A stale `_cache/` belongs to its domain or workspace and is only named.
Deleting is the healthcheck's one write.

The unit runner exports `EXOBRAIN_SCRATCH_PRUNE=0`: a harness that runs the real
healthcheck from a worktree resolves the main checkout, and must never delete its
scratch. The retention harness unsets it to prune its own fixtures.

## Adapt notes

Update every place that calls the healthcheck read-only (the root spec's line, the
machinery doc's rows). Use BSD `stat -f %m` or GNU `stat -c %Y`, whichever the
machine has: a GNU-only host otherwise misreads every mtime.
