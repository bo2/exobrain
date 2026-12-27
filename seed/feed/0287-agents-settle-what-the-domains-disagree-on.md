---
id: 0287
title: Agents settle what the knowledge domains disagree on, and record it
date: 2026-12-27
tags: [knowledge, conflicts, authoring, land]
touches_invariant: false
files: [knowledge/exobrain/authoring.md, knowledge/exobrain/domains.md, knowledge/exobrain/grill.md, knowledge/exobrain/knowledge-reads.md, knowledge/exobrain/machinery.md, knowledge/harness-engineering/claim-checking.md, scripts/settled-ledger.py, scripts/domain-conflicts.py, scripts/knowledge-reads.py, scripts/land.sh, scripts/authoring-review.sh, scripts/validate-exobrain.sh, skills/exobrain-knowledge, skills/exobrain-audit, skills/exobrain-land/tests/behavior/domain-conflict-settled-by-the-agent, skills/exobrain-tests/unit/test-settled-ledger.sh, skills/exobrain-tests/unit/test-knowledge-reads.sh]
---

## Problem

Two pages could keep disagreeing: with nobody present to decide, both lines stayed and the
disagreement went onto a list. Such lists grow faster than anyone answers them, and a reader
of one page has no sign that another says otherwise.

## Pattern

- Whoever finds a conflict settles it in the same change: by the evidence; else by what is in
  effect; else the disputed statement leaves every page. Before that last step a person who is
  in the session is asked, with the options and what each would change.
- Each conflict settled gets one entry in the domain's `_meta/settled.md`: what was kept, what
  was removed, why, and by whom. The curator can overturn any entry, and marks the ones they
  have read; `scripts/settled-ledger.py` lists the rest. The knowledge reads skip the ledger,
  which quotes statements the pages no longer make.
- A vision or strategy page may keep undecided choices under a heading `Under consideration`,
  each with who holds it and since when. A disagreement about a fact is never parked there.
- A land stopped by the domain conflict gate tells the agent to settle, not to ask.

## Adapt notes

- The scheduled `update` mode (card 0278) still holds what it is not sure of: rule 3's
  removals and changed conclusions wait in an open PR with the wording and the ledger entry
  ready. State that exception where the order is stated, or the two rules contradict.
- Conflicts already listed in a workspace or an open-questions file are settled by the same
  order when the pages are next worked on.
- The behavior cases `unsettled-goes-to-the-workspace` and `domain-conflict-goes-to-the-person`
  test the replaced rule: remove them.
