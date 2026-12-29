---
title: Skills and tools
description: Skills with visibility levels that keep a shared space uncluttered, and tools that script the routine.
---

Knowledge tells the agent what is true. Skills and tools are how it does things.

## Skills: procedures in the repo

A skill is a directory with a `SKILL.md`: the steps for landing a change, cutting a release, running a kind of investigation. Agents have skills out of the box. What the exobrain adds is where they live: in the repo, versioned, the same on every machine and for every agent, and improved with one commit.

### Visibility levels

Context is not free, so each skill has a level. The registry calls it the skill's `tier`.

| Level | Behavior |
|---|---|
| **always** | Linked into the agent's own skills, so it is on offer in every session. For procedures that must never be missed. |
| **optional** | Listed in an index with one line; the agent reads the skill when it is relevant. The default. |
| **unlisted** | Registered and runnable by name, but not shown in any index. |
| **off** | Switched off at this scope, even if a wider scope shares it. |

### Who it reaches

A skill reaches only its owner until it is **forced** for a scope, such as the whole team (`force: true` in the registry). Anyone else can opt in to a colleague's skill, and anyone can switch a forced one off for themselves. That is what keeps a shared space from filling up with everyone's skills. Forcing is deliberate, because a shared skill reaches everyone connected there.

### A new skill earns its place

**Every new skill, shared or your own, must carry committed proof that it is worth having**: a test, an eval, or an A/B result kept in the skill's own directory. For a skill that a scheduled job runs, its entry in the schedule counts. See [Behavioral tests](/behavioral-tests/).

## Tools: specs and scripts for routine jobs

A tool is a lighter kind of skill: a spec, usually with a script, for a routine operation on an external system, such as pulling data from a warehouse or publishing a post. The script does the job the same way every time; the agent only decides when to run it.

The spec is one self-contained document: what the system is for, how far it reaches (read-only, private write, or able to publish), how to authenticate, the scripts it ships, the exact commands, and the failures you have already met. The document's presence is its registration. An index of tool docs loads each session, and the agent reads the full doc before reaching for the tool.

The failure section pays back fastest. The obscure error that cost you an hour is written down, and it does not cost the hour again.

### Credentials stay out

- Secrets live outside the repository: an untracked environment file, the keychain, or an OAuth login. **Scripts read them at runtime, so the value never enters the agent's context.**
- The agent never asks for a secret in the chat. When a tool needs one, you type it into a hidden prompt, and a script writes it to the environment file.
- Documents use placeholders, never real values.
- Secrets are never passed as command-line arguments a tool might echo.

Which tools are connected is per-machine state.

## Which is which

- **Knowledge:** a fact. *The deploy runs from the release branch.*
- **Skill:** a procedure. *How to cut a release.*
- **Tool:** a routine job on an external system, scripted. *Pull last week's numbers from the warehouse.*

## Go deeper

[Skills](/reference/exobrain/skills/) and [tools](/reference/exobrain/tools/) in the reference.
