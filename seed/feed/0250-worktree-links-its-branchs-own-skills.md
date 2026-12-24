---
id: 0250
title: Link a branch's own always-tier skills into its worktree
date: 2026-12-24
tags: [worktrees, skills, healthcheck]
touches_invariant: false
files: [scripts/link-worktree-context.sh, scripts/exobrain-healthcheck.sh, skills/exobrain-tests/unit/test-connect-agent.sh, knowledge/exobrain/agents.md, knowledge/exobrain/machinery.md]
---

## Problem

The worktree linker copied the main checkout's skill links and nothing else. A branch
that adds or renames an always-tier skill got no link for the new name, kept a dead
link for the old one, and failed its own connection check. For Codex's stale links in
a worktree the check named the connector, which writes outside the repository and
does not repair a worktree's links.

## Pattern

The worktree's links follow the worktree's branch:

- After copying the main checkout's links, the linker resolves the branch's own
  registry and links every in-tree always-tier skill it finds there.
- It removes a dead link, and does not link a main-checkout skill the branch does
  not hold (a fetched skill in the main checkout's ignored cache is still linked).
- The connection check names the worktree linker as the repair for Codex's links in
  a worktree, and the connector everywhere else.

The land does not run the repair itself: the check shows that the change was made
with the rules loaded, and a silent repair would hide a worktree that never had them.

## Adapt notes

If the connection check also reads another agent's links from the worktree, give that
agent the same repair line.
