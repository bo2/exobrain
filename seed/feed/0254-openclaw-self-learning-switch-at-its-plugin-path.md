---
id: 0254
title: Turn OpenClaw's skill self-learning off at the plugin's config path
date: 2026-12-24
tags: [openclaw, connector]
touches_invariant: false
files: [scripts/connect-agent.sh, knowledge/exobrain/agents.md, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

The connector turned the Skill Workshop's autonomy off at
`skills.workshop.autonomous.mode`. Current OpenClaw rejects that path: the setting lives
under the bundled plugin's entry, and the plugin defaults to `auto` even when its entry
is absent. A connect on a current runtime left self-learning on.

## Pattern

Reconcile `plugins.entries.skill-workshop.config.autonomous.mode` to `off`, writing it
whenever the stored value is anything else, an absent entry included. Never write the old
path.

## Adapt notes

Changes what card 0126 reconciles; `tools.deny` still gains `skill_workshop`. Tested
against a stand-in CLI: check `openclaw config get` on the runtime after the next relink.
