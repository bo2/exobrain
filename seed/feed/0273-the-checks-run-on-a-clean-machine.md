---
id: 0273
title: Run the validator and the unit suite on every pull request, on Linux
date: 2026-12-25
tags: [ci, tests, gates]
touches_invariant: false
files: [.github/workflows/checks.yml]
---

## Problem

The validator and the unit suite ran only on the machine a change was made on. What that
machine has hid what others lack: the first run on Linux failed in six harnesses over bugs
that had been there for months (card 0272).

## Pattern

`.github/workflows/checks.yml` runs `scripts/validate-exobrain.sh` and the whole unit suite
on each pull request and each push to the default branch, on Linux. It holds no
secret, reads the repository only, and calls no model; the reviews a model gives stay with
the land.

## Adapt notes

- `create-instance` copies no `.github/`. An instance on GitHub copies this one file; a
  private repository pays for the minutes.
- Where changes are made on Linux, the untested system is macOS with its bash 3.2: add a
  `macos-latest` job. Such runners can be short, and a job none picks up counts as failed.
- The checks bind only once the default branch's protection requires them. That is the
  owner's setting.
- A scope's own validator hook runs only where that scope is connected, so a private leak
  scan stays on the author's machine.
