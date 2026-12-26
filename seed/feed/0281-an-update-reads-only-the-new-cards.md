---
id: 0281
title: List the unsettled feed cards by id, and read only those
date: 2026-12-26
tags: [evolve, feed, ledger]
touches_invariant: false
files: [skills/exobrain-evolve/SKILL.md, skills/exobrain-evolve/scripts/new-cards.py, skills/exobrain-evolve/tests/unit/test-new-cards.sh]
---

## Problem

An instance updating from the seed was told to read every feed card and then drop the ones in
its ledger. The feed only grows, so each update cost more, mostly on cards settled long ago.

## Pattern

- `new-cards.py` compares the cards' ids with the instance's ledger and lists the unsettled
  ones, oldest first. The agent reads those whole, and an older card only when a new one
  names it.
- A ledger line settles a card when it is a table row or a list item that opens with the id,
  adopted and declined alike. An id inside a note settles nothing.
- A ledger or feed that cannot be read stops the update.

## Adapt notes

Check the first list against what you know is settled: a card your ledger records in another
form shows up as new. Give it a row of its own.
