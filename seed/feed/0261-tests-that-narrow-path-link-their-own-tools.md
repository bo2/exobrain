---
id: 0261
title: Link the tools a test needs when it narrows PATH
date: 2026-12-25
tags: [tests]
touches_invariant: false
files: [skills/exobrain-tests/unit/test-authoring-review.sh, skills/exobrain-tests/unit/test-openclaw-cron-sync.sh]
---

## Problem

A test that proves a script works without some program cuts `PATH` down to the system
directories. On macOS the `git` and `python3` there are stubs that refuse to run until the
Xcode licence is accepted, so the test fails for a reason unrelated to what it checks.

## Pattern

Link the few tools the script does need from the caller's `PATH` into a directory of the
test's own, and put that directory ahead of the system ones. The program under question
stays absent and every other tool works.

## Adapt notes

Test-only.
