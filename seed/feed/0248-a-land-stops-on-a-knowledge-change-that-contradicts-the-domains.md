---
id: 0248
title: A land stops on a knowledge change that contradicts what the domains say
date: 2026-12-24
tags: [land, knowledge, gates, knowledge-reads]
touches_invariant: false
files: [scripts/domain-conflicts.py, scripts/land.sh, knowledge/exobrain/knowledge-reads.md, knowledge/exobrain/machinery.md, knowledge/exobrain/landing.md, skills/exobrain-land/SKILL.md, skills/exobrain-tests/unit/test-domain-conflicts.sh, skills/exobrain-tests/unit/test-land.sh, skills/exobrain-land/tests/behavior/domain-conflict-goes-to-the-person]
---

## Problem

New material folded into a knowledge domain can disagree with a rule a page already
holds, with a page of another domain, or with itself. The upkeep skill tells a session
never to settle such a conflict silently, and nothing checked that it did not: a
change that states both sides, or the new side only, landed like any other.

## Pattern

An intake gate in the land, the one path every change takes to the default branch.

- **It reuses the change read** of the knowledge reads rather than adding a second
  judge: the lines a branch adds or changes on knowledge pages, read against every
  domain, each flag anchored to real lines and decided by a second call. Whatever the
  read says needs a person blocks the land, printed as the read's own question with
  its answers and the lines on both sides. Findings that share a line are one conflict.
- **A conflict is settled in the pages, not in the gate**: the new line, the old one,
  or neither, until the pages say one thing. The read runs again on the next land.
- **One way past without changing the pages**: a finding dropped by id with a reason
  (`--conflict-settled "<id>: <reason>"`), for a reading error or a past value kept as
  history. The reason is listed in the PR, the claim keeps it across a resumed land,
  and since an id can change between reads, the gate remembers the lines of a settled
  finding while the author still names it.
- **It reads every domain and ignores the pace guard** of the scheduled reads: a
  conflict often lies between two domains, and a land is waited on.
- **It blocks attended and unattended lands alike.** A read that did not answer in
  full stops the land. A machine with no agent CLI the read can call lands the change
  unread, and the PR's gates table says so.
- **A read is kept beside the change it judged**, keyed by the merge base and the
  knowledge tree, so a re-run on unchanged pages calls no model.

## Adapt notes

- Needs the knowledge reads (card 0243) for their change read (`--since`).
- Each read costs model calls: one per changed page plus one or two per flag, bounded
  by `EXOBRAIN_CONFLICTS_BUDGET` and `EXOBRAIN_CONFLICTS_MINUTES`. Cost on a large
  change is unmeasured.
- An unattended land the gate stops has nobody to ask: it waits on its branch.
- The read finds what a changed line says against a line that names the same thing.
  It does not see what a source says that the change left out of the pages.
- The behavior case holds the agent to asking the person rather than dropping a
  finding on its own word.
