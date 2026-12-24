---
id: 0247
title: A land writes its description onto a PR that is already open
date: 2026-12-24
tags: [land, landing, pull-requests]
touches_invariant: false
files: [scripts/land.sh, skills/exobrain-land/SKILL.md, knowledge/exobrain/landing.md, skills/exobrain-tests/unit/test-land.sh]
---

## Problem

The land requires a description file and adds the gates table to it, but used both
only when it opened the PR itself. A PR opened earlier — a draft put up for review
before the land — merged with whatever was typed when it was opened: no TL;DR, no
record of what each gate ran and found. The description file was read and dropped
without a word.

## Pattern

When the branch already has an open PR, the land replaces that PR's description
before the merge with the body a new PR gets.

- **Replace, not append.** The file is the whole description; two versions in one
  body would disagree. The forge keeps the earlier text in its edit history.
- **The title stays** unless the land is given one: someone may have reviewed the
  PR under it.
- **A failed update stops the land before the merge**, and a re-run resumes.
- **A land with no description file leaves the PR's own description alone** — the
  sweep landing a worktree nobody claimed.
- One function builds the body for both paths, so they cannot drift.

## Adapt notes

Send the edit through the forge's REST API (`PATCH /repos/<slug>/pulls/<n>`) if
your forge host restricts GraphQL; `gh pr edit` uses GraphQL. Marking a draft ready
for review stays a separate step, done before the land.
