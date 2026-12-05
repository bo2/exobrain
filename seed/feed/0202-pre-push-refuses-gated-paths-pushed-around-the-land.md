---
id: 0202
title: Refuse a by-hand push of gated paths in the pre-push hook
date: 2026-12-05
tags: [hooks, persist, gates, connect]
touches_invariant: true
files: [scripts/connect-agent.sh, scripts/persist.sh, skills/exobrain-tests/unit/test-connect-agent.sh, skills/exobrain-tests/unit/test-persist.sh, skills/exobrain-persist/SKILL.md, knowledge/exobrain/landing.md, knowledge/exobrain/machinery.md, knowledge/harness-engineering/gates-and-proof.md, AGENTS.md]
---

## Problem

The verification gate lives in the land script, so it binds only lands made
through it. A `git push` and a PR opened by hand carry a spec, a skill, or a script
change to the default branch with no behavior run and no machinery assertion.

## Pattern

The land script exports `EXOBRAIN_LAND=persist`, so every push it makes carries the
mark. The `pre-push` hook the connector installs reads the pushed refs from stdin
and, unless the mark is set, lists the paths each pushed commit changes against the
remote default branch (`<base>...<sha>`, NUL-separated, unquoted). Any path the
gate judges — a spec or sidecar, a `SKILL.md`, a scope's tool doc, a domain README,
root `scripts/` or `skills/`, the registries, Claude's committed settings — refuses
the push, naming the paths and the land command. A push with none of them, a
branch deletion, and a push with no known remote default pass through to the
deterministic validator, which runs and blocks exactly as before.

## Reference (illustration only)

```
Push refused: it changes what agents read or run, which lands only through the verification gate:
  - AGENTS.md
Land it with scripts/persist.sh from the change's worktree (the exobrain-persist skill): it verifies the change, then pushes, opens the PR, and merges it.
```

## Adapt notes

Keep the guard ahead of the validator, and keep the path list in step with what the
land gate judges. Re-run the connector's relink to refresh the hook in existing
checkouts. `--no-verify` still skips every hook; the guard closes the accidental
side door, not a deliberate one.
