---
id: 0230
title: The authoring review flags absence statements
date: 2026-12-13
tags: [authoring, review, writing]
touches_invariant: false
files: [scripts/authoring-review.sh, knowledge/exobrain/writing.md]
---

## Problem

A change that removes or rules something out tends to leave a line saying so: "X has
no Y", "Z is not used". To the author it records the decision; to a cold reader it
answers a question nobody asked, and the page collects a list of things that are not
there.

## Pattern

The review's rubric treats an added absence statement as session echo in the present
tense and prescribes "cut the line" — unless a cold reader of that file would
otherwise assume the thing exists: a common default, or something the file or a page
it links describes as existing, owned, or expected. Then the absence is current truth
and stays. `writing.md` § Reader lens names the shape beside rationale echo and
session echo.

## Adapt notes

The exception carries the rule: without it the review strips real facts ("no backup
is configured" on a page that describes the backup). Try the wording on a diff with
one line of each kind before landing it.
