---
id: 0251
title: Compose each agent session's PATH per session, from the checkout and the login shell
date: 2026-12-24
tags: [agents, sessions, path, codex, worktrees]
touches_invariant: false
files: [scripts/session-path.sh, .claude/settings.json, scripts/connect-agent.sh, scripts/link-worktree-context.sh, skills/exobrain-tests/unit/test-session-path.sh, skills/exobrain-tests/unit/test-connect-agent.sh, knowledge/exobrain/agents.md, knowledge/exobrain/machinery.md, knowledge/exobrain/compat.md]
---

## Problem

An agent session inherits the PATH of whatever started it. A desktop client opened
from the Dock hands its agents the system's bare PATH, so `gh` and every tool a
package manager installed are missing, and the system's `python3` is the one found.
A fix in a shell profile names one checkout for every shell on the machine: with
several checkouts — instances, a seed, their worktrees — the last one connected
wins, and a worktree never runs its own branch's scripts.

## Pattern

One script composes the PATH for a session of the checkout it lives in, and each
agent applies it its own way; no shell profile is written.

Order:

1. What whoever started the agent put ahead of the machine's own entries (a test
   harness's stubs, a virtualenv) stays first, so a harness that shadows commands
   still does.
2. The checkout's own `scripts/` directories: the root's, then each connected
   scope's, deepest first. The root's comes first because a scope hook is named
   after the root script that runs it.
3. The login shell's entries the agent's PATH lacks, read with the login shell
   started from the system's base PATH and without the interactive startup file.
4. The rest of the agent's PATH, in its own order.

A relative entry, a missing directory, and the `scripts/` directory of any other
checkout are dropped.

| Agent | Applied through |
|---|---|
| Claude Code | A `SessionStart` hook that appends the PATH to the session's env file, composed fresh each session. |
| Codex | A generated project config in the checkout's `.codex/` directory, which is also Codex's connect marker; rewritten on connect and relink, and written for each worktree with the worktree's own `scripts/` first. Built from the login shell's PATH alone, so a relink run inside another session freezes none of that session's entries. Applied only in a checkout the person has trusted. |

## Adapt notes

- A marker that was a zero-byte `.codex` file needs a transition: Codex reads the
  main checkout's project config from a worktree and fails when `.codex` is a file
  there, so a worktree matches its main checkout's form until one relink has
  replaced the file.
- A sandbox that uses `<copy>/.codex` as its Codex home has no generated config;
  the worktree linker carries such a directory bare.
- An instance whose docs call scripts by bare name may prefer scope directories
  ahead of the root's; check first that no scope hook shares a root script's name.
- A profile block from an earlier scheme that puts one checkout's `scripts/` on
  every shell's PATH is removed by its own connector, with a dated shim.
- A session keeps the PATH of the checkout it started in; in a worktree, a script
  called by path is the branch's copy.
