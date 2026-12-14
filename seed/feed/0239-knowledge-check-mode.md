---
id: 0239
title: A check mode that reads a knowledge domain whole for what no longer holds
date: 2026-12-14
tags: [knowledge, skills]
touches_invariant: false
files: [skills/exobrain-knowledge/check.md, skills/exobrain-knowledge/SKILL.md, skills/exobrain-knowledge/tests/ab/tasks.sh, knowledge/exobrain/machinery.md]
---

## Problem

The knowledge skill built domains and folded new input into them. Nothing read an
existing domain for what had stopped holding with no new input: pages that disagree,
figures that differ, statements past their sources, stale summaries, open lines whose
date has passed.

## Pattern

A fifth mode, `check`:

1. **Size it.** Read the domain whole, cut along the README's index only if it does not fit one call.
2. **Read it.** One reader with every page in view returns findings by class: contradiction, differing repeat, out of date, overstated, unsourced, argues further, negative, stale summary, gap.
3. **Check sources.** A fresh reader checks the findings that turn on a source.
4. **Verify before acting.**
5. **Settle.** Fix what the facts settle. Flag what turns on weight as dated open questions for the curator.
6. **Record and land.** Count each class found, confirmed, fixed and flagged.

The A/B tasks in `tests/ab/tasks.sh` check the routing: a "does it still hold" request reaches `check`, and a new artifact still goes to `curate`.

## Adapt notes

Why each rule holds is in `knowledge/harness-engineering/claim-checking.md` (card
0238). The skill's index row changes. Re-run the routing A/B where the instance's
mode names differ.
