---
id: 0308
title: Have Codex read a skill before it answers
date: 2026-12-29
tags: [codex, skills]
touches_invariant: false
files: [CODEX.md, skills/exobrain-audit/tests/behavior/audit-request-reaches-skill/meta.json]
---

## Problem

Asked only for a plan, Codex often described its own approach without opening the skill that covers the
task, or planned to read it only after a go-ahead.

## Pattern

`CODEX.md` says that when the person names a skill, or the task maps to a row of the optional-skills index,
Codex reads its `SKILL.md` first and names the skill in the reply, for a plan or a question too.

## Adapt notes

The rule sits in the Codex sidecar because the misses were Codex's. It is auto-loaded text, so test it on
the instance's own skills before keeping it.
