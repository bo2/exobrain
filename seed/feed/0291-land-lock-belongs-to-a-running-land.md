---
id: 0291
title: Keep the land lock for as long as its land runs
date: 2026-12-28
tags: [land, concurrency]
touches_invariant: false
files: [scripts/land.sh, skills/exobrain-tests/unit/test-land.sh]
---

## Problem

A land waiting for another took its lock once the lock was 30 minutes old, though a land with a long
knowledge read can run past that. Two lands then worked on the main checkout at once, and the first to
end removed the other's lock.

## Pattern

- A lock is stale when the process its owner file names is gone, or is no land. Age decides only for a
  lock with no readable owner.
- A stale lock is moved aside and compared before it is dropped, so two waiters cannot both take it.
- A land removes a lock only when it owns it.

## Adapt notes

`EXOBRAIN_LAND_LOCK_WAIT_SECONDS` sets how long a land waits (600 by default).
