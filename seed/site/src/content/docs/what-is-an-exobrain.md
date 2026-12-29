---
title: What an exobrain is
description: A git repository of markdown that every agent you use works from. Everything a team learns lands in it, checked before it counts, and it adds up.
---

An exobrain is a git repository of markdown that every agent you use works from: Claude Code, Codex, OpenClaw, or several at once. A session starts with only a little of it: the rules for your team, for you and for this machine, the few skills marked always-on, and one-line indexes of the knowledge areas, the other skills and the tool docs. The agent reads the rest when a task needs it.

Its main effect is simple: what you and your team learn stops evaporating. It lands in one place, checked before it counts, every agent reads it, and it adds up.

## Out of the box

A bare agent is capable and forgetful in the ways that matter. What it learns sits in its own notes on one machine, which nobody reviews and which go stale. Another agent never looks there. The rest of what a team knows lives in people's heads and old chat threads, and leaves when they do. Every lesson is learned once per person.

## What accumulates

- **Conventions the agent keeps getting wrong.** The default branch is `trunk`. The staging box is the odd one.
- **Decisions and their reasons.** Why the queue is configured that way, so nobody proposes the rejected design again in six weeks.
- **Commands, addresses, contacts.** The things you look up every time.
- **Pitfalls and workarounds.** The obscure error that cost an hour, written down where the agent reads before it tries.
- **Procedures.** How a change lands, how a release goes out.
- **Machine quirks.** Where things live on this laptop, and only on this laptop.

The trigger is easy to spot: **you have explained it twice.** Write it down the second time, and nobody explains it a third.

## How it gets written

You write a fact down, or ask your agent to. When you correct how the agent works, it ends the task by proposing the rule and the file it belongs in, and saves it only if you say yes.

Nothing reaches a knowledge area as a raw note. The knowledge skill checks each fact against its source and against what the area already says, fixes what is wrong, and files it on the page that owns it. Then it lands the way code does: a validator, a second model's review, and a pull request. The agent's built-in memory is switched off where the agent allows it, so there is one memory, not two. [Quality gates](/quality-gates/) has the long version.

## What it is made of

| Part | What it is | Page |
|---|---|---|
| Knowledge | What is true now, kept current | [Knowledge and workspaces](/knowledge-and-workspaces/) |
| Workspaces | Dated records of work in progress | [Knowledge and workspaces](/knowledge-and-workspaces/) |
| Scopes | Which context loads for whom, on which machine | [Scopes](/scopes/) |
| Skills | Procedures, each with a visibility level, shared with the team or kept to yourself | [Skills and tools](/skills-and-tools/) |
| Tools | A spec and a script for a routine job on an external system | [Skills and tools](/skills-and-tools/) |
| Gates | What a change passes before it counts | [Quality gates](/quality-gates/) |
| Behavioral tests | Checks that real agents follow the rules | [Behavioral tests](/behavioral-tests/) |
| Agent files | One `AGENTS.md` every agent reads, plus a small file per agent | [Multi-agent](/multi-agent/) |

No database, no service, no account. It is files in a repository you own.

## When you do not need one

- One machine, one agent, and a context file that fits on a screen and causes no trouble.
- One-off work in a repository you will touch twice.
- You want memory that fills itself. This one is explicit: if nobody writes things down, it stays empty.

## What it costs

A repository, and the habit of writing a fact down when you notice you have explained it twice. Setup is [one prompt](/start/).
