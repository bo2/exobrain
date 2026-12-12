---
id: 0217
title: Report the code knowledge pages cite that the local clones no longer hold
date: 2026-12-12
tags: [knowledge, code, report]
touches_invariant: false
files: [scripts/code-refs.py, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-code-refs.sh]
---

## Problem

A domain page cites a file or a symbol in another repository. When that code is
renamed or removed, the page keeps pointing at nothing, and no gate can see it: the
code lives outside the exobrain.

## Pattern

An on-demand report, never a gate. `scripts/code-refs.py` reads the knowledge pages,
takes each backticked path with a code or config extension (and the
"`SYMBOL` in `path`" form), and checks it against the clones under `src/`. A path
counts as found when a clone tracks it exactly or by suffix. A cited symbol must
occur in the found file. Each miss lists the clones it looked in with their last
commit dates, so a stale clone reads as stale. The repository is taken from the
sentence (`Org/repo`, a clone's name), the path's first segment, or the domain's
`sources.json` github source. A repository with no clone here is "not checked", not
missing.

## Adapt notes

The not-read and not-judged lists are what keep it quiet: this repo's own paths, URLs,
globs, placeholders, fenced blocks, `_raw/`, history files, and lines that say the code
is gone on purpose. If the instance names its clones directory differently, point
the script there.
