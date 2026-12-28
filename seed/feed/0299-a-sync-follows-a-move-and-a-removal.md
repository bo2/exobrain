---
id: 0299
title: Follow a moved one-shot job and a removed external skill
date: 2026-12-28
tags: [openclaw, skills, connect]
touches_invariant: false
files: [scripts/openclaw-cron-sync.py, scripts/connect-agent.sh, scripts/fetch-external-skills.sh]
---

## Problem

A one-shot job whose declared time changed kept its old time in the scheduler. An external skill stayed
loaded after the last external declaration was removed.

## Pattern

- The sync compares the moment a one-shot job runs, however the scheduler writes it.
- A connect cleans up installed external skills when none is declared any more.

## Adapt notes

The next sync and the next relink catch up by themselves.
