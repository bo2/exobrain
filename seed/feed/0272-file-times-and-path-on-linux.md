---
id: 0272
title: Read file times and the session PATH right on Linux
date: 2026-12-25
tags: [linux, land, mounts, healthcheck, session-path]
touches_invariant: false
files: [scripts/land.sh, scripts/skills-registry.sh, scripts/exobrain-healthcheck.sh, scripts/usage-windows.claude.sh, scripts/session-path.sh]
---

## Problem

Scripts read a file's age with `stat -f %m … || stat -c %Y …`. GNU stat takes `-f` as "the
file system": it prints a block about the disk, then fails, so on Linux the value was that
block followed by the time. The sweep never reported a stale dirty worktree, a fetched
mount was called never fetched, and the usage gauge stopped with an error.

On a machine with no zsh, `session-path.sh` got no login PATH, took every entry for one the
agent's starter had put in front, and placed this checkout's `scripts/` last.

## Pattern

- Ask GNU's form first: `stat -c %Y … || stat -f %m …`. BSD stat refuses `-c` and prints
  nothing.
- The login shell falls back to bash, and an empty answer to the system's own PATH.

## Adapt notes

Search the instance's scripts, scope hooks included, for `stat -f` tried before `stat -c`.
