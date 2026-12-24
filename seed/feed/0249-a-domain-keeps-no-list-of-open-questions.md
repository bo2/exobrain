---
id: 0249
title: A domain keeps no standing list of open questions
date: 2026-12-24
tags: [knowledge, authoring, open-questions, validation]
touches_invariant: true
files: [knowledge/exobrain/authoring.md, knowledge/exobrain/domains.md, knowledge/exobrain/grill.md, scripts/validate-exobrain.sh, scripts/authoring-review.sh, skills/exobrain-knowledge, skills/exobrain-audit/SKILL.md, skills/exobrain-audit/briefs/fixer.md, skills/exobrain-tests/unit/test-open-questions-frozen.sh]
---

## Problem

Each knowledge domain kept an `open-questions.md` that agents were told to add to and
that nobody emptied. The lists grow for months; a good share of the items are things
an agent could have checked, and some are not questions at all. The authoring rule
told agents not to resolve a contradiction and to file it instead, so the file was
also the easy way to get a disputed change landed.

## Pattern

Supersedes the filing half of card 0212.

- **The rule is reversed.** A domain keeps no list of what is unknown or disputed. A
  page states what its sources show; a line that only records remaining work is not
  written. A statement nobody checked is written neither as a fact nor as a task: the
  page is narrowed to what was read.
- **A contradiction is settled, not recorded**: by what the sources are (code over a
  page about it, later dated statement over earlier, owner over copy), else by the
  person present, asked one question at a time. With nobody present, a new disputed
  statement is left out and lines already on the pages stay as they are.
- **What a run cannot settle goes into that run's dated workspace**, never into the
  domain. Every mode of the knowledge skill and the audit's fixer brief send it there.
- **A deterministic check for the files**: the validator refuses a line a branch adds
  to an `open-questions.md` outside `workspaces/`, and a new such file. Deleting an
  item passes.
- **A judged class for the pages**: the authoring review flags an added line in a
  knowledge page that only records work not done ("not checked", "to be decided"),
  and never asks for the unchecked claim to be written as plain fact.
- **Existing files are frozen, not deleted.** The modes still read them and delete an
  item once a page answers it.

## Adapt notes

- `touches_invariant`: the validator gains a refusal. A branch that was adding to an
  open-questions file stops at the push until the item is settled or moved to a
  workspace.
- An answer a person keeps against contrary evidence is still written, attributed
  ("per the curator, despite X"): a fact a reader acts on, not a question waiting.
- Stating an open point on its page with a date is the same list in another place.
- Cleaning up the existing files, and what still points at them (the curate mode's
  backlog session, the check mode being shown the file), is separate work.
- The review's new class is unmeasured: how often it flags a sound line is unknown
  until it has run on real changes.
