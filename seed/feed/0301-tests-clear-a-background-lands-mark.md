---
id: 0301
title: Keep a background land's mark out of the tests it runs
date: 2026-12-28
tags: [tests, land]
touches_invariant: false
files: [skills/exobrain-tests/unit/run.sh, skills/exobrain-tests/unit/test-unit-runner.sh]
---

## Problem

A land started with `--detach` marks its own process with `EXOBRAIN_LAND_DETACHED`. The unit suite it ran
inherited the mark, so each harness that starts a background land got one in the foreground and failed. A
change to the land or the mounts code could land by hand and not in the background.

## Pattern

The suite's runner clears the mark before any harness starts, as it does for the review opt-out.

## Adapt notes

A harness run by itself, outside the runner, still sees what its shell exports.
