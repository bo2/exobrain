---
id: 0238
title: Keep prose true with a model as judge — the claim-checking doctrine
date: 2026-12-14
tags: [harness-engineering, knowledge, judges]
touches_invariant: false
files: [knowledge/harness-engineering/claim-checking.md, knowledge/harness-engineering/README.md, knowledge/harness-engineering/failure-modes.md, knowledge/harness-engineering/adversarial-verification.md, knowledge/harness-engineering/orchestration.md, knowledge/harness-engineering/behavioral-testing.md, knowledge/harness-engineering/eval-loops.md]
---

## Problem

The harness-engineering domain said how to judge an agent's behavior, but not how to
keep a body of prose true with a model as the judge. That gap shows wherever agents
answer from written pages: contradictions between pages, statements that say more than
their source, conclusions that run past their evidence, and what is missing.

## Pattern

A new `claim-checking.md` page:

- the whole view before retrieval;
- what the judge is shown, and never shown;
- sentences that argue are judged against what they lean on;
- what to expect from the answers;
- what code keeps;
- what a person settles.

New entries elsewhere:

- **Failure modes:** the widening review, the watched folder, the busy job.
- **Verification:** break the tool to test its tests; recount without the code.
- **Orchestration:** a single call priced against a subagent; parallel builders share a machine; the orchestrator is never the relay.
- **Behavioral testing:** a fixture too clean proves nothing.
- **Eval loops:** mine the labelled set from history; adjudicate the extra flags.

## Adapt notes

Doctrine only; copy as is. Point its resident-implementation line at whatever the
instance uses to check its domains.
