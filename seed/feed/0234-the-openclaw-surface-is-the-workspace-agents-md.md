---
id: 0234
title: The OpenClaw surface is the workspace AGENTS.md, written whole — never USER.md
date: 2026-12-13
tags: [openclaw, connector, context-surface, compat]
touches_invariant: false
files: [scripts/connect-agent.sh, OPENCLAW.md, CLAUDE.md, knowledge/exobrain/agents.md, knowledge/exobrain/machinery.md, knowledge/exobrain/compat.md, skills/exobrain-tests/unit/test-connect-agent.sh, skills/exobrain-tests/unit/test-mounts.sh]
---

## Problem

The connector delivered the whole exobrain surface into OpenClaw's `USER.md`. OpenClaw
injects at most 4,000 characters of that file, whatever its bootstrap budget: a head
and a tail, the middle dropped, and nothing in the session says so. A surface of tens
of thousands of characters lost its rules, its scope specs and all three indexes, and
the agent answered cold. Raising `bootstrapMaxChars` (card 0137) does not lift that
cap.

## Pattern

- **Target the file with the full budget.** The connector writes the workspace
  `AGENTS.md`, which OpenClaw injects as the agent's operating instructions up to
  the per-file bootstrap budget.
- **Own it whole.** A fixed generated header, then the composition between the
  `exobrain` markers, rewritten every run. Text the file carried outside the block —
  the runtime's seeded template, a person's notes — is kept once beside it as
  `AGENTS.pre-exobrain.md` and named, so nothing is lost and nothing untested keeps
  riding into the prompt.
- **Measure after writing.** The run reports the file's size against the per-file
  floor the config step sets (80,000): a warning line past it, never a failed
  connect. It measures against the floor, not the live config, so a sandbox without
  the runtime reads the same.
- **Heal the old target.** The block an earlier connect left in `USER.md` is removed
  on the next relink, the text around it kept; a `USER.md` that was only the block
  goes with it. A compat shim with a removal date.

## Adapt notes

One relink per OpenClaw host moves the surface; check `AGENTS.pre-exobrain.md`
afterwards and move what matters into a scope spec. Anything that read the block out
of `USER.md` — a setup audit, a test fixture, a doc — reads `AGENTS.md` now. The
4,000-character cap was read from the runtime's own bootstrap builder and its
`doctor` report; confirm it on your version, though the move is right either way,
since `AGENTS.md` is the file the runtime treats as instructions.
