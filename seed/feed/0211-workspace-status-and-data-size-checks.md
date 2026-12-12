---
id: 0211
title: Check a new or edited workspace for a status, and a new data file for its size
date: 2026-12-12
tags: [validator, workspaces, raw-data]
touches_invariant: true
files: [scripts/validate-exobrain.sh, workspaces/README.md, knowledge/exobrain/entities.md, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-workspace-checks.sh]
---

## Problem

Workspaces gathered without a valid `status:` line, so nobody could tell which were
live. Raw data files built up inside them: query output, exports and logs committed
beside the conclusions. Neither rule was enforced.

## Pattern

Two diff-scoped validator rules:

- A workspace the branch creates, or whose `README.md` it edits, needs a `README.md`
  whose frontmatter names `active`, `paused`, `resolved` or `archived`. A workspace
  already on the default branch is left alone until its `README.md` is edited, so
  history is grandfathered.
- A data file (JSON, CSV, TSV, text, log, XML) newly added to a workspace above
  `EXOBRAIN_WORKSPACE_DATA_MAX_KB` is refused unless the workspace's `README.md` names
  it. Naming the file is how the workspace says a page's argument rests on the file
  itself, not on the query that made it.

## Adapt notes

Unit-test fixtures that create a workspace need a status line once this lands.
Tune the size knob per instance; the rule is about intent, not a byte count.
