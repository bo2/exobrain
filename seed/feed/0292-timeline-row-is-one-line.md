---
id: 0292
title: Write a timeline row as one line
date: 2026-12-28
tags: [land, timeline]
touches_invariant: false
files: [scripts/land.sh, skills/exobrain-tests/unit/test-land.sh]
---

## Problem

A land with a commit message of more than one line wrote a row split over several lines into a new
`TIMELINE.md`, and no row at all into one that was there. A `|` in the summary split a cell.

## Pattern

The summary of a row is the first line with text, with each `|` escaped.

## Adapt notes

Look through existing timelines for rows broken this way; the land does not repair them.
