---
id: 0176
title: The land waits for a PR's required checks before merging
date: 2026-12-05
tags: [persist, landing, forge, scripts]
touches_invariant: false
files: [scripts/persist.sh, skills/exobrain-tests/unit/test-persist.sh, skills/exobrain-persist/SKILL.md, knowledge/exobrain/machinery.md]
---

## Problem

`persist.sh` asks for the squash-merge the moment the PR exists. On a forge whose
branch protection requires status checks, the PR is blocked until they pass, so
that merge is refused. The land reads the refusal as a conflict, merges the
default branch into the branch, pushes (restarting the checks), asks again, is
refused again, and fails — on every PR, for a reason no re-run fixes sooner.

## Pattern

Before each merge, the first and the retry, the land polls the PR's merge state
(`gh pr view <n> --json mergeStateStatus`) while it reads `BLOCKED` or `UNKNOWN`
(not yet computed), bounded by `PERSIST_CHECKS_WAIT_SECONDS` (default 900). Any
other state, or a forge that reports none, goes straight to the merge.

`BLOCKED` also covers a required review that is missing, which no wait clears.
So a PR still blocked at the cap whose merge is refused fails the land at once,
naming an outstanding check or review — no branch sync, since syncing cannot
help. The worktree stays claimed, so a re-run or the sweep finishes it once the
check or review clears.

A unit harness drives it with a fake `gh` that serves a sequence of merge states
and a stub `sleep`: a land that polls through `UNKNOWN`/`BLOCKED` and merges, and
one blocked past the cap that fails without syncing and leaves nothing merged.

## Adapt notes

A forge without a merge-state field skips the wait; the merge's own answer
stands. A repository that requires reviews on every PR will see each attended
land wait out the cap: lower `PERSIST_CHECKS_WAIT_SECONDS` there, and
once a reviewer approves, re-run the land.
