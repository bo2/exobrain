---
id: 0256
title: Test that the path gate reaches non-ASCII filenames and reports a missing helper
date: 2026-12-24
tags: [tests, validator]
touches_invariant: false
files: [skills/exobrain-tests/unit/test-portable-paths.sh]
---

## Problem

Two ways the diff-scoped checks can pass without checking anything had no test: git
quotes a non-ASCII path unless told otherwise, and the quoted form names no file; and
without the changed-paths helper there are no paths to check.

## Pattern

Two cases in the machine-path harness: a file with a non-ASCII name is checked and named
verbatim, and a missing `scripts/changed-paths.sh` is itself a violation.

## Adapt notes

Test-only. If either case fails in an instance, the fix is in how its validator lists the
changed paths.
