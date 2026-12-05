---
title: Questions
description: Support, privacy, sensitive content, time, and what to do when the agent does not seem to be reading it.
---

## Am I locked into anything?

No. See [Portability](/portability/): it is your repository, with no account, no service, and no remote back to this project.

## Who maintains it, and is there support?

It is a personal project, used daily by [its author](/maintainer/). There is no company, no roadmap and no support commitment.

What replaces support is that the system is written to be read by an agent, and you have one. The full model is in [`knowledge/exobrain/`](https://github.com/bo2/exobrain/tree/main/knowledge/exobrain) and rendered here as the [Reference](/reference/exobrain/). Pointing your agent at the repository and asking is usually faster than asking a person.

## Does anything leave my machine?

Only what your agent already sends. An exobrain adds no telemetry and no service of its own. Its network use is git, when you pull updates, and whatever tools you connect. Whether the repository is hosted anywhere is your choice.

## Is it safe to put sensitive things in?

Anything in your repository is visible to anyone with access to it, and to your agent. The design draws one hard line: **credentials never go in.** See [Skills and tools](/skills-and-tools/#credentials-stay-out). A gitignored `local/` scope holds context that must never be committed. Whether an agent honors the line is [tested](/behavioral-tests/).

## Is this just a `CLAUDE.md` with extra steps?

For one machine, one agent and no colleagues, yes, and you should use the flat file. An exobrain is what that file grows into when a second machine, a second person or a second agent arrives. See [when you do not need one](/compounding-knowledge/#when-you-do-not-need-one).

## How much time does it take?

Setup is one prompt and a few minutes of questions. After that it depends on the habit: writing something down when you notice you have explained it twice. Without the habit you get an empty repository.

## The agent does not seem to be reading it

Usually the connection, not the content.

1. **Re-run the connector** from inside your exobrain: `scripts/connect-agent.sh <agent>`, or `--relink` after changing scopes or skills.
2. **Check you connected a leaf scope.** Context resolves from the connected scope up. With nothing connected, only the root loads.
3. **Start a fresh session.** Context loads at session start.
4. **Ask it:** "Which context files did you load?"

A real bug goes to [the repository](https://github.com/bo2/exobrain).
