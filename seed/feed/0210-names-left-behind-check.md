---
id: 0210
title: Refuse a branch that deletes or renames what the tree still names
date: 2026-12-12
tags: [validator, retirement]
touches_invariant: true
files: [scripts/dangling-names.py, scripts/validate-exobrain.sh, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-dangling-names.sh]
---

## Problem

A retirement deletes files and leaves their names behind. A skill still says to run
the removed script, an open question still plans it, a test's cover list still names
it. A link check sees links, not mentions.

## Pattern

From the paths the branch's commits delete or rename, look for mentions in every
tracked text file:

- the path itself;
- each directory the branch empties;
- a removed skill's name, in backticks;
- a file name no other tracked file shares, in backticks.

Each line still naming one is a violation. A line that says the thing is gone (removed,
retired, renamed, replaced, no longer, …) passes, which is how a page records a
removal on purpose. Workspaces, `_raw/`, timelines, history files and the adopted
feed are not read; tests are, since a fixture that names a real path goes stale with
it.

## Adapt notes

The check runs only when the branch deletes or renames something, so its cost lands
on retirements. Keep the "says it is gone" vocabulary short: each word added is a way
to wave a stale mention through.
