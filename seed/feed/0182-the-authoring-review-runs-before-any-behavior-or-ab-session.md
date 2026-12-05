---
id: 0182
title: The authoring review runs before any behavior or A/B session
date: 2026-12-05
tags: [ab, tests, authoring, scripts]
touches_invariant: false
files: [scripts/authoring-review.sh, skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-tests/behavior/run.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-tests/unit/test-authoring-review.sh, skills/exobrain-tests/unit/test-exobrain-ab.sh, skills/exobrain-tests/unit/test-behavior-runner.sh, knowledge/exobrain/machinery.md]
---

## Problem

The authoring review ran only at the land, after the behavior runs and A/B runs
that verified a spec change. When it then asked for a trim, the spec that
landed was no longer the spec that was tested: either the runs were repeated —
paying for every agent session twice — or the change landed on evidence about
a different text.

## Pattern

Both harnesses run the authoring review first, on exactly what the run would
test, and stop on findings before spending a session:

- The behavior runner reviews the branch — with `--working-tree` when it
  snapshots the working tree — and exits 2 on findings.
- The A/B runner reviews the change's diff file and exits 1 on findings,
  before any sandbox is built.

The review gains the two modes this needs: `--working-tree` adds uncommitted
and untracked changes to the branch's commits, and `--diff <file>` reviews a
unified diff as given, as prose only (the proof gate reads the branch, not the
diff). Smoke, build-only, and A/A runs skip the review. The review's existing
escape hatch and its degrade-open behavior without an agent CLI apply
unchanged. Unit tests stub the review in each harness and pin both modes.

## Adapt notes

A harness that records what it tested (a tree, blob hashes) gains most: a
trim after the run voids the record. Keep the review's exit code as the only
signal — any nonzero exit stops the run, including a deterministic gate's.
