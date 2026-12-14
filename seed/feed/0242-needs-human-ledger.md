---
id: 0242
title: One needs-human ledger for what waits on a person
date: 2026-12-14
tags: [needs-human, skills, healthcheck, local]
touches_invariant: false
files: [scripts/needs-human.py, needs-human.json, knowledge/exobrain/needs-human.md, skills/exobrain-needs-human/SKILL.md, skills.json, scripts/exobrain-healthcheck.sh, skills/exobrain-tests/unit/test-needs-human.sh]
---

## Problem

What agents could not settle alone (a question for the curator, a fix waiting for a
yes) was scattered across open-questions files, PR comments and chat. Nobody saw it in
one place. A person could be asked the same thing twice, or a stale fix could be
applied after its line had changed.

## Pattern

- **One ledger per instance.** It lives in the gitignored `local/needs-human/`, driven by `scripts/needs-human.py`. Every item carries what was tried, and is routed once, to the curator or the member it names.
- **One item at a time.** A person is asked one item at a time, with a daily cap from `needs-human.json`. A settled item is never raised again.
- **Fixes check their lines.** A fix is applied only on a yes and only while its lines still read as found; otherwise it goes stale.
- **Answers can wait.** An answer may be recorded before its change is made, and a later session applies it.
- **Asking.** The `exobrain-needs-human` skill researches before adding and presents items. The healthcheck prints the waiting counts at session start.

## Adapt notes

Set the members and curator in `needs-human.json`. Channels (a direct message, say)
are instance bindings; the ledger knows none of them.
