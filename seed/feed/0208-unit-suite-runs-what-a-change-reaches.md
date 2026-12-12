---
id: 0208
title: The land runs the unit harnesses a change reaches, after the cheap gates
date: 2026-12-12
tags: [tests, unit, persist]
touches_invariant: false
files: [skills/exobrain-tests/unit/run.sh, scripts/persist.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-persist/SKILL.md, skills/exobrain-tests/unit/test-unit-runner.sh, skills/exobrain-tests/unit/test-persist.sh]
---

## Problem

A land that touched any machinery ran the whole unit suite, and ran it before the
validator and the authoring review. A typo the validator would catch in a second cost
a full suite run first, and a one-script change paid for every harness.

## Pattern

`run.sh --affected <base>` selects, from what the branch changes (commits and working
tree): each harness the change edits, each harness that names a changed file, and each
that imports a changed Python module. It runs every harness when it cannot tell: a
non-harness file in a harness directory changed (the runner, a shared helper), only
Markdown or workspaces changed, or no harness names the change. `--list --affected`
shows the selection without running it.

`persist.sh` runs the suite with `--affected`, last before the push, so every cheaper
gate has already passed.

## Adapt notes

Selection is by name: a script reached only through another script is not followed.
That is deliberate, since every script mentions others in its text. Harnesses that
copy or call what they test by name are what make it work.
