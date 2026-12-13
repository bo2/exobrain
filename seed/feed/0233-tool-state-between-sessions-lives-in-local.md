---
id: 0233
title: State a tool keeps between sessions lives in local/, not tmp/
date: 2026-12-13
tags: [entities, local, scratch]
touches_invariant: false
files: [knowledge/exobrain/entities.md]
---

## Problem

`tmp/` is scratch: the healthcheck deletes an entry untouched for 30 days. A tool
that kept its own state there — a downloaded export, a lookup cache, marks it spends
later — lost it after a quiet month.

## Pattern

One row in the where-things-go table: state a tool keeps on the machine between
sessions lives in the gitignored `local/<tool>/` of the main checkout. `tmp/` and
`_cache/` stay for working copies that die with the work.

## Adapt notes

Move existing state out of `tmp/` and update the paths its scripts and skill name. A
worktree does not carry `local/`: a script resolves it from the main checkout.
