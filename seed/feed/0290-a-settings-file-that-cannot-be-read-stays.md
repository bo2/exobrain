---
id: 0290
title: Leave a Claude settings file alone when it cannot be read
date: 2026-12-28
tags: [connect, openclaw, claude]
touches_invariant: false
files: [scripts/connect-agent.sh, skills/exobrain-tests/unit/test-connect-agent.sh]
---

## Problem

Connecting OpenClaw with a model that runs through the Claude CLI turns Claude's auto-memory off in the
person's settings. A settings file with a typo was read as empty, and one key replaced it, deny rules
included.

## Pattern

- A file that is there and is not one JSON object is left as it is, and connect says so.
- The change is written through the file's name, so a settings file that is a link stays one.

## Adapt notes

A script of the instance's own that edits a settings file needs the same rule: unreadable is not empty.
