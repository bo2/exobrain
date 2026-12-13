---
id: 0235
title: Read the OpenClaw config once per reconcile, not once per key
date: 2026-12-13
tags: [openclaw, connector, performance]
touches_invariant: false
files: [scripts/connect-agent.sh, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

The connector's runtime-config step fetched each value it reconciles with its own
`openclaw config get`. Every call starts the runtime and makes a gateway round-trip,
seconds apiece on a busy agent host, so the relink that follows each pull sat on that
step for a minute or more — and the step gains keys with every card.

## Pattern

- **One read.** `openclaw config file` names the config file; the connector parses it
  once with `jq` and takes every value from that copy.
- **Fallback kept.** When the command is missing or the file is not strict JSON, each
  key is fetched with its own `config get`, as before.
- **`getpath`, not `//`.** A stored `false` must read as `false`: an alternative
  operator turns it into `null` and the key is rewritten on every relink.
- **One write.** All changes still go through a single `config set --batch-json`.

## Adapt notes

A fake CLI in a test harness needs to answer `config file`. Two cases pin the
behavior: the one-read path makes no `config get` call, and the fallback reconciles
the same.
