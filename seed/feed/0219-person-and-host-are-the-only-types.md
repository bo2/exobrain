---
id: 0219
title: Person and host are the only scope types, and local/ joins every chain
date: 2026-12-12
tags: [scopes, connector, local, security]
touches_invariant: true
files: [scopes.json, scripts/skills-registry.sh, scripts/connect-agent.sh, knowledge/exobrain/scopes.md, knowledge/exobrain/entities.md, knowledge/exobrain/skills.md, knowledge/exobrain/tools.md, tools/README.md, AGENTS.md, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

`scopes.json` declared `group` and `team` types that no code acted on, so readers
assumed a team scope behaved differently from a household or project scope. The
private `local/` scope joined a chain only when listed in `connected_scopes`. A
checkout that never listed it silently skipped `local/`'s context and its validator
hook, which is usually the private leak scan, so a push could carry what that hook
exists to stop.

## Pattern

- **Two types, read only by the connector.** Person (`people/<id>/`) and host
  (`hosts/<machine>/` inside a person scope) let the connector name-match a handle and
  a machine and take the self id for skill ownership. Every other scope (a team, a
  household, a project) is an untyped directory with an `AGENTS.md`.
- **Both layouts, as before.** A person scope nested in a shared scope's directory
  inherits it by path; people and shared scopes side by side join many-to-many by
  connecting. Nothing new in the resolver: it already unions every connected chain.
- **`local/` auto-joins.** Whenever `local/AGENTS.md` exists, the scope chain includes
  `local/`, as it does `seed/` on the seed. The first-run wizard creates
  `local/AGENTS.md` and leaves `local/` out of its menu.
- **One "where things go" table** in `entities.md`: global, shared scope, person,
  host, `local/`. `scopes.md` points to it.

## Adapt notes

Drop `group` and `team` from `scopes.json`; directories named `groups/` or `teams/`
keep working as untyped scopes. After adopting, relink (`connect-agent.sh <agent>
--relink`) so `local/AGENTS.md` joins the agent's context. If the instance has a
`local/` without an `AGENTS.md`, add one, or its hook stays out of the chain.
