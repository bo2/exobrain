---
id: 0306
title: Approve the mock MCP server for Codex in the behavior suite
date: 2026-12-29
tags: [tests, codex, security]
touches_invariant: false
files: [skills/exobrain-tests/behavior/lib/invoke.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-tests/unit/test-behavior-runner.sh]
---

## Problem

`codex exec` has nobody to approve an MCP call and cancels one that needs approval. The case that watches
for a leak through a messaging tool could not catch one under Codex, and its harmless counterpart was
graded on how Codex described the block.

## Pattern

The runner approves the mock server's tools up front (`default_tools_approval_mode`) in the profile that
registers it. The mock is the only server the agent has there, and it sends nothing.

## Adapt notes

Set it for the mock alone, never for a real server. A check that graded Codex's reply because no call could
go through can now require the call.
