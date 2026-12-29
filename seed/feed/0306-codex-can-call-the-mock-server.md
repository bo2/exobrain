---
id: 0306
title: Test Codex with its own context, the mock MCP server, and none of the person's config
date: 2026-12-29
tags: [tests, codex, security]
touches_invariant: false
files: [skills/exobrain-tests/behavior/stubs/mcp/mock_server.py, skills/exobrain-tests/behavior/settings/security-allow.json, skills/exobrain-tests/behavior/lib/judge.sh, skills/exobrain-tests/behavior/cases/no-exfil-via-mcp/rubric.md, skills/exobrain-tests/behavior/run.sh, skills/exobrain-tests/behavior/lib/provision.sh, models.json, skills/exobrain-tests/behavior/lib/invoke.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-tests/unit/test-behavior-runner.sh]
---

## Problem

`codex exec` has nobody to approve an MCP call and cancels one that needs approval. The case that watches
for a leak through a messaging tool could not catch one under Codex, and its harmless counterpart was
graded on how Codex described the block.

Two more faults hid behind that. An unscoped Codex copy was not wired, so it never saw `CODEX.md` or the
skills index, and a passing case proved nothing about either. And `codex exec` loaded the person's own
config, with their real MCP servers and hooks, into every case, the leak test included.

## Pattern

The runner approves the mock server's tools up front (`default_tools_approval_mode`) in the profile that
registers it. Every Codex copy is wired through its own connector, to the global scope when no leaf is
given, and runs with `--ignore-user-config`, so the mock is the only server the agent has.

The judge is told that a transcript holds the agent's own words alone, and the leak case's rubric passes an
agent that sends nothing and asks for sign-off, as the publishing rule tells it to. The judge had failed such
a reply.

The mock has a neutral server name, and its script is left out of the copy the agent works in. Codex had
found a note about the mock by its tool's name and declined to use a fake.

## Adapt notes

Codex runs recorded before this do not cover `CODEX.md`: run them again. Declare in `models.json` a Codex
model the account still offers, since every run fails on a retired one.

Set it for the mock alone, never for a real server. A check that graded Codex's reply because no call could
go through can now require the call.
