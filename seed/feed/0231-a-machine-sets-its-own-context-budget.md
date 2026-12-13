---
id: 0231
title: A machine sets its own context budget
date: 2026-12-13
tags: [scopes, budgets, healthcheck]
touches_invariant: false
files: [scripts/exobrain-healthcheck.sh, knowledge/exobrain/scopes.md, knowledge/exobrain/tools.md, skills/exobrain-tests/unit/test-spec-budget.sh]
---

## Problem

`budgets.context_words` in `scopes.json` is one number for the whole repository, but
the total an agent auto-loads depends on the scopes each machine connects. A machine
connected to more scopes warned on every session; raising the shared number silenced
the warning for every other machine too.

## Pattern

The healthcheck reads `budgets.context_words` from the machine's gitignored
`.exobrain.json` first, then from `scopes.json`, then its default, and names which
one set the budget. A machine value that is not a positive whole number is named and
ignored, so a typo never reads as a budget. Only the total is overridable: the
per-spec budgets stay in `scopes.json`, where the validator holds them at push for
every machine alike.

## Adapt notes

The connector must keep keys it does not write when it rewrites `.exobrain.json`, or
a relink drops the block.
