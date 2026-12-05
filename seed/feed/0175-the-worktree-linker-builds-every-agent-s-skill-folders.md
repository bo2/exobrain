---
id: 0175
title: The worktree linker builds every agent's skill folders and writes only ignored paths
date: 2026-12-05
tags: [worktrees, skills, scripts]
touches_invariant: false
files: [scripts/link-worktree-context.sh, scripts/create-worktree.sh, skills/exobrain-tests/unit/test-connect-agent.sh, knowledge/exobrain/agents.md, knowledge/exobrain/machinery.md]
---

## Problem

`link-worktree-context.sh` gives a new worktree the main checkout's generated,
gitignored agent surface. It built only Codex's `.agents/skills`, so a Claude
session in a worktree had no `.claude/skills` and ran without any always-tier
skill, with nothing to tell it so. It never carried Codex's connect marker
either, so a relink inside the worktree skipped Codex. And it wrote every path
regardless of the worktree's branch: on a branch whose `.gitignore` predates a
rule, the link sat untracked, one `git add -A` from a commit.

## Pattern

The linker mirrors the connector's surface, agent by agent:

- **Skill folders for every agent surface** — `.claude/skills` and
  `.agents/skills`, each with its `skills-optional` sibling, as real directories
  of individual skill links; an in-tree skill resolves to the worktree's own copy.
- **The Codex marker in its own form** — a file from the connector, a directory
  in an A/B sandbox; the linker copies whichever the main checkout has.
- **Only ignored paths** — each path is written only when
  `git check-ignore` on the worktree says its branch ignores it; anything else is
  skipped and named on stderr.

Unit cases pin each: a Claude worktree discovers its always-tier skill through
the branch's own copy, both marker forms are carried, and a branch lacking an
ignore rule gets no link there and nothing untracked.

## Adapt notes

An instance whose connector writes another agent's skills elsewhere adds that
surface to the linker's loop. Run the linker again in an existing worktree to
repair it; it never replaces a file the worktree already has. The linked
`.claude/*.md` do not reach a scripted Claude session started inside the worktree
(`claude -p` there loads none of them; real copies, or a session started in the
main checkout, do), so scripted work that needs the connected context starts in
the main checkout — `knowledge/exobrain/agents.md` § Worktree context says so.
