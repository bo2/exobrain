---
id: 0185
title: Give each index entry one capped line, with a hand-written summary where the description runs long
date: 2026-12-05
tags: [connect, skills, tools, knowledge, context]
touches_invariant: false
files: [scripts/skills-registry.sh, scripts/connect-agent.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-knowledge/SKILL.md, skills/exobrain-mounts/SKILL.md, skills/exobrain-persist/SKILL.md, skills/exobrain-tests/SKILL.md, knowledge/exobrain/skills.md, knowledge/exobrain/tools.md, knowledge/exobrain/domains.md, tools/README.md]
---

## Problem

The optional-skills, tools, and knowledge indexes load every session, and each
row carried its source's whole text: a skill's full trigger description, a tool
doc's whole opening paragraph, a domain's whole `summary:`. A skill description
written to route a task can run a hundred words, so a handful of skills cost
more of the auto-loaded budget than the specs around them, and the index headers
spent a paragraph each restating how to read a table.

## Pattern

Each row is one line: the first sentence of its source, cut at a fixed word cap
(one named constant, `INDEX_ROW_WORDS`, 25 in the seed) and marked with ` …` when
cut. A `SKILL.md` may carry an optional `summary:` frontmatter field, used as the
row in place of the description — the description stays the trigger the agent's
skill loader reads, the summary is the line the index shows. Tool docs and domain
READMEs keep their existing sources (the opening paragraph, the `summary:`), each
cut to its first sentence. A mounted domain's charter description gets the same
treatment. The index headers shrink to what the agent needs to act: what the
entries are, read the file before using it, and where to look for one not listed.

The seed's own optional skills whose first sentence ran past the cap carry a
hand-written `summary:`.

## Adapt notes

Choose the cap by what your longest useful row needs; keep it a single constant
so the validator check (card 0186) and the renderer agree. A skill with a
`summary:` still needs its `description` — agents that load skills natively read
only that. The sentence split looks for `.`/`!`/`?` before a capital, so a
description that runs on with lowercase mode lists ("one skill, four modes.
create: …") stays one sentence: give it a `summary:`.
