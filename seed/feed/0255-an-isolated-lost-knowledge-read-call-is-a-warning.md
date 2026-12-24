---
id: 0255
title: Report an isolated lost knowledge-read call as a warning, and record why a call was discarded
date: 2026-12-24
tags: [knowledge-reads, jobs]
touches_invariant: false
files: [scripts/knowledge-reads.py, scripts/knowledge-reads-job.py, skills/exobrain-tests/unit/test-knowledge-reads.sh, skills/exobrain-tests/unit/test-knowledge-reads-job.sh]
---

## Problem

One lost call in a routine read made the scheduled job report a failure, though the lost
job is read again in a later run. A call discarded for reading outside its copy left only
the path behind, which was not enough to tell why it happened.

## Pattern

- The reader's outbox says how many calls were answered and which jobs were lost on
  consecutive reads. The reader's exit code is unchanged.
- The job weighs a loss by the outbox. It is a failure when a job's loss is repeated,
  when no call was answered, when the gauge stopped the run too, or when the outbox does
  not say. Otherwise the line opens with `attention — `, names the loss, and the exit
  is 0.
- For a discarded call, `run.json` and the transcript's stub hold the session id passed,
  the one the CLI reported, the spill directory, and each outside path with its tool and
  whether a result came back. Nothing the call read is kept.

## Adapt notes

The isolation rule is unchanged: such a call is still discarded and counted lost. Whatever
alerts on the job's exit code now stays quiet on a single loss; a channel that should
still show it reads the line's `attention — ` opening.
