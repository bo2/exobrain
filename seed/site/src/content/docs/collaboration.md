---
title: Collaboration
description: Several people and their agents working in one repository, in step through what they write and not through meetings.
---

Agents made execution fast and cheap. What is scarce now is framing the problem, setting intent, and deciding what good looks like. When those live in one person's head, the work that agents made parallel queues at that person's door again.

## The model

1. **The repository holds current truth.** What the team knows and has decided is written where every agent can read it. When the repository and reality disagree, you fix the repository. You do not hold a meeting.
2. **People work independently, in parallel.** Each person drives one piece end to end and consults the repository, not a colleague.
3. **Agents reconcile.** Each person's agent reads the shared repository, writes its results back, and surfaces what concerns that person.

Coordinating through a shared medium scales where messages do not: each participant reconciles against one place, so the cost grows with the number of people and not the number of pairs. The research name for this is [stigmergy](https://en.wikipedia.org/wiki/Stigmergy).

## Nobody holds the whole picture

Each person sees their part and writes it down. No one has to keep the full state in their head, because any agent can put the parts together and answer from them. The lead's job changes most: from answering questions one at a time to writing intent once, where many people read it at the same time.

## One workspace, many workstreams

A team effort gets one workspace: what is being built and why, the contracts between pieces, the decisions so far. Each sub-effort is a workstream in its own folder, with exactly one person driving it. Everyone else consults. Two drivers on one piece collide.

Work moves through it in stages that overlap:

1. **Brain dump.** Everyone who knows an area writes down what they know. Completeness over polish.
2. **Interview.** The agent resolves gaps and contradictions before engineering reads it.
3. **Source of truth.** The result is the one place that says what is true. A spec is a view of it, never a second truth.
4. **Thin slices.** Work is cut small enough for one person or one agent run.

When the effort ships, what it settled is promoted into `knowledge/`.

## What it takes

- **Every write is a deploy.** What lands becomes true for everyone, so it passes the [quality gates](/quality-gates/).
- **Questions climb a ladder.** Ask your agent. If the repository is silent, research it. If it needs judgment, ask one person, in writing. Then write the answer back.
- **Missing expertise is a named gap,** with one owner who needs it closed and one person who can close it.
- **Attention is the scarce resource.** A question is closed and addressed to one person: "A, B or C. I picked B. Does that hold?"
- **Status is not a meeting.** It lives in the tracker and the repository.

## Where it does not fit

A live incident, a real design dispute, a problem nobody has framed yet: those still need people in a room. And it fails quietly when the reasons never leave one person's head.

## Go deeper

[The maintainer's account](/maintainer/) of the launch this came from.
