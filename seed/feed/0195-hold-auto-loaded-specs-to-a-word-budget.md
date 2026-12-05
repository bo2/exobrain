---
id: 0195
title: Hold auto-loaded specs to a word budget set in scopes.json, and name the auto-loaded total
date: 2026-12-05
tags: [validation, scopes, healthcheck, specs]
touches_invariant: true
files: [scripts/validate-exobrain.sh, scripts/exobrain-healthcheck.sh, scopes.schema.json, knowledge/exobrain/scopes.md, skills/exobrain-tests/unit/test-spec-budget.sh, knowledge/exobrain/machinery.md]
---

## Problem

Keeping auto-loaded specs tight (`knowledge/exobrain/writing.md` § Specs) is a
rule every reviewer agrees with and no gate enforces. Each `AGENTS.md` and sidecar grows a sentence at a time, every
sentence is paid for in every session of its scope, and nobody notices until a
deliberate trim — which then has to fight the next round of growth.

## Pattern

Give the convention numbers, kept where the scopes are described: an optional
`budgets` block in `scopes.json` — `spec_words_root` (a root `AGENTS.md` or
sidecar), `spec_words` (any other scope's), `spec_words_for` (one file's own,
winning over both), `context_words` (an agent's whole auto-loaded surface). An unset
key falls back to the reading script's default (1500 at the root, 400 elsewhere,
4000 total, in the seed).

- The validator refuses a branch that **changes** a spec past its budget — an
  unchanged file over budget is grandfathered — and the refusal names the budget and
  where it was set (`budgets.spec_words in scopes.json`, or "the default" and the key
  that would change it), so the fix is either a trim or a deliberate, reviewable
  budget raise.
- The validator shape-checks the block: known keys only (a misspelt key would
  silently leave the default in force), positive whole numbers.
- The healthcheck walks each connected agent's surface — for Claude every file the
  root and generated `CLAUDE.md` reach by `@-import`, each counted once; for Codex the
  generated override — and names the total with a token estimate once it passes
  `context_words`. Advisory, like the rest of the healthcheck.

## Adapt notes

Measure the instance's specs before adopting: a scope that legitimately needs more
gets a `spec_words_for` entry in the same change, not a raised global default. An
instance whose agents load other generated files counts them in the walk; the
validation-contract change is the new refusal, so `touches_invariant`.
