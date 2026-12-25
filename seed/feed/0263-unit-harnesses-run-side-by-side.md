---
id: 0263
title: Run the unit harnesses side by side
date: 2026-12-25
tags: [tests]
touches_invariant: false
files: [skills/exobrain-tests/unit/run.sh, skills/exobrain-tests/unit/test-unit-runner.sh, skills/exobrain-tests/unit/test-land.sh, skills/exobrain-tests/unit/test-mounts.sh, skills/exobrain-tests/unit/test-knowledge-reads.sh, skills/exobrain-tests/unit/test-connect-agent.sh, skills/exobrain-tests/SKILL.md]
---

## Problem

The unit runner started one harness at a time, so the whole suite took minutes and every
land of a widely used script waited for it, although each harness works in temp dirs of its
own and most of its time goes on starting processes.

## Pattern

A pool of harnesses, half the cores and at most eight, each writing its output and exit code
to files. The runner prints them in discovery order, each one whole, so the output reads as
it did. A harness that ends without an exit code counts as failed. `--jobs 1` runs them one
at a time, to tell a real failure from interference.

One long harness then sets the length of the whole suite, so a harness can name a number of
parts on a `# shards:` line. The runner starts that many copies, each told which part it is,
and each runs every n-th test: together they run each test once and count as one harness.

## Adapt notes

The pool is `xargs -P`, which macOS and Linux both have; bash 3.2 has no `wait -n`. A
harness of your own that writes to a fixed path or port has to stop doing so first.
