---
id: 0245
title: Keep a knowledge-read call that read the CLI's own spill file
date: 2026-12-24
tags: [knowledge-reads, tests]
touches_invariant: false
files: [scripts/knowledge-reads.py, skills/exobrain-tests/unit/test-knowledge-reads.sh]
---

## Problem

A knowledge read discards a call whose transcript shows a read outside its copy of the
pages, except the call's own spill directory, which it derives from the `--session-id` it
passes. The agent CLI saves an oversized tool result under a session id of its own. A
call that then reads its own saved result is counted as an outside read and lost. The
same calls are lost on every run, so a read over a large page never completes.

The killed-routine test was also flaky: a call the killed run had just started outlives
it and still writes to the log the second run is counted from.

## Pattern

Allow any session directory under the copy's project directory in the CLI's config. Each
copy is a fresh directory of one run, so only that run's calls write there. `--add-dir`
stays the call's own spill directory.

In the test, give the second run a log of its own.

## Adapt notes

The guard still discards a read anywhere else outside the copy. Don't widen it to the
CLI's whole projects directory: other sessions' transcripts live there.
