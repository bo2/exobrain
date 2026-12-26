---
id: 0278
title: Recheck the claims whose sources changed, merge the sure ones, ask about the rest
date: 2026-12-26
tags: [knowledge, update, citations]
touches_invariant: false
files: [skills/exobrain-knowledge/update.md, skills/exobrain-knowledge/SKILL.md, skills/exobrain-knowledge/tests/behavior/update-rechecks-and-asks]
---

## Problem

The scheduled refresh of a knowledge domain only added. A claim whose source had since said
otherwise stayed on its page, listed at best in the run's workspace. The PR was called the
human gate, and it merged without anyone having read it.

## Pattern

- For each source that changed, the run finds the claims that cite it, reads the source, and
  corrects what it contradicts, along with the lines that draw on it. A finding too small for
  a profile can still falsify one, so skipped findings count here.
- A change that is simple and sure merges like any other. One that changes a conclusion, takes
  interpretation or surprises waits in an open PR with its wording ready.
- The run ends with a brief in plain words: what changed, and what needs a yes.

## Adapt notes

A waiting change keeps no worktree, because `land.sh --sweep` merges a clean one left alone.
Claims that cite no source are not rechecked; the `audit` mode finds those.
