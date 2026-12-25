---
id: 0275
title: Review a long diff in parts instead of cutting it
date: 2026-12-25
tags: [authoring-review, land, gates]
touches_invariant: false
files: [scripts/authoring-review.sh, skills/exobrain-tests/unit/test-authoring-review.sh]
---

## Problem

The authoring review cut a diff at 120,000 characters. What lay past the cut was read by no
one, and the land recorded the review as passed. Where a mount gates the land, this review
is the only judge of the topics that must not cross.

## Pattern

- A diff longer than one prompt takes is split into parts, one engine call each, four at a
  time. A part that starts inside a file repeats the file's header and its hunk's.
- Findings from every part count. A part that was not answered means the review did not
  happen, so a land stops, and it still prints what the other parts found.

## Adapt notes

`EXOBRAIN_AUTHORING_REVIEW_CHARS` sets the length of a part. A rule that compares files, such
as a reason repeated at several sites, is judged within a part only.
