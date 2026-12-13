---
id: 0220
title: Call the land by one name — land.sh, exobrain-land, EXOBRAIN_LAND_*
date: 2026-12-13
tags: [landing, naming, compat]
touches_invariant: true
files: [scripts/land.sh, scripts/persist.sh, scripts/connect-agent.sh, scripts/validate-exobrain.sh, skills/exobrain-land/SKILL.md, skills.json, skills/exobrain-tests/unit/test-land.sh, skills/exobrain-tests/unit/test-connect-agent.sh, skills/exobrain-tests/behavior/settings/allow.json, knowledge/exobrain/compat.md, knowledge/exobrain/landing.md, knowledge/exobrain/machinery.md, AGENTS.md, OPENCLAW.md]
---

## Problem

The pages said a change "lands" while everything an agent calls said "persist":
`scripts/persist.sh`, the `exobrain-persist` skill, the `PERSIST_*` knobs, the
`exobrain/persist` status. Two words for one act — an agent told to land a change had
to know the other word to find the script, and a reader met both in one sentence.

## Pattern

One word, everywhere it is an identifier:

| Was | Is |
|---|---|
| `scripts/persist.sh` | `scripts/land.sh` |
| the `exobrain-persist` skill | `exobrain-land` |
| `PERSIST_QUIET_MINUTES`, `PERSIST_STALE_DAYS`, `PERSIST_CHECKS_WAIT_SECONDS` | `EXOBRAIN_LAND_QUIET_MINUTES`, `EXOBRAIN_LAND_STALE_DAYS`, `EXOBRAIN_LAND_CHECKS_WAIT_SECONDS` |
| the `exobrain/persist` commit status | `exobrain/land` |
| `<git dir>/persist-requested` (a land's claim) | `land-requested` |
| `.git/exobrain-persist.lock` | `.git/exobrain-land.lock` |
| `.git/persist-logs/` | `.git/land-logs/` |
| `OPENCLAW.md` § Persisting from a chat turn | § Landing from a chat turn |
| "Auto-persist" in the root spec | "Auto-land" |

A person can still say "persist" to ask for a land: the skill's description keeps the
word.

The old names keep working until 2027-03-13, as one dated shim in the compat ledger:
`scripts/persist.sh` forwards to `land.sh` and says so; an old knob name is read when
the new one is unset; the status goes up under both contexts; the sweep honors an old
claim; a land holds the old lock as well as the new; and the pre-push hook accepts the
push mark `EXOBRAIN_LAND=persist` as well as `land`. Until that date `land.sh` still
sends `persist`, the only value a hook installed before this change accepts — which is
what lets the land that adopts this card push at all.

With the knobs under `EXOBRAIN_*`, the validator's knob-default check reads one prefix.

## Adapt notes

- **Relink.** Skill links and git hooks are per checkout: the main checkout relinks on
  its own pull; run `connect-agent.sh <agent> --relink` on every other connected
  machine.
- **Scheduled jobs.** A `crons.json` entry that runs `scripts/persist.sh --sweep`, and
  any host environment that sets a `PERSIST_*` knob, takes the new name.
- **Branch protection.** If the default branch requires `exobrain/persist`, add
  `exobrain/land` to the required checks and drop the old context before the removal
  date; from then on only the new one is posted.
- **Local names.** Scope specs, instance docs, and permission allowlists
  (`Bash(scripts/persist.sh:*)`) that name the old script or skill.
- **Logs.** A background land now logs under `.git/land-logs/`; earlier logs stay
  where they were written.
- **Shim id.** The seed's row is `0001`; an instance whose ledger already uses that id
  takes its next unused one and renumbers the markers to match.
- A worktree branched before adopting lands through the script it carries; both
  scripts exclude each other through the old lock.
