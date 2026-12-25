---
id: 0274
title: Stop a connect or relink when .exobrain.json cannot be read
date: 2026-12-25
tags: [connect, scopes, healthcheck]
touches_invariant: false
files: [scripts/connect-agent.sh, scripts/skills-registry.sh, scripts/exobrain-healthcheck.sh, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

The connector treated an `.exobrain.json` it could not parse as one that did not exist. The
relink after a `git pull` then wired the machine as a guest: every connected scope dropped
out of the agent's context, and the hook hid the error. Run with flags, the connector said
it had saved the file and had not.

## Pattern

- A config that exists must hold one JSON object whose `connected_scopes` is a list of
  paths. Otherwise every connect and relink stops before its first write and names the fault.
- The message goes to stdout, since the hooks already installed drop stderr.
- The session-start healthcheck reports the file, and its connection check, which a land runs
  first, fails on it.

## Adapt notes

A script of the instance's own that writes `.exobrain.json` must write one object, whole.
