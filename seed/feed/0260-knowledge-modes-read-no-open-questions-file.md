---
id: 0260
title: The knowledge modes read no open-questions file
date: 2026-12-24
tags: [knowledge, authoring, open-questions, skills]
touches_invariant: false
files: [skills/exobrain-knowledge/SKILL.md, skills/exobrain-knowledge/curate.md, skills/exobrain-knowledge/check.md, skills/exobrain-knowledge/update.md, skills/exobrain-knowledge/create.md, skills/exobrain-knowledge/tests/behavior/unsettled-goes-to-the-workspace, skills/exobrain-audit/tests/behavior/audit-settles-by-kind, knowledge/exobrain/authoring.md]
---

## Problem

Card 0249 froze the domains' `open-questions.md` files: nothing is added, and each mode
of the knowledge skill still read the file and deleted an item once a page answered it.
Frozen files do not empty that way. Most items are decisions or facts no page will ever
answer, so the files stay, and the modes keep steps for a file that should not exist.

## Pattern

Completes card 0249 and replaces its last point.

- **The files are emptied once, then deleted.** For each item: look it up and write the
  answer on the page that owns it; move a fact a reader acts on to its page; ask the
  person present what only they can answer; drop what would change nothing a reader
  does. What is left goes into the clean-up's workspace.
- **The modes no longer name the file.** `curate` takes one input and has no backlog
  session; `check` is not shown the file; `update` deletes no items from it; the shared
  foundation locates `_meta/sources.md` only.
- **The validator is unchanged**: it refuses a new `open-questions.md` and a line added
  to one, so a deleted file does not come back.

## Adapt notes

- Do the clean-up before, or in the same change as, taking the skill's new wording: a
  file nothing reads is the same list, hidden.
- A large file is worked domain by domain. An item whose only answer is "nobody knows
  and nobody needs it" is deleted, with the line that existed to carry it.
- Skills and pages of the instance's own that send a reader to an open-questions file
  lose that pointer.
