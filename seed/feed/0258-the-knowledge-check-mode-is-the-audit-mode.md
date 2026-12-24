---
id: 0258
title: Name the knowledge skill's check mode audit, and have the repository audit use it
date: 2026-12-24
tags: [knowledge, audit, skills, naming]
touches_invariant: false
files: [skills/exobrain-knowledge/audit.md, skills/exobrain-knowledge/SKILL.md, skills/exobrain-knowledge/tests, skills/exobrain-audit/SKILL.md, knowledge/exobrain/machinery.md, knowledge/exobrain/knowledge-reads.md, knowledge/harness-engineering/claim-checking.md]
---

## Problem

The mode that reads a whole domain for what no longer holds (card 0239) was called
`check`, a word the framework already uses for the validator's checks, the healthcheck
and a ledger command. A person who wanted a domain audited looked for "audit" and did not
find it. The repository audit (cards 0224, 0244) had reading rules of its own for the
knowledge domains and only named the ones that needed the mode.

## Pattern

- **The mode is `audit`**: `check.md` is `audit.md`, and the skill's rows, description and
  tests follow. "Check whether a domain still holds" still reaches it.
- **One procedure audits a domain.** The repository audit gives each knowledge domain to
  one subagent that follows the mode's sizing and reading steps. The lead checks sources,
  verifies and settles, since a reader starts no agents.
- **Scope decides the skill.** One domain goes to the mode; the repository goes to
  `exobrain-audit`, whose description says so. The routing A/B holds a task for each.

## Adapt notes

A rename with no shim: a mode is named only in prose and links. Search for the old file
name and for "check mode". An instance without the repository audit takes the rename alone.
Reading each domain whole on the production model costs more than the grouped reading it
replaces; the audit takes only domains changed since the last one.
