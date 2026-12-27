---
id: 0283
title: Check Claude's context and skills in the session's own checkout
date: 2026-12-27
tags: [healthcheck, worktrees, claude]
touches_invariant: false
files: [scripts/exobrain-healthcheck.sh, knowledge/exobrain/agents.md, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-healthcheck-connection.sh, skills/exobrain-tests/unit/test-mounts.sh]
---

## Problem

The session-start healthcheck looked for Claude's generated context and skills in the main
checkout. A session started in a worktree made by plain git, or by another tool, loaded no
connected scope, index or skill, and the check said nothing. Codex was already checked where
it runs.

## Pattern

- One function checks both agents in the checkout the healthcheck runs from: the generated
  files the agent loads, a real skills directory, and every always-tier skill in the tree.
- Claude's expected files are its generated `.claude/CLAUDE.md` and whatever the main
  checkout's copy imports, so an instance with no tools index is not told one is missing.
- One line per agent names all that is missing and the command that repairs it: the worktree
  linker in a worktree, a relink in the main checkout.

## Adapt notes

- A land runs the same check, so a land from a worktree without Claude's links is refused,
  as it was for Codex's.
- A skill fetched from another repository is not required, since a connect tolerates a failed
  fetch too.
- A test fixture that fakes a connected Claude needs the files its `CLAUDE.md` imports and a
  skills directory.
