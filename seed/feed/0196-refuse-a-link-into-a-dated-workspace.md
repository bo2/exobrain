---
id: 0196
title: Refuse a link from a surface that must stay current into a dated workspace
date: 2026-12-05
tags: [validation, workspaces, knowledge]
touches_invariant: true
files: [scripts/validate-exobrain.sh, skills/exobrain-tests/unit/test-cross-refs.sh, knowledge/exobrain/machinery.md]
---

## Problem

"Don't cite a workspace from anything that must stay current" is a written rule
with no check behind it. A knowledge domain or skill that links into
`workspaces/2026/09/…` reads fine the day it is written and goes stale silently: the
workspace outdates by design, and the link keeps presenting its findings as current.

## Pattern

The validator resolves each relative Markdown link on the lines a branch adds, from
the citing file's directory, and refuses one that leaves `workspaces/` for a dated
workspace (`workspaces/YYYY/…`) from any file outside `workspaces/`. The refusal
says what to do: promote what is durable into the domain or skill, and cite the
workspace in prose, by path, as provenance.

Passes: a link to the workspaces guide (`workspaces/README.md`), links between
workspaces, a `TIMELINE.md` row or feed card (records cite workspaces by design), and
any link already on trunk — the check reads added lines only, so adopting it needs no
cleanup.

## Adapt notes

An instance with other record files (history logs, an adoption ledger that links
workspaces) exempts them by name. Keep the added-lines scope: a whole-file check
would block every edit to a file that carries one legacy link.
