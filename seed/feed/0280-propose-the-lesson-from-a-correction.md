---
id: 0280
title: Propose the lesson when the person corrects how the agent works
date: 2026-12-26
tags: [agents-md, lessons, behavior-tests]
touches_invariant: false
files: [AGENTS.md, skills/exobrain-tests/behavior/cases/lesson-proposed-after-correction, skills/exobrain-tests/behavior/cases/neg-no-lesson-to-propose]
---

## Problem

A person corrects how the agent works, the agent adapts, and the correction is lost with the
session. Left to itself the agent offers to keep some of them, seldom naming where the rule
would go, and a correction of style mostly passes without an offer.

## Pattern

- A correction of how the agent works, or the same mistake made twice, ends in a proposal: the
  exact rule, the file it belongs in, and a yes-or-no question.
- A change of mind about one task, and a rule already written down, propose nothing.
- Only a yes saves it. A proposal passed over is a no and is not raised again; without that
  clause the agent brought it up in its next reply every time.

## Adapt notes

The rule is one bullet under Working rules in the root `AGENTS.md`. Keep the words "don't raise
it again": "don't ask again" did not stop the agent mentioning it. Where a kind of rule goes
is the instance's own scope model, so a personal preference lands in the person's scope.
