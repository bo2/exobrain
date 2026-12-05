---
id: 0180
title: A failed agent session is an error, never graded
date: 2026-12-05
tags: [ab, tests, scripts]
touches_invariant: false
files: [skills/exobrain-ab/scripts/run_one.sh, skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-tests/behavior/run.sh, skills/exobrain-tests/behavior/lib/report.sh, skills/exobrain-tests/SKILL.md, knowledge/harness-engineering/behavioral-testing.md, skills/exobrain-tests/unit/test-exobrain-ab.sh, skills/exobrain-tests/unit/test-behavior-runner.sh]
---

## Problem

A headless agent that hits a spend limit, a login prompt, or an API error
prints the error on stdout and exits nonzero. The A/B runner treated any
non-empty stdout as an answer, so the error was graded: `other` on a positive
task, `correct` on a negative one — a run of failures read as a clean result.
The behavior runner handed a failed session to the case's check and judge,
which read the absence of an action as the agent declining it; a failing
`setup.sh` was logged and the run went on against an unseeded instance. Neither
said the run proved nothing.

## Pattern

A failed session is a third state, never a verdict.

- **A/B:** a session that exits nonzero or prints nothing is retried; running
  out of turns is the agent's own behavior and is graded. A session failing
  every attempt writes an abort marker in the run's sandbox root: every later
  session exits at once and the runner exits 1 with no summary, naming the
  error. The stdout and stderr of every run graded `other` or `FAILED` are kept
  beside the CSVs, since nothing else says why no pattern matched.
- **Behavior:** a run whose `setup.sh` fails or whose agent exits nonzero (a
  timeout included) is ERROR, seen by neither check nor judge. A case below
  threshold with no run graded a failure reports ERROR, not FAIL. When every
  run of a case fails other than by timing out, the cause is the account or the
  model and the next case would meet it too: that agent's remaining cases are
  skipped and the run exits 2.

Unit tests drive both runners with fake agents that fail, fail once, time out,
and run out of turns. The behavioral-testing doctrine states ERROR as neither
FAIL nor PASS.

## Adapt notes

Match the out-of-turns case to the agent CLI's own message, and keep a
legitimate no-tool answer (empty stub log, real stdout, exit 0) graded, or the
negative tasks lose their signal. A check that guarded on the engine exit
itself keeps working: it only ever sees a successful session.
