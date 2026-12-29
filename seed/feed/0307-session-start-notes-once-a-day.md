---
id: 0307
title: Print session-start notes once a day, and none to a scripted session
date: 2026-12-29
tags: [healthcheck, sessions]
touches_invariant: false
files: [scripts/exobrain-healthcheck.sh, .claude/settings.json, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-spec-budget.sh, skills/exobrain-tests/unit/test-scratch-retention.sh]
---

## Problem

Each interactive session repeated the same notes at its start, and a scripted session was told to report
them to a person who is not there.

## Pattern

The session-start hook passes `--session-start` to the healthcheck:

| Output | Interactive | Scripted (`claude -p`, the SDK) |
|---|---|---|
| Local time | every start | every start |
| Connection problems, default branch behind | every start | never |
| Notes: mounts, expired shims, security findings, programs, scratch, context size | once per local day | never |

Scratch cleanup and opted-in updates still run in a scripted session. Without the flag, every report prints.

## Adapt notes

Shown notes are kept by checksum in the main checkout's `tmp/`, so a new note prints the same day. Key a
note by its kind where its text changes within a day, as the context size does. A scripted session is one
whose `CLAUDE_CODE_ENTRYPOINT` starts with `sdk`. Codex has no session-start hook, so nothing changes there.
