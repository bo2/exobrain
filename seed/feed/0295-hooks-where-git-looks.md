---
id: 0295
title: Say so when git does not run the installed hooks
date: 2026-12-28
tags: [connect, hooks]
touches_invariant: false
files: [scripts/connect-agent.sh, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

With `core.hooksPath` set, git ignores `.git/hooks`. The connector installed its hooks there and reported
success, and neither the push check nor the relink after a pull ever ran. It also replaced a hook the person
had written, without a copy.

## Pattern

- Connect names the directory git looks in and prints the command that points this one repository at the
  hooks. It writes nothing into the other directory, which other repositories may share.
- A hook the connector did not write is kept once as `<hook>.before-exobrain`.

## Adapt notes

To run both sets of hooks, call the other directory's hook from the kept copy's place yourself.
