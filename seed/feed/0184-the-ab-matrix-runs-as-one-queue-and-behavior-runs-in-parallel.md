---
id: 0184
title: The A/B matrix runs as one queue, and a behavior case's runs in parallel
date: 2026-12-05
tags: [ab, tests, scripts]
touches_invariant: false
files: [skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/scripts/run_cell.sh, skills/exobrain-ab/scripts/run_one.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-tests/behavior/run.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-tests/unit/test-exobrain-ab.sh, skills/exobrain-tests/unit/test-behavior-runner.sh]
---

## Problem

The A/B harness ran its matrix cell by cell — one task and arm at a time, its N
runs in parallel — so every cell waited on its slowest run while the other
slots idled, and a matrix of a dozen cells took a dozen slow tails. The
behavior runner ran every run of every case strictly one after another. Both
made a production-model run slow enough that people skipped it.

## Pattern

The A/B harness puts every (task × arm × run) into one queue and runs it with a
fixed concurrency cap — 4 by default, the `parallel` argument changes it. A
small per-job script sets the task and arm's environment and runs the existing
single-run grader, so the grader's interface is unchanged; each run appends one
short line to its cell's CSV, which concurrent appends never interleave. A
filter that matches no task is refused instead of printing an empty summary.

The behavior runner takes `--parallel <n>` (default 4): a case's runs go `n` at
a time, each writing its verdict to its own result file, and the case is
tallied from those files after the batch. A unit test runs each harness against
a fake agent and asserts every run was counted.

## Adapt notes

Keep the cap conservative and configurable; concurrent headless sessions share
one account's rate limits. Anything a run kept in a shell variable (pass and
error counts) has to move to a per-run file once runs execute in background
subshells.
