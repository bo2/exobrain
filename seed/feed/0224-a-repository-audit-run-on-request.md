---
id: 0224
title: A repository audit, run on request — a mechanical pass, a reading pass by area, fixes in order
date: 2026-12-13
tags: [skills, audit, maintenance, workspaces]
touches_invariant: false
files: [skills/exobrain-audit, skills.json, knowledge/exobrain/machinery.md, skills/exobrain-tests/SKILL.md, seed/skills/create-instance/SKILL.md]
---

## Problem

The validator refuses what a rule can name at push time. It does not see a statement
that code or a newer page now contradicts, a topic written in two places, a skill
whose reason is gone, or a question answered elsewhere. That content accumulates, and
an agent asked to "check what is stale" improvises a different audit every time —
often re-reporting what the validator already covers, and acting on a subagent's
mistaken finding.

## Pattern

An optional skill, `exobrain-audit`, with a fixed procedure:

1. **Mechanical pass** — `scripts/mechanical.sh` prints, without a model, what the
   existing checks say (validator, skills registry, code references) and the counts
   the reading starts from: workspaces by status, open ones with no commit for 30
   days, the heaviest, and open pull requests idle for 30 days. A check the instance
   lacks is named and skipped; the script writes nothing.
2. **Reading pass** — one read-only subagent per area (framework, other skills,
   scopes and tool docs, knowledge domains, workspaces), each told what was retired
   since the last audit, to verify against code or a newer page, to cite file and
   line, and to write its full report under `tmp/`.
3. **Verify before acting** — a report states a mistake as firmly as a finding. The
   skill lists where reports go wrong: a path relative to its skill or scope, a
   sub-operation taken for a missing command, a fixture's made-up path, a stale
   clone, a history file that records what was.
4. **Act in order** — what needs no judgment; what code or a newer page settles; what
   nothing settles, as a dated open question; what only the owner decides, one
   question at a time with a recommendation. Each logical change is its own land.
5. **Record** — a workspace with what landed, what waits, and where the reports were
   wrong.

## Adapt notes

The skill is declared `optional`, so it costs one index row; its proof is the unit
harnesses for both scripts and a behavior case that a request to check the
repository's state reaches the skill. The pull-request section uses `gh` inside the
checkout — an instance on a forge `gh` cannot reach swaps in its own client or lets
the section skip. Cut the reading areas from what your instance holds.
