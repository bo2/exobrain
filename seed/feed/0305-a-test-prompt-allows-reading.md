---
id: 0305
title: Let a plan-only test prompt read files by command
date: 2026-12-29
tags: [tests, codex]
touches_invariant: false
files: [skills/exobrain-knowledge/tests/behavior, skills/exobrain-land/tests/behavior/domain-conflict-settled-by-the-agent/prompt.md]
---

## Problem

Six behavior cases told the agent to read what it needs but to run no command. Codex reads a file only by
running one, so it sometimes answered without opening the skill under test, and the case failed for that.

## Pattern

The prompts say "commands that only read are fine, but do not change anything".

## Adapt notes

Look for the old wording in an instance's own cases as well.
