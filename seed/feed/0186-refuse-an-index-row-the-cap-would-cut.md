---
id: 0186
title: Refuse an index row a branch writes that the word cap would cut
date: 2026-12-05
tags: [validator, skills, tools, knowledge]
touches_invariant: true
files: [scripts/validate-exobrain.sh, scripts/skills-registry.sh, skills/exobrain-tests/unit/test-index-rows.sh, skills/exobrain-tests/unit/run.sh, knowledge/exobrain/skills.md, knowledge/exobrain/machinery.md]
---

## Problem

A capped index row (card 0185) drops whatever stood past the cap, and the words
that route a task to an entry are as often late in a sentence as early. The cut
is silent: the author never sees the generated index, so an entry quietly loses
the phrase an agent would have matched.

## Pattern

`validate-exobrain.sh` refuses a row the cap would cut, for every row-bearing
file a branch changes: an optional skill's `SKILL.md` (optional in any
`skills.json`, overrides included) — its `summary:` counted whole, else the first
sentence of its description; a tool doc's first sentence (not `README.md` or the
template); a domain README's `summary:` first sentence; a mount's held-domain
description in `mounts.json`. Each refusal names the file, the word count, the
cap, and the fix (write a `summary:`, or shorten the first sentence and carry the
detail in the next). The check compares each row with the merge base, so a row
that already overflowed is refused only once a branch rewrites it, and it skips
under `--repo`, where a mount's own READMEs reach no index. The cap stays the one
constant the renderer uses.

## Adapt notes

This extends the validation contract, hence `touches_invariant`: adopt it after
card 0185 and fix your own long rows in the same change, or the first branch that
touches them is refused. If your skill registry marks tiers differently, keep the
rule "only an entry that has a row is checked".
