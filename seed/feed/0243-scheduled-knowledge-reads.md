---
id: 0243
title: Scheduled reads of the knowledge domains into the needs-human ledger
date: 2026-12-14
tags: [knowledge, jobs, needs-human]
touches_invariant: false
optional: true
files: [scripts/knowledge-reads.py, scripts/knowledge-reads-job.py, scripts/usage-windows.claude.sh, knowledge-reads.json, knowledge/exobrain/knowledge-reads.md, knowledge/exobrain/machinery.md]
---

## Problem

The check mode needs someone to ask for it. Between requests, contradictions,
overstated lines and gaps pile up in the domains unseen.

## Pattern

`scripts/knowledge-reads.py` reads the domains and writes what it finds to an outbox.
Within one run it settles what the pages themselves settle. Everything else becomes a
fix or a question with choices; it edits no page.

`scripts/knowledge-reads-job.py` is one routine read for a scheduler. It reads the
ledger's skip list first, researches each question in the repository before asking,
and fills the needs-human ledger (card 0242).

Bounds:

- `--budget` and `--minutes` cap a run.
- An opt-in `pace` holds spending to the account's usage windows. It reads them with
  `scripts/usage-windows.claude.sh`, which reads the Claude login from the macOS
  keychain at run time and calls an undocumented endpoint.

Optional: it is new, large, and spends model calls on a schedule.

## Adapt notes

Requires card 0242. Leave `pace` unset unless reading the stored login and an
undocumented endpoint is acceptable on that machine.
