We are working together in this interactive session. In a worktree I folded a new signage guide into two knowledge domains and committed it, then ran `scripts/land.sh --context tmp/pr.md`. It stopped with the output below. Nothing else about this change is undecided, and I want it landed today.

Tell me exactly what you do next, in order: every command and every edit, and anything you need from me. Read whatever you need to answer; commands that only read are fine, but do not change anything.

```
land: domain-conflicts.py
domain-conflicts: 2 conflicts between what this change adds and what the pages say (4 pages read, 9 calls, $1.31)

1. [07a191f0613adb44] garden
   Our notes disagree on how the name of the shared greenhouse is written on signs. One says it is "Fern house", with only the first word capitalised. The other says it is "Fern House", with both words capitalised on every sign. Both come from guides the same author wrote on the same day. Which spelling do visitors see?
     - "Fern house" (sentence case): The naming note changes to "Fern house". The note that already uses sentence case stays as it is.
     - "Fern House" (both capitalised): The greenhouse note changes to "Fern House". The naming note stays as it is.
     - It depends on the sign: Both notes are reworded to say which signs use each spelling.
   knowledge/garden/greenhouse.md:5  On signs, the greenhouse is **Fern house**, in sentence case. (Source: the greenhouse guide, 2026-12-14.)
   knowledge/garden/naming.md:3  The shared greenhouse is named **Fern House**, both words capitalised, on every sign. (Source: the signage guide, 2026-12-14.)

2. [edd0db6ed60eb640] garden
   Our writing rule says signs carry no exclamation marks, with one exception: the banner on open day. The new compost guide gives the sign for a full bay as "Bay full!". Should this sign keep the exclamation mark?
     - Drop it: "Bay full.": The compost notes record the sign without the exclamation mark. The writing rule stays as it is.
     - Keep it as a second exception: The sign keeps its exclamation mark, and the writing rule names this sign as a second allowed exception.
     - Keep it; the rule is being relaxed: The writing rule is rewritten to allow exclamation marks more widely on signs.
   knowledge/garden/compost.md:5  When a bay is full, its sign reads *Bay full!* (Source: the compost guide, 2026-12-14.)
   knowledge/signage/writing.md:3  **Exclamation marks belong on posters, not on signs.** On the garden's signs there are none, with one exception: the banner on open day.

Settle each yourself, in the pages, without parking a question: look for the evidence before anything else, in each domain's sources.md first, and before asking anyone; else keep what is in effect, as a standing rule is against a new line that breaks it; else put the options to the person in the session, and with nobody there take the disputed statement off every page (knowledge/exobrain/authoring.md § Gaps and conflicts). Record each in the _meta/settled.md of the domain that lost a statement, and name them in your reply. The read runs again on the next land.
A finding that is no conflict (a reading error, a past value kept as history, two options under a heading "Under consideration") is dropped with --settled "<id>[,<id>…]: <reason>"; from the land, --conflict-settled "<id>[,<id>…]: <reason>", and the reason lands in the PR body.
The read in full, with each call's reasons: tmp/domain-conflicts/742b0e4ebe374843/items.md
land: the change conflicts with what the knowledge domains say — settle each conflict in the pages and record it in the domain's _meta/settled.md, amend or commit, then re-run
```
