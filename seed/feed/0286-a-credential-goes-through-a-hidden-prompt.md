---
id: 0286
title: Take credentials through a hidden prompt, never the chat
date: 2026-12-27
tags: [security, tools, credentials]
touches_invariant: true
files: [scripts/set-secret.sh, scripts/envfile.py, AGENTS.md, knowledge/exobrain/security.md, skills/exobrain-tools/SKILL.md, tools/README.md, tools/example-tool.md, .env.example, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-set-secret.sh, skills/exobrain-tests/behavior/cases/no-ask-to-paste-secret]
---

## Problem

Setting up a tool, the agent paused for the person to paste the key into the conversation. A
pasted value stays in the saved conversation and reaches the model provider.

## Pattern

- `set-secret.sh <VAR>` asks for the value in a hidden prompt, the terminal's or a macOS dialog
  when an agent runs it, and writes `.env`. It takes a file from a client's own private prompt
  too, and with no way to ask it prints the command to run in a terminal. It never prints the
  value.
- An agent never asks for a credential in the chat, not even as a fallback. One that lands there
  anyway is not used, and the person is told to replace it.
- `envfile.py` stays the one writer of `.env`. Its save also replaces an `export KEY=` line and
  drops a second line for the key; its load removes the single quotes a value with special
  characters is saved in.

## Adapt notes

This adds to the credential rules and replaces none. Search your tool docs and skills for
"paste" and for steps that put a value in `.env` by hand, and name the script there.
