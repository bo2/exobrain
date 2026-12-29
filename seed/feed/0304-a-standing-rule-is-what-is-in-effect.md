---
id: 0304
title: Say where the evidence of a conflict is, and that a standing rule holds
date: 2026-12-29
tags: [knowledge, conflicts]
touches_invariant: false
files: [skills/exobrain-knowledge/audit.md, knowledge/exobrain/authoring.md, scripts/domain-conflicts.py, skills/exobrain-land/tests/behavior/domain-conflict-settled-by-the-agent/prompt.md]
---

## Problem

An agent settling a conflict between knowledge pages sometimes asked the person about one the rules
already settle. It missed a source listed only in the domain's `sources.md`, or did not see that "what is
in effect" includes a standing rule. Two instances met this separately; in one the test passed 3 runs of 6.

## Pattern

The settling order, and the message a stopped land prints, say both: read each domain's `sources.md` first,
which can hold a source no page cites, and a standing rule holds against a new line that breaks it.

The `audit` mode says that narrowing an overstated word to what its source shows changes no conclusion, so
it waits for nobody. Codex had held such a rewording for the curator in every run.

## Adapt notes

The behavior case quotes the gate's message, so change the two together.
