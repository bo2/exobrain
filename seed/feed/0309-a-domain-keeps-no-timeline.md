---
id: 0309
title: Retire domain timelines, and name the date that shows freshness
date: 2026-12-29
tags: [knowledge, land]
touches_invariant: false
files: [knowledge/exobrain/domains.md, scripts/land.sh, scripts/validate-exobrain.sh, skills/exobrain-knowledge/SKILL.md, skills/exobrain-knowledge/create.md, skills/exobrain-knowledge/curate.md, skills/exobrain-knowledge/update.md, workspaces/README.md]
---

## Problem

A knowledge domain could keep a `TIMELINE.md` of its edits beside the repository's history, which already
records every change with its reason. `Last synthesis`, the date that shows how fresh a domain is, did not
say what it dates.

## Pattern

- `scripts/land.sh` writes a timeline row for a workspace only, also when a domain's README carries the flag.
- `domains.md` § Change and freshness names one place for each question: the history for what changed, the
  settled ledger for what a conflict removed, the README's date for how far the sources were read.
- The date is called `Sources read up to:`. `create` and `update` set it; the other modes leave it alone.

## Adapt notes

In each domain README, rename `Last synthesis:` to `Sources read up to:` with the same date, or the next
`update` falls back to the domain's last commit. Remove `timeline: true` and the domain's `TIMELINE.md`,
after moving out any row that says more than its pull request does.
