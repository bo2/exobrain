---
id: 0187
title: Write an index row's path once per group instead of once per row
date: 2026-12-05
tags: [connect, skills, tools, knowledge, mounts, context]
touches_invariant: false
files: [scripts/skills-registry.sh, scripts/connect-agent.sh, skills/exobrain-tests/unit/test-connect-agent.sh, skills/exobrain-tests/unit/test-mounts.sh, knowledge/exobrain/skills.md, knowledge/exobrain/mounts.md]
---

## Problem

Each index was a three-column table repeating a path per row that differs only
by the row's name (`skills/<x>/SKILL.md`, `tools/<x>.md`,
`knowledge/<x>/README.md`). The repetition and the table markup cost tokens on
every session and carry nothing the name does not already say.

## Pattern

Rows render as `- <name>: <row>` lines grouped under the path they share, written
once in backticks with `<name>` where each row's name goes:

```
`skills/<name>/SKILL.md`
- exobrain-authoring-audit: Audit a doc/spec against its readers before it lands — the heavy reader-lens tool.
- exobrain-evolve: Evolve this exobrain by adopting framework improvements from the canonical seed.
```

One renderer (`index_render`) serves all three indexes. It finds the name as a
whole path component or its stem (`<name>.md`, an external skill's
`<name>.<owner>`), so each scope's skills or tools form their own group, and a
row whose path does not hold its name — a domain whose frontmatter `name` differs
from its directory — keeps its path inline ahead of the groups. A mount's section
lists its held domains by bare name under the mount's heading, with the
checkout's README path relative to the instance when the checkout sits inside it.
Each index header says how to rebuild a path. No table means no pipe escaping.

## Adapt notes

Grep for anything that parses the generated index files (tests, A/B tasks that
grade a path the agent names) and move it to the new shape. An instance whose
mount rows were namespaced `<mount>/<domain>` drops the prefix: the section
heading names the mount.
