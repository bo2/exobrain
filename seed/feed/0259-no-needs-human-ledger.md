---
id: 0259
title: Remove the needs-human ledger and the scheduled knowledge read that filled it
date: 2026-12-24
tags: [needs-human, knowledge, jobs, skills, healthcheck]
touches_invariant: false
files: [scripts/needs-human.py, scripts/knowledge-reads-job.py, needs-human.json, knowledge/exobrain/needs-human.md, skills/exobrain-needs-human, skills.json, scripts/exobrain-healthcheck.sh, scripts/knowledge-reads.py, knowledge-reads.json, knowledge/exobrain/knowledge-reads.md, knowledge/exobrain/machinery.md, knowledge/exobrain/scopes.md, knowledge/exobrain/authoring.md, skills/exobrain-audit/SKILL.md]
---

## Problem

The ledger (card 0242) gave what agents could not settle one queue, a skill that asked
from it and a session-start line. A scheduled read (card 0243) filled it with nobody
present. In use the queue was either empty or grew: a person asked at session start
about something raised days earlier, out of its context, does not answer. A list with
no one draining it is the open-questions file in another place (card 0249).

## Pattern

Supersedes card 0242, and the job half of cards 0243 and 0255.

- **Nothing is written down to wait.** A question is settled when it comes up: looked
  up, then asked of the person present, one at a time. With nobody present it goes into
  that run's dated workspace, which nobody is expected to drain, and whatever depends
  on the answer is not done.
- **Removed**: `scripts/needs-human.py`, the root `needs-human.json`, the
  `exobrain-needs-human` skill and its registry row, `knowledge/exobrain/needs-human.md`,
  the healthcheck's two notes, `scripts/knowledge-reads-job.py`, and both unit harnesses.
- **The reader stays.** `scripts/knowledge-reads.py` is still run by the land's conflict
  gate (card 0248), by the knowledge skill on one domain, and by hand. Its `members`
  come from `knowledge-reads.json` alone.
- **The repository audit asks at the end of its run** and carries the answers out
  itself. With nobody present it lists what only a person can settle in its record
  and does none of it.

## Adapt notes

- Before deleting the script, read the instance's ledger (`needs-human.py counts`). Put
  each waiting item to its person in that session or drop it; do not move the items to
  another file.
- An instance that named `members` only in `needs-human.json` moves the list into
  `knowledge-reads.json`.
- `local/needs-human/` is untracked state on each machine. Delete it by hand.
- An instance that never adopted 0242 takes only the audit skill's wording and the
  `members` change.
- A channel that delivered ledger items (a chat message, a digest) loses its source.
  Remove the job that fed it.
