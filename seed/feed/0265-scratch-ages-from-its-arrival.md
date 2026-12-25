---
id: 0265
title: Age scratch from when it arrived, not from the dates it carries
date: 2026-12-25
tags: [healthcheck, scratch]
touches_invariant: false
files: [scripts/exobrain-healthcheck.sh, skills/exobrain-tests/unit/test-scratch-retention.sh]
---

## Problem

The session-start cleanup deletes `tmp/` entries with no file modified in the last month. A
copy that keeps its dates or an unpacked archive arrives with old ones, so work put there
today could be deleted at the next session start.

## Pattern

A file's age counts from the later of its modification and change times. The change time is
set when the file is created here and cannot be carried over by a copy.

## Adapt notes

A test cannot set a change time, so the harness puts a `stat` of its own first on `PATH`.
