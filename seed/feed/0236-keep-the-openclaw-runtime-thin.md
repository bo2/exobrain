---
id: 0236
title: Keep the OpenClaw runtime thin — the exobrain is the one instruction source
date: 2026-12-13
tags: [openclaw, connector, runtime-config, memory]
touches_invariant: false
files: [scripts/connect-agent.sh, OPENCLAW.md, knowledge/exobrain/agents.md, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

An exobrain's specs are reviewed and behavior-tested. What the runtime adds around
them is not: OpenClaw injects `SOUL.md` as a persona to follow, `USER.md` as profile
directives and `MEMORY.md` as durable decisions, rewrites `MEMORY.md` in a nightly
dreaming sweep, writes memory before each compaction, describes every bundled skill
in the prompt, and can layer a plugin's tone over the model. Each is an instruction
the agent follows that no review saw.

## Pattern

The connector makes the exobrain block the only instructions, and says what it will
not overwrite:

- **`SOUL.md` is a stub** that defers to the block. A hand-written one is left alone
  and named: its lines belong in a scope spec.
- **`USER.md` and `MEMORY.md` are named while they exist.** The connector never
  deletes them — both can hold what nothing else holds — and says where the content
  goes.
- **Runtime-written memory off**: the dreaming sweep and the pre-compaction memory
  flush are set `false` (unset means on). Memory stays searchable on demand.
- **Skill allowlist**: `agents.defaults.skills` gains the name of every linked
  skill, unioned with a list a person set.
- **Plugin tone off**: the OpenAI plugin's `personality` is `off`, only where that
  plugin is configured.
- **Claude auto-memory off** in the runtime user's Claude settings when the config
  routes a model through the Claude CLI runtime; other settings stay.

`OPENCLAW.md` § Thin runtime states the rule for the agent: persona and conduct are
scope specs, the runtime writes no instructions for itself, recurring work is a
`crons.json` job.

## Adapt notes

Move what a hand-written `SOUL.md`, `USER.md` or `MEMORY.md` holds into the person
scope or a knowledge domain first, then delete the file and relink. The key paths
are the runtime's and can move between versions; a key it rejects fails the one
batched write, which the connect reports and survives. An instance that wants the
runtime's own memory features declines this card.
