---
id: 0285
title: Put this checkout's scripts/ on OpenClaw's PATH
date: 2026-12-27
tags: [openclaw, path, connect]
touches_invariant: false
files: [scripts/session-path.sh, scripts/connect-agent.sh, knowledge/exobrain/agents.md, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

Claude and Codex sessions find the checkout's scripts by bare name. OpenClaw's did not: they
ran with the PATH its process was started with, so a skill that names a script failed there
or reached another checkout's copy.

## Pattern

- A connect or relink sets OpenClaw's `tools.exec.pathPrepend` to the checkout's `scripts/`
  directories: the root's first, then each connected scope's, deepest first.
- Entries a person added stay, after them. Another checkout's `scripts/` directories go.
- It is written with the connector's other OpenClaw settings, in the same call, and only when
  the list differs.

## Adapt notes

- The setting belongs to the OpenClaw install, not to a checkout: the last one connected for
  OpenClaw is the one on its PATH.
- An instance that already puts its scripts on OpenClaw's PATH another way drops that way.
- OpenClaw does not apply the setting to commands it runs on a remote node.
