---
id: 0296
title: Count only a test as proof of a new skill
date: 2026-12-28
tags: [skills, gates]
touches_invariant: false
files: [scripts/authoring-review.sh, skills/exobrain-tests/unit/test-authoring-review.sh]
---

## Problem

A new skill must carry proof that it earns its place. The gate accepted any file with the letters "test" in
its name, `latest.md` included.

## Pattern

Proof is a file with "test" or "tests" as a word of its name, a file in a `tests/` directory, an A/B result, or
an eval.

## Adapt notes

Skills already declared keep their standing.
