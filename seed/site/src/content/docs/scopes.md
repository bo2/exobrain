---
title: Scopes
description: How an exobrain decides which context loads, for this person, on this machine, in this session.
---

A path that exists only on your laptop is noise on your desktop, and a colleague's preferences are not yours. Scopes decide what applies.

## A scope is a directory

Specifically, a directory containing an `AGENTS.md`. Scopes nest by containment, so the structure is your filesystem.

```
exobrain/
├── AGENTS.md                  ← root: applies to everyone
└── people/
    └── you/
        ├── AGENTS.md          ← you: preferences, projects
        └── hosts/
            └── laptop/
                └── AGENTS.md  ← this machine: paths, local services
```

## Connect a leaf, inherit the chain

You connect the innermost scope that describes your situation: you, on this machine. The agent reads the `AGENTS.md` of that leaf and of every scope that contains it. Which leaves are connected is recorded per machine in a gitignored `.exobrain.json`; with nothing connected, only the root loads.

Where two scopes disagree, **the deepest one wins**: the machine beats the person, the person beats the root. That one rule lets the same repository serve you on three machines and serve other people too, with nobody's context loading in anyone else's session.

## What goes where

Put a thing at the lowest scope where it is true.

| Kind of thing | Scope |
|---|---|
| Conventions everyone follows | root |
| What a team or a household shares | a shared scope, such as `teams/ads/` |
| Your preferences and projects | person |
| This machine's toolchains, local services, and paths | host |
| Private context that must never be committed | a gitignored `local/` scope |

Every tracked scope is visible to anyone with access to the repository. Only `local/` is private, and it joins every session on the machine that has it, with nothing to connect.

A shared scope can contain the people in it, so they inherit it by path. Or people and shared scopes can sit side by side, and each person connects the ones they belong to.

One hard rule: **no absolute home paths, in any scope.** Write `~/…` or an environment variable instead, so the same line works on every machine. The [validator](/quality-gates/) refuses `/Users/<name>/` and `/home/<name>/`.

## One file per agent, where needed

Shared context lives in `AGENTS.md`. What applies to one agent only goes in a sidecar beside it: `CLAUDE.md`, `CODEX.md`, `OPENCLAW.md`. Switching agents leaves the shared part untouched.

## Keep it small

Scoped context loads every session and costs tokens every session. State rules flatly and push explanation into documents read on demand.

## Go deeper

[Scopes](/reference/exobrain/scopes/) and [agents](/reference/exobrain/agents/) in the reference.
