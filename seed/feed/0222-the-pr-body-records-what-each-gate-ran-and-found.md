---
id: 0222
title: The PR body records what each gate ran and found
date: 2026-12-13
tags: [land, landing, pull-requests, gates]
touches_invariant: false
files: [scripts/land.sh, knowledge/exobrain/machinery.md, skills/exobrain-land/SKILL.md, skills/exobrain-tests/unit/test-land.sh]
---

## Problem

A merged PR showed that a land happened, not what it checked. Whether the isolation
gate ran, whether the review answered or had nothing in scope, which unit harnesses
the change reached, and which machinery the author vouched for were in a terminal
log nobody kept.

## Pattern

- **One row per gate, written as it runs.** `land.sh` collects a row for each
  check — agent connection, mount isolation, validator, authoring review, behavioral
  run, shared machinery, unit suite — with one of four marks: passed, findings (an
  unattended land's, posted as a review), asserted (the author's
  `--machinery-verified`), or not run, with the reason.
- **Long lists fold.** The machinery paths the author vouched for and the unit
  harnesses the runner chose go in `<details>` blocks under the table.
- **Covering runs as a table.** One row per case of each behavioral run that covers
  the change, and one per index row `--untested` stands in for.
- **Bounded and previewable.** A body over the forge's 65,536-character limit is cut
  with a closing note. `--dry-run` prints the body.

## Adapt notes

A row is recorded after its gate passes, so a failed land writes nothing. An instance
with more gates in its land adds a row per gate. Anything that read the old body's
"Behavioral verification" list by its line format reads a table now.
