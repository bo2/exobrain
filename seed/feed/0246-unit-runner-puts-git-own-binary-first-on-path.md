---
id: 0246
title: Put git's own binary first on PATH in the unit runner
date: 2026-12-24
tags: [tests, portability]
touches_invariant: false
files: [skills/exobrain-tests/unit/run.sh, skills/exobrain-tests/unit/test-unit-runner.sh]
---

## Problem

The unit harnesses point `HOME` at temp dirs. On a machine where `git` on PATH is a
wrapper that finds the real binary through a file under `$HOME`, every git call in a
harness then fails, and the land's unit gate with it.

## Pattern

The runner links `$(git --exec-path)/git`, git's own binary, into a temp dir at the front
of PATH before it starts a harness, and removes the dir on exit. It does nothing when
that binary is missing.

## Adapt notes

Resolve the binary before any harness changes `HOME`: the wrapper needs the real one to
answer `--exec-path`.
