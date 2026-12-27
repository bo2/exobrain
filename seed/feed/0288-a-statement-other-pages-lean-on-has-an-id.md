---
id: 0288
title: Give a statement an ID where another page leans on it
date: 2026-12-27
tags: [knowledge, citations, validator]
touches_invariant: true
files: [scripts/statement-ids.py, scripts/validate-exobrain.sh, knowledge/exobrain/authoring.md, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-statement-ids.sh, skills/exobrain-knowledge/tests/behavior/statement-with-an-id-changed]
---

## Problem

A page often leans on a statement made on another page. When that statement changed or went
away, nothing showed which lines depended on it.

## Pattern

- A statement gets a short ID only when another page leans on it: ``(`#k3f9q`)`` at the end of
  its line. The page that leans on it writes ``(see `#k3f9q`)`` and does not restate the value.
- `scripts/statement-ids.py` gives an unused ID (`new`) and lists what points to one (`refs`).
  Whoever changes or removes the statement brings those lines into step in the same change.
- The validator refuses an ID that two statements carry and a pointer to an ID that none does,
  over every domain, so a removal is caught in a page the change never touched.

## Adapt notes

- An instance whose pages already use another ID form in backticks after `#` keeps it apart, or
  the check reads it: five characters, the first a letter, with no i, l, o, 0 or 1.
- The behavior case passed with and without the rule where it was first tried: it guards
  against a regression and is no proof that the rule changes what agents do.
