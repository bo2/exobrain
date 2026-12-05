---
id: 0198
title: An unattended land stops on any review finding when a mount is declared, and a gated review fails closed
date: 2026-12-05
tags: [mounts, persist, gates, security]
touches_invariant: true
optional: false
files: [scripts/persist.sh, scripts/authoring-review.sh, scripts/mount-isolation.py, knowledge/exobrain/landing.md, knowledge/exobrain/mounts.md, skills/exobrain-persist/SKILL.md, AGENTS.md, skills/exobrain-tests/unit/test-mounts.sh, skills/exobrain-tests/unit/test-authoring-review.sh]
---

## Problem
An unattended land (detached from a chat turn, or finished by the sweep) turns authoring-review findings into a comment review on the PR and merges. With mounts declared, a finding on a land into the instance may be a mount's material — a private repository's facts written into a tree a wider audience reads — and the merge puts it in history before anyone reads the comment. Deciding by the finding's wording does not help: the reviewer phrases the same leak many ways. The review also degraded open on a land into the instance even when a private mount gates that land, so a machine with no engine (or an engine that timed out) landed material nobody had judged.

## Pattern
- **When any mount is declared, any review finding stops an unattended land into the instance before the push**, whatever its wording. The land stays claimed on its branch; the sweep retries it, and its failing run plus the land's log are what report it. With no mount declared, unattended findings keep going to a PR comment review as before. Attended lands already block on findings.
- **A review that did not answer blocks any land a root gates**, not only a land into a mount. The audience lens carries a `Gated against: <roots>.` line whenever some root gates the land; the authoring review reads it and exits "did not review" (3) instead of degrading open. The deliberate opt-out (`EXOBRAIN_SKIP_AUTHORING_REVIEW=1`) still skips, saying which roots go unjudged.
- On a machine that lands from chat with a mount declared, schedule the sweep: it is the only retry and the only alert.

## Adapt notes
Preserve the gate ordering: the isolation gate and validator first, the review after, the stop before any push. "A mount is declared" means the merged charters (tracked plus any `local/mounts.json`) list at least one mount — check the merged view, not the tracked file's existence. If the instance keys fail-closed on the lens's first line only, add the gated marker rather than matching prose in the lens.
