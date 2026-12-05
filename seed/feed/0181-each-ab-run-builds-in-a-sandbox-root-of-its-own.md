---
id: 0181
title: Each A/B run builds its templates in a sandbox root of its own
date: 2026-12-05
tags: [ab, scripts, tests]
touches_invariant: false
files: [skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-tests/unit/test-exobrain-ab.sh]
---

## Problem

`exobrain-ab` builds its control and treatment templates under one fixed
directory. Two runs on the same machine — two changes tested side by side, or
a dev pass started while a holdout pass is still going — rebuild each other's
templates mid-matrix. A session copies its arm's template as it starts, so a
session of one run can execute against the other run's change, and nothing in
the summary shows it.

## Pattern

Each run gets a sandbox root of its own by default: a `<stamp>-<pid>`
directory under the same gitignored in-repo location, removed when the run
exits — kept only when the run was a build-only inspection. An explicitly set
sandbox root is the opt-in to share or keep one. A unit test runs two
build-only passes and asserts distinct roots, and a full run leaves none
behind.

## Adapt notes

Keep the per-run root inside the repository's scratch area, not a system temp
directory, so scratch retention and gitignore rules cover it. Anything else a
run writes into its sandbox root (abort markers, per-session copies) becomes
per-run with it.
