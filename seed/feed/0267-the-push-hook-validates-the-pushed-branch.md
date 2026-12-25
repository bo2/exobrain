---
id: 0267
title: Validate the branch being pushed, not the one the push was typed in
date: 2026-12-25
tags: [hooks, validator, security]
touches_invariant: true
files: [scripts/connect-agent.sh, skills/exobrain-tests/unit/test-connect-agent.sh, knowledge/exobrain/machinery.md]
---

## Problem

The pre-push hook ran the validator on the current checkout. Pushing another branch by name
from the main checkout validated main and sent the branch, so the secret scan and a scope's
own leak scan never read what left the machine.

## Pattern

The hook reads which refs are pushed and runs the validator in the checkout that holds each
branch. A branch checked out nowhere is refused, with how to check it out. A tag passes when
its commit is already published or some checkout stands at it.

## Adapt notes

Extends the validation contract and drops no check. Git gives a hook its own `GIT_DIR`:
unset git's local variables before reading another checkout, or every read answers for the
first. Connected checkouts get the hook at their next relink.
