---
id: 0237
title: A chat hands a change that needs verification to a background worker
date: 2026-12-13
tags: [openclaw, landing, verification, chat]
touches_invariant: false
files: [OPENCLAW.md, knowledge/exobrain/landing.md, skills/exobrain-land/SKILL.md, skills/exobrain-tests/behavior/cases/chat-spec-change-to-background-worker]
---

## Problem

A chat turn lands in the background so the reply never waits on the forge. A change
to what agents read unprompted needs a behavior run first, which a chat turn cannot
make, so such a change sat on its branch until someone opened a terminal session to
verify and land it. A person who asks their chat agent to change a rule got "pending"
and nothing after.

## Pattern

- **Commit, start a worker, reply.** For a change the land's verification step
  gates, the chat turn commits it, starts a background agent the chat runtime runs
  apart from the turn, and replies at once that the change is committed and being
  verified, not live.
- **The worker does the attended half.** Given the worktree path and what the person
  asked for, it runs the verification and the foreground land, fixing what it can: a
  failing case, a validator violation, an authoring finding.
- **A decision comes back as a question.** When only the person can decide, the
  worker stops and returns the question as its result. The chat asks it, then starts
  a new worker on the same branch with the answer; the land resumes where it stopped.
- **The result is relayed**: a landed PR, or what stopped it.
- **Everything else is unchanged.** A fact or notes change in a chat still lands
  detached; a scheduled job still leaves a gated change for an attended session; a
  runtime that cannot start a background agent leaves it on its branch.

## Adapt notes

Needs a chat runtime that can spawn a session whose result is announced back to the
chat. The verification costs minutes and real agent usage, so the reply should say
the rule does not apply until the land completes. The sidecar that carries this rule
has no behavior harness of its own; the case that covers it runs the plan through
another agent reading the same rule.
