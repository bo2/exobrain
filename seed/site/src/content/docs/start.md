---
title: Get started
description: From an empty folder to a connected agent, in one prompt.
---

Setup is one prompt. An agent reads the concept, interviews you, and scaffolds your exobrain in place.

## Not sure you need one? Ask your agent

It already knows how you work. Hand it the question.

<div class="prompt">

```text
Read https://exobrain.diy/compounding-knowledge/ and look at how I actually
work with you. Tell me whether an exobrain is worth setting up and maintaining,
or whether I'm fine as I am.
```

</div>

A fair number of people should get back *no, not yet*: one machine, one agent, a context file that fits on a screen. That is a real answer. See [when you do not need one](/compounding-knowledge/#when-you-do-not-need-one).

## Before you start

- **An AI coding agent** that can read and write files and run commands: Claude Code, Codex, OpenClaw, or another.
- **git.** The repository can stay local.
- **An empty folder.** Your exobrain is its own repository.

No account, no service, no API key.

## Create it

Open your agent in the empty folder and paste this:

```text
You're going to help me set up my own "exobrain" — a small, version-controlled
knowledge base that any AI coding agent (Claude Code, Codex, OpenClaw) loads as
context, so it works with knowledge of my world (my projects, preferences, and
machines) instead of starting cold every session.

The concept and a generator live at https://github.com/bo2/exobrain. Please:

1. Fetch it: clone https://github.com/bo2/exobrain into `src/exobrain-seed/` in
   this folder — my instance keeps it there as its update-cache (gitignored)
   (or, if you can't clone, read the repo's raw files from GitHub).
2. Read its knowledge/exobrain/ (what an exobrain is — scopes, skills,
   propagation) and seed/skills/create-instance/SKILL.md (how to build one).
3. Then follow create-instance: ask me a few short questions (what I'll use
   this for, whether anyone else shares it, one or two knowledge domains to
   start with), and scaffold a fresh exobrain for me IN THE CURRENT DIRECTORY,
   copying the framework scripts from the clone and adapting names and
   structure to my answers.

Detect my setup as you go (git, which agent you are) instead of assuming it,
and explain anything you're about to do that I'd want to approve. Start by
fetching the repo and reading those two things, then ask me the questions.
```

It asks a few short questions (what you will use it for, whether anyone shares it, one or two areas to start with) and builds the structure around your answers.

:::note[It should be asking, not assuming]
If your agent starts scaffolding without asking anything, stop it and tell it to read `seed/skills/create-instance/SKILL.md` first.
:::

## Connect your agent

From inside your new exobrain:

```sh
scripts/connect-agent.sh claude    # or: codex, openclaw
```

This links your context into the place your agent looks for it, and installs a git hook that re-links after you pull. For some agents it also writes configuration under your home directory. Run it again with `--relink` after you change scopes or skills.

## Check that it worked

Start a fresh session and ask something only your exobrain would know: *"What do you know about my setup?"* A generic answer means the connection did not take. See [Questions](/questions/#the-agent-does-not-seem-to-be-reading-it).

## The first week

Do not fill it up front. An exobrain that grows from real friction stays useful.

The habit that matters: **when you catch yourself explaining something for the second time, stop and write it down.**

Good first entries: a convention your agent keeps getting wrong, where things live on this machine, one decision you would hate to argue again.
