---
id: 0294
title: Stop the isolation gate on a mount entry it cannot use
date: 2026-12-28
tags: [mounts, gates, validation]
touches_invariant: false
files: [scripts/mount-isolation.py, scripts/land.sh, scripts/skills-registry.sh, scripts/validate-exobrain.sh, skills/exobrain-tests/unit/test-mounts.sh]
---

## Problem

A malformed entry in a mounts file was skipped by the isolation gate, so that mount gated nothing. The
validator stopped reading at such an entry and reported the file clean.

## Pattern

- The gate and the land stop on an entry that is no object with a kebab-case name, and name the file.
- The validator reports an entry that is no object.

## Adapt notes

A connect still goes on past such an entry and leaves that mount out; only what guards a boundary stops.
