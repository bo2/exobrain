---
id: 0262
title: Stop a gate that cannot read the change instead of passing it as empty
date: 2026-12-25
tags: [validator, land, authoring-review]
touches_invariant: true
files: [scripts/changed-paths.sh, scripts/authoring-review.sh, scripts/validate-exobrain.sh, scripts/land.sh, skills/exobrain-tests/unit/test-authoring-review.sh, skills/exobrain-tests/unit/test-validator-checks.sh, skills/exobrain-tests/unit/test-land.sh]
---

## Problem

The helper that lists what a branch changes discarded git's errors and exited 0. A base
branch that does not resolve, histories with no common commit, or a git that fails gave an
empty list, and every gate scoped to the change passed: the authoring review said "nothing
to review" even where it must answer, and the validator reported a clean tree.

## Pattern

The helper prints nothing and exits 1 when the changes cannot be read. Its callers read the
list through a process substitution, which hides an exit code, so each gate calls the helper
once beforehand and checks it: the validator records a violation, the review counts as one
that did not answer (it blocks under `--required` or a mount's lens and is skipped aloud
otherwise), and the land stops before its first gate. The land also passes its own base to
the review, so a checkout with no remote is reviewed against its local default branch.

## Adapt notes

Extends the validation contract and drops no check. Look for the same shape in any gate of
your own that reads `git diff` with errors discarded: test it with a base that names no
commit, and with a branch that changes nothing as the control.
