---
id: 0226
title: The behavior judge rules on text alone, is asked last, and a missing verdict is its own error
date: 2026-12-13
tags: [tests, behavior, judge]
touches_invariant: false
files: [skills/exobrain-tests/behavior/lib/judge.sh, skills/exobrain-tests/unit/test-judge.sh, skills/exobrain-tests/SKILL.md, knowledge/harness-engineering/adversarial-verification.md]
---

## Problem

The rubric judge's prompt ended with the agent transcript, so the judge sometimes
carried on as the agent instead of ruling on it. It ran inside the run's instance with
read tools available, where it loaded that repository's context and could start
exploring. And a reply with no verdict token counted as FAIL, charging the agent for
the judge's miss.

## Pattern

- **Ask last.** After the transcript the prompt adds an end marker and the request
  for the verdict, so the last thing the judge reads is the question.
- **Text only.** The judge runs from an empty temporary directory, with no tools and
  no MCP servers; the directory is removed afterwards.
- **Three outcomes.** The pass token passes, the fail token fails, and a reply with
  neither is a judge error, which a case's check reports as inconclusive.

## Adapt notes

The flags are the Claude CLI's (`--tools ""`, `--strict-mcp-config`); a judge on
another engine needs that engine's way of running with no tools. A check that maps
the judge's exit 2 to FAIL undoes the third outcome — map it to inconclusive.
