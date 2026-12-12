---
id: 0207
title: A behavior run does not ask a new shared skill for the proof the run makes
date: 2026-12-12
tags: [tests, behavior, skills, authoring-review]
touches_invariant: false
files: [scripts/authoring-review.sh, skills/exobrain-tests/behavior/run.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-tests/unit/test-authoring-review.sh, skills/exobrain-tests/unit/test-behavior-runner.sh]
---

## Problem

The behavior suite opens with the authoring review, and the review's deterministic
gate blocks a newly declared shared skill that has no committed proof. A behavior run
of that skill's own case is how the proof is made, so the gate stopped the one run
that could clear it. `EXOBRAIN_SKIP_AUTHORING_REVIEW=1` skips only the model review,
never that gate.

## Pattern

Give the review a `--before-run` flag that leaves the new-shared-skill proof gate out,
and have the behavior runner always pass it. The land never passes it, so the gate
still holds where it matters: before the change reaches trunk.

## Adapt notes

The flag widens nothing at the land. If the instance's A/B runner also calls the
review first, it can take the same flag for the same reason.
