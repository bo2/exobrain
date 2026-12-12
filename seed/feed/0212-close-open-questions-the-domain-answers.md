---
id: 0212
title: Close open questions the domain already answers, and date every item
date: 2026-12-12
tags: [knowledge, open-questions]
touches_invariant: false
files: [skills/exobrain-knowledge/curate.md, skills/exobrain-knowledge/update.md, knowledge/exobrain/authoring.md]
---

## Problem

Open questions stayed open for months after a page had answered them. Both upkeep
modes closed only what the session's own input answered, and an undated item gave no
hint how long it had been lingering.

## Pattern

- **curate**, at its record step, reads the remaining open questions against the
  domain as it now stands. It closes any item that a page of this domain, or a page
  of another domain this one links, already answers, citing that page.
- **update**, which runs with nobody present, closes what a page answers directly and
  lists the merely probable under "Possibly obsolete".
- Every open-questions item opens with the date it was raised (`- (2026-07-21) Does …`),
  and a reworded item keeps its date.

## Adapt notes

The autonomous mode must stay conservative: a direct answer closes an item, a likely
one is only flagged.
