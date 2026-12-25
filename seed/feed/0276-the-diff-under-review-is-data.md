---
id: 0276
title: Give the authoring review the diff as data and only the means to read
date: 2026-12-25
tags: [authoring-review, security, gates]
touches_invariant: false
files: [scripts/authoring-review.sh, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-authoring-review.sh]
---

## Problem

The authoring review put the diff at the end of its prompt, unmarked, and ran the engine with
the person's own settings and MCP servers. A diff can carry text written by someone else, and
a line in it addressed to the reviewer stood where an instruction would.

## Pattern

- The diff sits between markers that carry a random word, is called data on both sides, and
  the verdict is asked for after it.
- A line that asks the reviewer for a verdict or claims an exemption is itself a finding. A
  test or a page that quotes one is not.
- The engine can read the checkout and do nothing else: `claude` gets the file-reading tools,
  confined to the checkout and kept from `.env` files, with no command, network, MCP server
  or personal settings; `codex` keeps its read-only sandbox.

## Adapt notes

The `claude` CLI must know `--restricted`; without it the call fails, and a land waits for a
review that answers. Findings that turn on a file outside the diff, such as a missing test
for a new skill, need the read access, so keep it.
