---
id: 0223
title: Format the PR body for a glance — emoji headings and linked paths
date: 2026-12-13
tags: [land, pull-requests, formatting]
touches_invariant: false
optional: true
files: [scripts/land.sh, skills/exobrain-land/SKILL.md, skills/exobrain-tests/unit/test-land.sh]
---

## Problem

For an instance whose people read PRs on the forge and want to place a section at a
glance: a PR body of plain headings and bare paths makes the reader scan every
heading and copy each path into the file browser. An instance that keeps PR text
plain, or reads PRs in a terminal, declines this card.

## Pattern

- **An emoji opens each heading.** The script's own headings carry one (TL;DR, Gates,
  Behavioral verification) and its gate rows carry a mark; `exobrain-land` step 4
  asks the same of the author's `## ` sections, with a table where items compare and
  a link for every reference that has a URL.
- **Backticked paths become permalinks.** Before opening the PR, the script turns
  every `` `path` `` in the body that names a file or directory of the worktree into
  a link to it at the PR's head commit — `blob` for a file, `tree` for a directory.
  Fenced code, a path already a link's text, and anything that is not in the worktree
  stay as written.

## Adapt notes

The web address comes from the origin remote (https, `ssh://` or scp-style); a local
path yields none and nothing is linked. The link form is the common `/<kind>/<sha>/<path>`
one — check it against your forge. To adopt 0221 and 0222 without this card, drop
the emoji from the headings and marks and skip the linking step.
