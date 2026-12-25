---
id: 0277
title: One command connects a worktree
date: 2026-12-25
tags: [worktrees, scripts, healthcheck]
touches_invariant: false
files: [scripts/link-worktree.sh, scripts/create-worktree.sh, scripts/exobrain-healthcheck.sh, knowledge/exobrain/agents.md, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

A worktree made without `create-worktree.sh` (plain `git worktree add`, a tool's own
worktree) has none of the main checkout's untracked files. The repair the
healthcheck named took two long paths as arguments and restored only the generated
context and skill links. The worktree still had no `.env` and no `.exobrain.json`, so
tools failed for lack of credentials and scope scripts were not on PATH. The env
linking lived only inside `create-worktree.sh`.

## Pattern

- **The linker is `scripts/link-worktree.sh`** (was `link-worktree-context.sh`), since
  it links more than context.
- **With no arguments it connects the worktree it is run in**, from any directory of
  it. It refuses the main checkout, which the connector connects. `<main> <worktree>`
  still works.
- **It links `.env`, `.env.*` and `.exobrain.json` too**, at the root and one
  directory down, skipping `node_modules` and any file the worktree already has. That
  code moved out of `create-worktree.sh`, which calls the linker, so there is one
  implementation.
- **The healthcheck names a worktree missing `.env` or `.exobrain.json`** and suggests
  `cd <worktree> && scripts/link-worktree.sh`. It is not a connection problem: the
  `--connection` run a land makes does not report it.

## Adapt notes

- No alias for the old name: each branch carries its own copy of the scripts, so an
  older worktree still finds the name it uses. Search the instance's own scripts,
  hooks and docs for `link-worktree-context`.
- A failed link step no longer fails `create-worktree.sh`: it warns and prints the
  command to run.
- An instance whose linker also links gitignored scope directories keeps that step
  where it is.
