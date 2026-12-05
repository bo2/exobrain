---
title: Compounding knowledge
description: What an exobrain is for. Everything a team learns lands in one repo its agents read, and it adds up.
---

An exobrain is a git repository of markdown that your agents load at the start of every session. Its main effect is simple: what you and your team learn stops evaporating. It lands in one place, every agent reads it, and it adds up.

## Out of the box

A bare agent is capable and forgetful in the ways that matter. What it learns sits in its own notes on one machine. The rest of what a team knows lives in people's heads and old chat threads, and leaves when they do. Every lesson is learned once per person.

## What accumulates

- **Conventions the agent keeps getting wrong.** The default branch is `trunk`. The staging box is the odd one.
- **Decisions and their reasons.** Why the queue is configured that way, so nobody proposes the rejected design again in six weeks.
- **Commands, addresses, contacts.** The things you look up every time.
- **Pitfalls and workarounds.** The obscure error that cost an hour, written down where the agent reads before it tries.
- **Procedures.** How a change lands, how a release goes out.
- **Machine quirks.** Where things live on this laptop, and only on this laptop.

The trigger is easy to spot: **you have explained it twice.** Write it down the second time, and nobody explains it a third.

## How it gets written

Nothing reaches a knowledge area as a raw note. The knowledge skill checks each fact against its source and against what the area already says, fixes what is wrong, and files it on the page that owns it. A second model reviews the change before it lands. [Distilled knowledge](/distilled-knowledge/) and [Quality gates](/quality-gates/) have the long versions.

## What it is made of

| Part | What it is | Page |
|---|---|---|
| Knowledge | What is true now, kept current | [Knowledge and workspaces](/knowledge-and-workspaces/) |
| Workspaces | Dated records of work in progress | [Knowledge and workspaces](/knowledge-and-workspaces/) |
| Scopes | Which context loads for whom, on which machine | [Scopes](/scopes/) |
| Skills and tool docs | Procedures to run, external systems to reach | [Skills and tools](/skills-and-tools/) |
| Gates | What a change passes before it counts | [Quality gates](/quality-gates/) |

No database, no service, no account. It is files in a repository you own.

## When you do not need one

- One machine, one agent, and a context file that fits on a screen and causes no trouble.
- One-off work in a repository you will touch twice.
- You want memory that fills itself. This one is explicit: if nobody writes things down, it stays empty.

## What it costs

A repository, and the habit of writing a fact down when you notice you have explained it twice. Setup is [one prompt](/start/).
