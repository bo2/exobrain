---
id: 0289
title: List the programs an exobrain relies on, and name the ones that are behind
date: 2026-12-27
tags: [software, versions, healthcheck, tools]
touches_invariant: false
files: [software.json, scripts/software.py, scripts/exobrain-healthcheck.sh, scripts/validate-exobrain.sh, scripts/land.sh, scripts/connect-agent.sh, scripts/mount-isolation.py, knowledge/exobrain/tools.md, knowledge/exobrain/machinery.md, skills/exobrain-evolve/SKILL.md, skills/exobrain-land/SKILL.md, skills/exobrain-tests/unit/test-software.sh]
---

## Problem

The scripts and tools of an exobrain fail in odd ways on a program older than the one they
were written with, and nothing said which version that was. A package run as
`npx <package>` has the opposite fault: it takes whatever was released last, or an old copy
from the cache, and it may hold logins.

## Pattern

- `software.json` lists each program with the version it was tested with, or the minimum
  something needs, and where it comes from: npm, npx or Homebrew. A connected scope can add
  its own list, and the deeper entry wins.
- The session-start healthcheck names what is behind and the command that updates it.
- Updating at session start is off until the person turns it on for the machine. Then it
  covers npm and npx only, installs exactly the listed version, and runs only from the main
  checkout, since a worktree's list may not have been reviewed.
- An update counts as done only when the program reports the new version and starts.

## Adapt notes

- `software.json` belongs to the instance. Copy the seed's once, add the instance's own
  programs, and from then on take single entries from a card, never the file.
- The seed lists only what the framework needs: git, gh, jq and gitleaks.
- Replace each bare `npx <package>` in the instance's scripts with
  `scripts/software.py spec <name>`.
