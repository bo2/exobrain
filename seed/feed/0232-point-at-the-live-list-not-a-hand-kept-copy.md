---
id: 0232
title: Point at the live list of harnesses and skills, not a hand-kept copy
date: 2026-12-13
tags: [docs, tests, machinery]
touches_invariant: false
files: [skills/exobrain-tests/SKILL.md, knowledge/exobrain/machinery.md]
---

## Problem

The tests skill listed every unit harness with a paragraph on what it covers, and
the machinery page repeated the harnesses row by row and named the global skills in
a sentence. Each new harness or skill meant three edits, and the copies drifted from
the `# covers:` lines and the registry that are read live.

## Pattern

- The tests skill keeps how to run the suite and how to add a harness, and points at
  `run.sh --list` for what exists: it prints every harness with its `# covers:`
  line.
- The machinery page keeps one row for the runner, saying that listing is the list.
- The global skills are the declarations in the root `skills.json`;
  `scripts/skills-status.sh --all` catalogs every declared skill.

## Adapt notes

Move anything a deleted paragraph said that the harness's own header does not into
that header first. An instance with harnesses of its own gains the same pointer for
free: the runner discovers them.
