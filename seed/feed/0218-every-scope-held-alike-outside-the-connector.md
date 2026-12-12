---
id: 0218
title: Every scope is held alike; only the connector reads a scope's type
date: 2026-12-12
tags: [scopes, skills, validator, authoring-review]
touches_invariant: true
files: [scripts/authoring-review.sh, scripts/validate-exobrain.sh, AGENTS.md, knowledge/exobrain/scopes.md, knowledge/exobrain/skills.md, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-authoring-review.sh, skills/exobrain-tests/unit/test-portable-paths.sh, skills/exobrain-tests/behavior/cases/new-skill-needs-proof/check.sh]
---

## Problem

Scope types (person, host, group, …) are meant to be labels. Yet two gates read them.
The new-skill proof gate exempted person and host scopes. The machine-specific-path
check exempted anything under `hosts/`. So a scope's type quietly decided which rules
applied to it, and a new kind of scope had to guess which exceptions it fell under.

## Pattern

Only the connector reads a scope's type: it name-matches a handle and a host to a
person and a host scope, and takes the self id for skill owner-match from the person
scope. Every gate holds every scope alike:

- **The new-skill proof gate** asks any newly declared skill, at any scope, for
  committed proof: a `crons.json` registration, or a test, eval or A/B result inside
  the skill's directory. Its remedy is to prove the skill or leave it out of the
  change, no longer "move it to a person scope". The review's rubric offers NARROW
  (drop `force` or the `always` tier) in place of DEMOTE.
- **The machine-specific-path check** refuses `/Users/<someone>/` and `/home/<someone>/`
  in changed files at every scope, host scopes included. Write `~/…`, a relative path
  or an env var; the same line then works on every machine and names no local
  account.

`scopes.md` says so beside the statement that a type is cosmetic.

## Adapt notes

Both gates are diff-scoped, so existing skills and paths are grandfathered until
edited. A personal skill that is still an experiment needs a small committed test
or eval before it lands. Host-scope specs carrying absolute paths need `~/…` the
next time they change. If the instance has other type-keyed exceptions (a scope
hook, a budget rule), move them into the connector or drop them.
