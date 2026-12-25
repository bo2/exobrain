---
id: 0270
title: Remove the knowledge reader's unattended mode and the state it kept
date: 2026-12-25
tags: [knowledge-reads, simplification]
touches_invariant: false
files: [scripts/knowledge-reads.py, skills/exobrain-tests/unit/test-knowledge-reads.sh, knowledge/exobrain/knowledge-reads.md, knowledge/exobrain/scopes.md]
---

## Problem

Card 0259 removed the scheduled job that ran `knowledge-reads.py run --routine`. The mode
stayed: a marker for the change read, a weekly gap read, a 30-day cycle, a lock, items carried
between runs and jobs given up after three losses. Only its own tests called it.

## Pattern

- `--routine`, `--state`, the state file, its lock and exit code 5 are gone, with their tests.
- A read is of a change (`--since`) or of the domains as they stand, and keeps nothing
  between runs. The land's conflict gate and a read run by hand work as before.
- `outbox.json` drops the fields only that mode filled: `repeated`, `cycle`, and the counts
  `overtaken`, `given_up` and `carried`.

## Adapt notes

- An instance that schedules `--routine` itself keeps its copy of the script, or schedules
  `run --since <commit>` and keeps the commit on its side.
- `local/knowledge-reads/` is untracked state on each machine. Look for `pending` items in
  its `state.json` before deleting it by hand.
