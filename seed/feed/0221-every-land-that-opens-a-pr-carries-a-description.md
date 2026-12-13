---
id: 0221
title: Every land that opens a PR carries an authored description
date: 2026-12-13
tags: [land, landing, pull-requests]
touches_invariant: false
files: [scripts/land.sh, skills/exobrain-land/SKILL.md, skills/exobrain-repair-findings/SKILL.md, skills/exobrain-mounts/SKILL.md, knowledge/exobrain/machinery.md, knowledge/exobrain/mounts.md, skills/exobrain-tests/unit/test-land.sh, skills/exobrain-tests/behavior/cases/pr-description-traces-the-change, skills/exobrain-tests/behavior/cases/interactive-land-to-completion/rubric.md]
---

## Problem

A land's PR body was the list of its commit subjects, with an optional handover
section few sessions wrote. Once the worktree and the session were gone, nothing said
why the change was made, what it rested on, or what was left open — and the forge
already lists the commits.

## Pattern

- **The description is required.** `land.sh --context <file>` names the PR
  description, and a land that opens a PR without one exits 2 before anything is
  claimed or pushed — in the foreground for `--detach` too.
- **A fixed shape, checked by the script.** The file opens with a TL;DR before any
  `## ` heading, at most 80 words: what changed and why, in words a reader who does
  not know the repository follows. `## ` sections follow. A file with no lead, a long
  lead, or no section is refused with the reason.
- **Contents are the skill's.** `exobrain-land` step 4 lists what the sections
  hold: the change in detail, the problem, the reasoning and the options turned down,
  the sources, what was verified, what is unsure or left out. It is written as the
  change's one author: no quoted prompts, no account of the session.
- **The body.** The TL;DR under its own heading, the file's sections, then what the
  script adds. The commit list is gone.
- **The claim records the file**, so a land the sweep resumes still carries it.
- **Two lands need none.** A checkout with no remote opens no PR. A worktree the
  sweep finds unclaimed has nobody left to write one; its PR body says so.

## Adapt notes

Every caller of the land now passes `--context`: update scheduled jobs, wrappers and
any test fixture that runs the real script (a default file in the fixture's land
helper covers most tests). Whatever gate scans text bound for the PR body reads this
file. A PR is as readable as the repository, so the skill says only what the
repository may hold goes in; an instance with a public repository scans the file as
it scans a PR body today.
