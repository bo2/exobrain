---
title: Quality gates
description: The path a fact takes from noticed to committed. A branch, a validator wired into git, a second model reviewing the writing, and a pull request.
---

Agents now ship memory that writes itself: the agent decides something is worth keeping, and keeps it. An exobrain makes the opposite trade. The agent still does the writing, but a fact lands the way code does.

## The path a fact takes

1. **A branch, in its own worktree.** Nothing accumulates on the default branch, so an abandoned idea costs nothing.
2. **One commit per logical change.** The unit of review is a change, not a session.
3. **A deterministic validator.** File naming, registry shape, machine-specific paths in files shared across machines, secrets in outgoing commits, raw exports dropped into the repo, scripts that do not parse. It is wired into git as a pre-push hook, so it runs whether or not anyone remembered.
4. **A second model reviews the writing.** Changed specs and knowledge files are read against the authoring rules: prose that serves its author and not a reader, a rationale repeated at every mention, text that only makes sense as a reply to the session that produced it.
5. **A squash-merged pull request.** The change arrives as a diff with a title, in a history you can walk backwards.

Your agent runs all of it as one command, at each completed change. Each step is a place the change can be stopped, including by you. A land nobody is attending does not wait on the review: it posts the findings on the pull request.

A change to what agents load or run has one more gate: an agent spec lands only after a recorded [behavioral run](/behavioral-tests/) that tested it.

## What the gates are worth

- **The validator is exactly as good as its rules.** It catches a bad file name or a laptop-only path. It never catches a fact that is simply wrong.
- **The review is a model.** It reads writing, not truth, and will pass a confidently stated falsehood. If no agent CLI is installed, or the review errors, an ordinary land proceeds. It can be skipped with an environment variable, on purpose.
- **So: a floor, not a guarantee.** What it guarantees is narrower and more useful than correctness: nothing enters your knowledge base without a diff you could have read, rejected, or reverted.

## One memory, not two

An exobrain beside an agent's own memory gives you two knowledge bases that drift apart quietly. So the exobrain owns durable memory:

- **Claude Code:** connecting sets `autoMemoryEnabled: false` in the checkout's gitignored local settings.
- **Codex:** it ships with memory off. The switch is user-wide, so the connector leaves it to you.
- **Where memory cannot be switched off,** the agent gets a rule: its own memory holds session scratch, and anything durable is promoted into the exobrain.

## Go deeper

[Landing](/reference/exobrain/landing/) and [authoring rules](/reference/exobrain/authoring/) in the reference.
