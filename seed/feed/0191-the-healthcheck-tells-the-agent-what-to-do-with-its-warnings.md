---
id: 0191
title: The healthcheck tells the agent what to do with its warnings; the root spec names no agent's tools
date: 2026-12-05
tags: [healthcheck, agents-md, sidecar]
touches_invariant: false
files: [scripts/exobrain-healthcheck.sh, AGENTS.md, CLAUDE.md, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-scratch-retention.sh, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

The root spec carries a paragraph on how to treat each kind of healthcheck
warning — relay a connect command, run the pull, mention the rest — that every
session pays for, though it matters only on the sessions that see a warning,
and it drifts from the healthcheck as warnings are added. Separately, the
universal spec names one agent's tools ("with Glob/Grep"), and that agent's
sidecar maps primitives no spec refers to.

## Pattern

Put the instruction where the warning is. Any healthcheck output that reports
something closes with one line addressed to the agent: tell the person what
this reports and carry on with the task; the connect and mount-enable commands
are the person's to run, the trunk fast-forward is the agent's, and anything
else is fixed only when asked. A healthy run prints no such line. The root
spec's healthcheck paragraph shrinks to one pointer: the healthcheck closes any
warning with what to do — follow that line.

Write the universal spec without any agent's primitive names ("confirm its path
by searching the repo"), and keep in each sidecar only the mappings a spec or
skill actually relies on.

## Adapt notes

Print the closing line on early exits too, which also report. If an instance's
healthcheck names further commands, say in the same line whose they are.
