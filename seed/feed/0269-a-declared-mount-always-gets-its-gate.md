---
id: 0269
title: Stop a land whose mount is declared but whose isolation gate cannot run
date: 2026-12-25
tags: [land, mounts, security]
touches_invariant: true
files: [scripts/land.sh, skills/exobrain-tests/unit/test-mounts.sh]
---

## Problem

The isolation gate keeps one audience's material out of a repository another audience reads.
With a mount declared, a land skipped it without a word when the script was missing or not
executable, when python3 was absent, or when the charter did not parse, and in the last case
the PR said that no mount was declared.

## Pattern

A charter file on disk means the gate is owed. The land stops, naming the cause, when the
charter cannot be read or the gate cannot run, and records "no mount declared" only when the
charters were read and declare none.

## Adapt notes

Strengthens an existing gate; an instance with no charter file sees no difference.
