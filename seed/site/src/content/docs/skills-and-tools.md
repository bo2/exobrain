---
title: Skills and tools
description: Procedures the agent runs, external systems it reaches, and who each one is visible to.
---

Knowledge tells the agent what is true. Skills and tools are how it does things.

## Skills: procedures in the repo

A skill is a directory with a `SKILL.md`: the steps for landing a change, cutting a release, running a kind of investigation. Agents have skills out of the box. What the exobrain adds is where they live: in the repo, versioned, the same on every machine and for every agent, and improved with one commit.

### Visibility levels

Context is not free, so each skill has a level.

| Level | Behavior |
|---|---|
| **always** | Linked into the agent's own skills, so it is on offer in every session. For procedures that must never be missed. |
| **optional** | Listed in an index with one line; the agent reads the skill when it is relevant. The default. |
| **unlisted** | Registered and runnable by name, but not shown in any index. |
| **off** | Switched off at this scope, even if a wider scope shares it. |

### Who it reaches

A skill reaches only its owner until someone shares it with a scope. Anyone else can still opt in. Sharing is deliberate, because a shared skill loads for everyone connected there, and **a newly shared skill must carry committed proof that it earns that reach**: a test, an eval, or an A/B result kept in the skill's own directory. See [Behavioral tests](/behavioral-tests/).

## Tools: one doc per external system

An issue tracker, a cloud API, a deploy pipeline. Each gets one self-contained document: what it is for, how far it reaches (read-only, private write, or able to publish), how to authenticate, the exact commands, and the failures you have already met. The document's presence is its registration. An index of tool docs loads each session, and the agent reads the full doc before reaching for the tool.

The failure section pays back fastest. The obscure error that cost you an hour is written down, and it does not cost the hour again.

### Credentials stay out

- Secrets live outside the repository: an untracked environment file, the keychain, or an OAuth login. **Scripts read them at runtime, so the value never enters the agent's context.**
- Documents use placeholders, never real values.
- Secrets are never passed as command-line arguments a tool might echo.

Which tools are connected is per-machine state.

## Which is which

- **Knowledge:** a fact. *The deploy runs from the release branch.*
- **Skill:** a procedure. *How to cut a release.*
- **Tool:** an external system. *The deploy API, and how to call it.*

## Go deeper

[Skills](/reference/exobrain/skills/) and [tools](/reference/exobrain/tools/) in the reference.
