---
id: 0229
title: Ignore the temp file an .env rotation writes
date: 2026-12-13
tags: [security, secrets, gitignore]
touches_invariant: false
files: [.gitignore]
---

## Problem

`scripts/envfile.py` replaces `.env` atomically: it writes the whole new file to
`.env.<random>.tmp` beside it, then swaps. Only `.env` and `.env.lock` were ignored,
so a rotation killed between the write and the swap left a full copy of the secrets
that `git add -A` would stage.

## Pattern

Ignore `.env.*` and un-ignore the one tracked sibling, `.env.example`.

## Adapt notes

An instance that tracks other `.env.<name>` templates un-ignores each by name.
