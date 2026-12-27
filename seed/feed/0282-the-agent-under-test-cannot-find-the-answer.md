---
id: 0282
title: Keep the cases, their names and the expected answers from the agent under test
date: 2026-12-27
tags: [behavior-tests, ab, harness]
touches_invariant: false
files: [AGENTS.md, skills/exobrain-tests/behavior/run.sh, skills/exobrain-tests/behavior/lib/provision.sh, skills/exobrain-tests/behavior/lib/invoke.sh, skills/exobrain-tests/behavior/lib/check-helpers.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-tests/unit/test-behavior-runner.sh, skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/scripts/run_one.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-ab/tests/unit/test-exobrain-ab.sh]
---

## Problem

The behavior suite and the A/B runner test an agent in a copy of the repository, and the
copy held the tests: descriptions, rubrics, checks, grading patterns. An agent could read the
answer it was graded against. Without them, the copy's folder still carried the case's name,
which can state what the case expects, and the environment carried the path to the rubric,
the A/B arm and the grading patterns.

## Pattern

- Both runners remove every behavior case, A/B task file and record of past runs from the
  copy, before its first commit, so its git history does not hold them either. Cases, checks
  and rubrics are read from the checkout.
- The agent works under a random directory name. The run's results, setup log and transcript
  stay in a directory it is not given; `--keep` links the copy from there.
- Nothing exported to the agent names the case, the arm or the expected answer, and the flag
  that skips the authoring review is dropped before the first session.
- A check learns which agent ran from `AGENT_UNDER_TEST`, not from the path.

## Adapt notes

- Run every case again after adopting: one that passed because its folder named the rule
  starts to fail, and the rule it covers is what needs the work.
  Here that was the file-name convention: asked for an uppercase name, the agent kept it.
  The convention in `AGENTS.md` now covers a request that names a file otherwise.
- A check or an `env.sh` that reads the agent or the case from the run directory's path
  needs changing. `CASE_DIR` is set in `env.sh` but not exported: a fake that needs it gets
  its own variable.
- Add to `strip_answers`, and to the A/B runner's same `find`, any other place the instance
  keeps cases or task files.
