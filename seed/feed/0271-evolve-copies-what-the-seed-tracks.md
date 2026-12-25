---
id: 0271
title: Define the files an update copies by rule, and give repeated text one owner
date: 2026-12-25
tags: [evolve, docs, land]
touches_invariant: false
files: [skills/exobrain-evolve/SKILL.md, scripts/land.sh, scripts/validate-exobrain.sh, knowledge/exobrain/machinery.md, knowledge/exobrain/tools.md, knowledge/exobrain/scopes.md, knowledge/exobrain/writing.md, knowledge/exobrain/domains.md, knowledge/exobrain/mounts.md, knowledge/exobrain/propagation.md, knowledge/exobrain/README.md, knowledge/harness-engineering/principles.md, skills/exobrain-repair-findings/SKILL.md, skills/exobrain-tools/SKILL.md, skills/exobrain-mounts/SKILL.md]
---

## Problem

`exobrain-evolve` listed by hand the files that arrive as copies of the seed. Five skills,
three schemas and the `harness-engineering` domain were missing, and the line after the list
called everything else instance-owned, so an update's drift check never refreshed them.

Other text written twice had drifted the same way: the validator's checks, the land's steps
and a tool doc's shape. Several pages named a flag, key, step or path that does not exist.

## Pattern

- The copied files are every file the seed tracks, except the seed's own and a named few an
  instance owns.
- One owner each: the validator's header for its checks, the `exobrain-land` skill for the
  land's steps, `tools/README.md` for a tool doc's shape and how to add one.
- `scopes.schema.json` counts as shared machinery at a land, as the other schemas do.

## Adapt notes

The first update after adopting this may surface files that have been stale since the
instance was created. Compare each with the seed before copying: an edit made locally in the
meantime is the instance's.
