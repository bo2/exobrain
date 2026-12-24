---
id: 0252
title: Make zsh split words and pass unmatched globs through in agent sessions
date: 2026-12-24
tags: [agents, sessions, shell]
touches_invariant: false
files: [scripts/session-path.sh, scripts/zsh/.zshenv, scripts/zsh/.zprofile, scripts/zsh/.zlogin, skills/exobrain-tests/unit/test-session-path.sh, knowledge/exobrain/agents.md, knowledge/exobrain/machinery.md]
---

## Problem

Agents write bash, and on a Mac their commands run in zsh. An unmatched glob — often
an unquoted `--include=*.md` — aborts the command, and an unquoted `$list` stays one
word, so a loop over it runs once and usually prints no error. On one machine about
3% of an agent's shell commands over 30 days failed on these two differences alone.

## Pattern

Agent sessions started in the checkout run zsh with `SH_WORD_SPLIT` and `NO_NOMATCH`.
A person's own terminal, a zsh script, and an interactive zsh are unchanged. No rule
is written for agents: it would cost context in every session and still be forgotten.

| Agent | How the options reach its commands |
|---|---|
| Claude Code | The session-start hook that writes the session's PATH adds a `setopt` line to the env file, skipped when the shell is bash. |
| Codex | The generated project config sets `ZDOTDIR` to a directory of startup files that load the user's own and then set the options, for `zsh -c` commands only. `ZDOTDIR` is put back for `zsh -c` because Codex's wrapper execs a second one; a `ZDOTDIR` the user sets in their own `.zshenv` is respected. |

## Adapt notes

Other zsh differences stay: arrays start at 1, `status` is read-only, `mapfile` does
not exist. Switching the agent to bash is the alternative where the machine has a
current one; macOS ships 3.2.
