---
id: 0201
title: Gate a land's behavior verification by what auto-loads, matched per file on its words
date: 2026-12-05
tags: [persist, gates, behavior-tests, skills, tools, knowledge]
touches_invariant: true
files: [scripts/persist.sh, scripts/skills-registry.sh, skills/exobrain-tests/behavior/run.sh, skills/exobrain-tests/behavior/lib/report.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-persist/SKILL.md, skills/exobrain-repair-findings/SKILL.md, skills/exobrain-tests/unit/test-persist.sh, skills/exobrain-tests/unit/test-behavior-runner.sh, skills/exobrain-tests/unit/test-connect-agent.sh, skills/exobrain-tests/unit/run.sh, knowledge/exobrain/landing.md, knowledge/exobrain/machinery.md, knowledge/exobrain/scopes.md, knowledge/harness-engineering/gates-and-proof.md]
---

## Problem

The land's verification gate demanded a passing behavior run for every
`AGENTS.md`, sidecar, and `SKILL.md` edit, whatever the skill's tier, and voided a
run as soon as any spec differed between the tree it tested and the tree landing.
So an optional skill's body — read only on demand — cost a full run; any passing
run vouched for every spec, whether or not one of its cases exercised it; and a
reflow, a repointed link, or an unrelated spec landing on trunk sent every pending
change back for another run. Meanwhile the text that really auto-loads beyond the
specs — the index rows that route an agent to a skill, a tool, a domain — needed
nothing.

## Pattern

Sort each changed path by what a session reads unprompted:

- **Rule** — the whole text auto-loads: every `AGENTS.md`, Claude or Codex sidecar,
  and the `SKILL.md` of a skill any `skills.json` gives the `always` tier
  (`skill_tiers`: its declaration at home plus every override naming that home).
- **Row** — only an index row auto-loads, so the file is gated when that row
  changed, compared as the index renders it (`index_row`): an optional skill's
  summary, a scope's tool doc's opening sentence, a domain README's `summary:`.
- Everything else — an optional or unlisted skill's body, a tool doc past its row,
  a domain README past its summary — lands on the authoring review alone.

A rule or a changed row needs a passing run that **covers** it: one of its passing,
agent-driven cases sits beside the path (the suite's `cases/` for a root spec,
`<scope>/tests/behavior/` or `<skill>/tests/behavior/` otherwise) or lists it in
`meta.json` `covers` (path globs). The runner records each case's `dir` and
`covers` — the specs beside it by default — in `summary.json`, and discovers skill
cases beside their skill. Coverage is matched **per file on its words**: the run
still covers a path while `rule_text_hash` of its gated text (whole file for a
rule, the row for a row) is the same in the tested tree and the worktree —
whitespace and Markdown link targets ignored, any word change counted — so other
files, landed elsewhere or edited here, never void it. For a row no case can
exercise, `--untested "<reason>"` stands in (never for a rule): the reason lands in
the PR body and rides the claim to the sweep. The machinery assertion is unchanged.

## Adapt notes

Preserve the invariant's direction: anything a session loads unprompted still
needs recorded behavioral proof; only on-demand text moves to the review. Without
`jq` no tier is readable, so a `SKILL.md` is judged a rule (fail closed). Old run
records carry no `covers`, so they cover nothing; re-run after adopting. Keep the
stand-in flag out of skill docs and name it only in the gate's refusal. If your
indexes render rows differently, compare the row through your own renderer.
