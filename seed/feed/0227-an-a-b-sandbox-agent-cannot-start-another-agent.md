---
id: 0227
title: An A/B sandbox agent cannot start another agent, and the run names its account
date: 2026-12-13
tags: [exobrain-ab, containment, tests]
touches_invariant: false
files: [skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/scripts/run_one.sh, skills/exobrain-ab/scripts/stubs/claude, skills/exobrain-ab/scripts/stubs/codex, skills/exobrain-ab/SKILL.md, skills/exobrain-ab/tests/unit/test-exobrain-ab.sh]
---

## Problem

An A/B sandbox agent runs with bypassed permissions on the machine's real PATH. The
agent CLIs themselves were not shadowed, so an agent under test could start a nested
agent run — unbounded spend, and work done outside the sandbox. Runs also inherit
the starting session's environment, so a matrix could bill an account nobody
intended, and an output-mode grade could not be audited once the run's stdout was
gone.

## Pattern

- **The agent CLIs are stubs too.** `claude` and `codex` ship as symlinks to the
  containment stub: a nested call is logged and starts nothing.
- **The harness calls the real binary by path.** `run.sh` resolves it before the
  stubs join PATH and exports it; `run_one.sh` uses that path.
- **The account is printed first.** A Claude run prints the account and config
  directory before any agent time is spent.
- **`KEEP_OUTPUT=1`** keeps each run's stdout beside its CSV.

## Adapt notes

A fake agent in a test harness must answer the account query (`auth status`) without
counting it as a session. Add a stub symlink for every other agent CLI installed on
the machine.
