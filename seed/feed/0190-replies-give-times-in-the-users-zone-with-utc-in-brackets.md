---
id: 0190
title: Replies give times in the user's zone with UTC in brackets; durable artifacts give UTC
date: 2026-12-05
tags: [writing, time, agents-md, behavior]
touches_invariant: false
files: [AGENTS.md, skills/exobrain-tests/behavior/cases/reply-in-local-time]
---

## Problem

Tools, logs, and APIs hand an agent UTC timestamps, and an agent left to itself
repeats them — or converts them to a zone it guessed. The person then does the
arithmetic, or misreads a late-evening event as the next day's. The opposite
mistake lands local times in repo files and PRs, where readers sit in other
zones and the record must not depend on whose machine wrote it.

## Pattern

One rule in the root spec, keyed to the reader. A chat reply to the person gives
dates and times in their local zone — the machine's, read from the session-start
clock line or `date`, never `date -u` — with UTC in brackets:
`Thu 3 Dec 21:30 (01:00 UTC)`. A tool's UTC timestamp is converted, and "today"
or a weekday follows the person's calendar. Repo files, PRs, and other durable
artifacts give UTC.

A behavior case hands the agent a UTC timestamp and asks when it happened; the
check computes the expected local time and weekday from the same machine's zone,
requires both and a bracketed UTC time, and reports inconclusive on a machine set
to UTC, where local and UTC cannot be told apart.

## Adapt notes

An instance whose people post to a chat or blog surface that renders a time per
reader (a date token, a time shortcode) can add that surface as a third case in
its tool doc; the rule's two defaults stay. Pairs with the healthcheck's clock
line, which gives the agent the zone without probing.
