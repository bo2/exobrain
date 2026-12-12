---
id: 0214
title: A land checks the connection, needs a review that answered, and marks its commit
date: 2026-12-12
tags: [persist, landing, authoring-review, branch-protection]
touches_invariant: true
files: [scripts/persist.sh, scripts/authoring-review.sh, scripts/exobrain-healthcheck.sh, knowledge/exobrain/landing.md, knowledge/exobrain/machinery.md, skills/exobrain-persist/SKILL.md, skills/exobrain-tests/unit/test-persist.sh, skills/exobrain-tests/unit/test-authoring-review.sh, skills/exobrain-tests/unit/test-healthcheck-connection.sh, skills/exobrain-tests/unit/test-mounts.sh]
---

## Problem

The land's gates held only for changes that came through `persist.sh`. A PR merged
from the forge's web UI, a push with `--no-verify`, or a push from a clone without the
hooks reached trunk ungated. And with no engine on the machine the authoring review
degraded open, so a land could pass a review that never happened.

## Pattern

- **Connected agent first.** Before any gate, `persist.sh` runs
  `exobrain-healthcheck.sh --connection`: only the setup and connection checks, exit
  1 when exobrain is not set up, no agent is connected, or an agent's links are
  stale.
- **A review that answered.** On a land into this instance, `persist.sh` runs the
  authoring review `--required`. A review that did not happen (no engine, an error, a
  timeout, an empty answer, or `EXOBRAIN_SKIP_AUTHORING_REVIEW=1`) exits 3 and stops
  the land.
- **The land status.** After every gate passes and before the merge, the script posts
  the `exobrain/persist` commit status on the PR's head commit, and posts it again on
  the new head after a sync merge. Make trunk's protection require that status, and
  only a land through the script can merge. Posting it by hand is the deliberate way
  around.

## Adapt notes

The status needs the forge's commit-status API (`gh api …/statuses/<sha>`) and a
branch-protection rule naming the context; without the rule it is a harmless marker.
`--required` means a machine with no review engine cannot land into the instance, so
check that every host that lands has `claude` or `codex` installed. Test fixtures
that run the real `persist.sh` need a connect marker and a review engine that
answers. A land into a mount keeps the mount's own review rule.
