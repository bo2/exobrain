---
id: 0266
title: Read git's own diff in every gate, whatever the git config names
date: 2026-12-25
tags: [validator, mounts, authoring-review, security]
touches_invariant: true
files: [scripts/mount-isolation.py, scripts/validate-exobrain.sh, scripts/authoring-review.sh, scripts/knowledge-reads.py, skills/exobrain-tests/unit/test-mounts.sh, skills/exobrain-tests/unit/test-cross-refs.sh, skills/exobrain-tests/unit/test-authoring-review.sh]
---

## Problem

A git config can name an external diff tool or a filter that rewrites files before they are
compared. `git diff` then prints that tool's view, which has no added lines in git's form.
Gates that read added lines found none: a forbidden term added to an existing page passed
the isolation gate, the validator's checks on added lines passed, and the review read the
tool's output in place of the change.

## Pattern

Every diff a script parses is asked for with `--no-color --no-ext-diff --no-textconv`. In
the isolation gate a diff that fails stops the gate, where it used to read as no change.

## Adapt notes

Extends the validation contract and drops no check. Search your own scripts for `git diff`
whose output is parsed; listing names only (`--name-only`) is not affected.
