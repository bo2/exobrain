---
id: 0215
title: Claude keeps scratch in tmp/, not the session scratchpad
date: 2026-12-12
tags: [claude, sidecar, scratch]
touches_invariant: false
files: [CLAUDE.md]
---

## Problem

Claude Code's system prompt names a per-session scratchpad directory for temporary
files. Following it put generated output outside the exobrain, where the spec's
`tmp/` rule, the healthcheck's scratch report and the land's handover files
(`--context tmp/…`) cannot see it.

## Pattern

One line in the Claude sidecar's list of tool primitives: scratch and generated files
go in `tmp/` (`AGENTS.md` § Git workflow), not the session scratchpad the system
prompt names.

## Adapt notes

The line belongs in the Claude sidecar only: the other agents are not told about a
scratchpad.
