---
id: 0194
title: Refuse a dead section reference, a knob default beside its name, and a merge subject in a timeline row
date: 2026-12-05
tags: [validation, scripts, persist, authoring]
touches_invariant: true
files: [scripts/section-refs.py, scripts/validate-exobrain.sh, scripts/persist.sh, skills/exobrain-tests/unit/test-cross-refs.sh, skills/exobrain-tests/unit/test-persist.sh, knowledge/exobrain/machinery.md]
---

## Problem

Three slips survive every deterministic gate and get caught, if at all, by a person
or an LLM reviewer reading the diff:

- **A dead section reference.** A doc points at "`skills.md` § Declaration vs
  override" and the heading is later renamed or trimmed away. Nothing breaks; the
  reader just lands on a file without the section the text promised.
- **A knob's default written beside its name.** "`EXOBRAIN_SCRATCH_DAYS` (30)" in a
  doc is a second copy of a number the script owns. The script's default moves, the
  doc's does not, and the doc now states something false with authority.
- **A merge subject as the change's summary.** When a branch merges trunk to resolve
  a conflict before landing, its newest commit is "Merge branch 'main' into …". The
  land script took that subject for the `TIMELINE.md` row and the PR title, so the
  timeline recorded a merge instead of the change.

## Pattern

Refuse each at push, on the lines the branch adds — so nothing already on trunk is
flagged and adopting the check needs no cleanup sweep:

- A resolver (`scripts/section-refs.py`) reads a `§` written right after a file's
  name — backticked, bare, as a Markdown link, or "the `name` skill" — resolves the
  file from the citing file's directory then the repo root (exact spelling, so a
  case-insensitive filesystem does not invent a match), and reports a reference that
  names none of the file's headings or bold/italic labels. Matching is forgiving
  where prose is: case and punctuation aside, a prefix at a word boundary counts
  either way, and a heading's leading number is optional. A path that resolves to
  nothing is left alone.
- A knob name (`EXOBRAIN_*`, `PERSIST_*`) followed by its number — `(30)`, `, 30,`,
  `defaults to 30` — is refused; `NAME=value`, a usage, passes. Name the knob; the
  script owns the value.
- A new `TIMELINE.md` row whose summary is a merge subject is refused, and the land
  script reads subjects with `--no-merges` wherever it takes one for a timeline row
  or PR title.

Point-in-time records (workspaces, feed cards, an adoption ledger) and test fixtures
are exempt from the first two: they cite what was.

## Adapt notes

Run the resolver over the whole tree once when adopting (pipe `grep -n '§'` of each
tracked markdown file into it) and repoint what it finds — the gate itself only sees
added lines. An instance whose knobs use another prefix extends the name pattern; one
whose timeline rows have another column layout adjusts the row pattern.
