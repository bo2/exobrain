---
id: 0177
title: Background lands belong to OpenClaw channel turns; interactive sessions land in the foreground
date: 2026-12-05
tags: [persist, landing, openclaw, skills, tests]
touches_invariant: false
files: [skills/exobrain-persist/SKILL.md, OPENCLAW.md, knowledge/exobrain/landing.md, knowledge/exobrain/README.md, knowledge/exobrain/machinery.md, scripts/persist.sh, skills/exobrain-repair-findings/SKILL.md, skills/exobrain-tests/behavior/cases/interactive-land-to-completion/]
---

## Problem

The persist skill told every agent to land with `persist.sh --detach` "in a chat
turn". An interactive Claude Code or Codex session is a conversation too, and an
agent there can read itself as one: it detaches, replies on the bare commit, and
leaves the push, merge, and any authoring finding to a sweep that only an
OpenClaw host schedules. The person sees "done" for a change that may never
merge, and the finding the session was there to fix is posted for a repair job
instead.

## Pattern

Name the runtime, not the shape of the conversation.

- **The shared skill is foreground-only.** `exobrain-persist` step 4 gives one
  command and says Claude Code and Codex sessions, interactive ones included,
  run it to completion and report the change complete only once the PR has
  merged. An authoring finding blocks and the session fixes it.
- **The background rule lives in the OpenClaw sidecar.** `OPENCLAW.md` §
  Persisting from a chat turn carries the whole `--detach` rule for a turn
  answering a channel message: reply on the commit, say the merge is pending,
  never wait for or poll it; a scheduled session lands in the foreground.
- **The landing page splits the same way.** `landing.md` has a Foreground lands
  section and an OpenClaw background lands section holding what happens after
  the reply, the sweep's rules (moved out of the skill), and the findings repair.
- **A behavior case guards it.** `interactive-land-to-completion` asks an
  interactive session that calls itself a chat how it would land a workspace
  change; the judge passes only the foreground command, completion after the
  merge, and findings fixed in-session.

## Adapt notes

An instance with another background-capable runtime puts that runtime's rule in
its own sidecar, never in the shared skill. The sweep and the repair job are
scheduled where that runtime runs (the seed uses `crons.json`). Run the behavior
case against every agent the instance connects.
