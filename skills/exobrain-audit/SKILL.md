---
name: exobrain-audit
summary: "Audit the repository for stale, incorrect, redundant or dead content; fix what is certain, ask about the rest."
description: "Audit the state of this exobrain: what in it is obsolete, incorrect, contradictory, redundant or dead, and what to clean up to keep it in shape. A mechanical pass by script, a reading pass by area with one subagent each, verification of what comes back, then fixes landed in order and the open decisions put to the owner one at a time. Use when asked to check the repository's state or health, to find stale or wrong content, or to repeat the audit; run on request, about once a quarter or after something is retired."
---

# Exobrain audit

Find what in the repository no longer holds, fix what is certain, and put the rest to the owner as decisions. `<skill>` is this skill's directory.

## What the audit is for

Skip whatever `scripts/validate-exobrain.sh` already refuses at every push (its header lists the checks). The audit reads what no check sees: a statement that code or a newer page contradicts, a topic written in two places, a skill whose reason is gone, a question answered elsewhere.

## 1. The mechanical pass

```bash
<skill>/scripts/mechanical.sh
```

It prints, without a model, the existing checks' results and the counts the reading pass starts from. Read each clone's date before trusting a miss.

## 2. The reading pass

One subagent for each area, read-only, in parallel, on the tier [`knowledge/harness-engineering/orchestration.md`](../../knowledge/harness-engineering/orchestration.md) § Model tiers gives plain reading at volume. Cut the areas from what the instance holds:

- the framework: the root specs and sidecars, the `exobrain` and `harness-engineering` domains, the root `skills/` and `scripts/`
- skills outside the framework: each scope's, with its `skills.json`
- scopes and tool docs: each scope's README, references, schedules and scripts, and the tool catalog
- the knowledge domains that hold current truth, in groups small enough to read whole
- workspaces: statuses, bulk, and personal data by path and kind only

Tell each: what was retired since the last audit; to verify a claim against code or a newer page before reporting it; to give file and line with the evidence; to write its full report under `tmp/` and return the conclusion. Ask for categories: incorrect, dead reference, stale, contradiction, redundant, orphan, question for the owner.

## 3. Verify before acting

A report states a mistake as firmly as a finding. Check the ones you will act on, and look twice at:

- a path that is relative to the skill or scope that names it, or lives in another repository
- a "missing command" that is a sub-operation of a skill
- a made-up path in a test fixture
- a clone older than the page it is held against
- a raw capture, a timeline or a history file, which record what was

## 4. Act, in this order

1. What needs no judgment: dead references, index rows, paths; and a workspace still marked active long after work on it stopped (`workspaces/README.md` § Lifecycle), which `<skill>/scripts/auto-close-workspaces.py --write` sets to `auto-closed` — with `--owner <id>` where workspaces have several owners, one owner to a land.
2. What code or a newer page settles: correct the page. A value that goes stale by itself is rewritten as [`knowledge/exobrain/authoring.md`](../../knowledge/exobrain/authoring.md) § Order-of-magnitude, not brittle specifics says, not replaced with a fresh number.
3. What two pages say differently and nothing settles: an open question in that domain, dated.
4. What only the owner can decide: one question at a time, in plain words, with a recommendation.

Each logical change is its own worktree and land (`exobrain-land`, whose step 3 says which changes need a behavior run). A small fix can bring an older finding on the file it touches that the fix cannot settle: keep it out of that file and say so in the record.

## 5. Record

A workspace: what landed, what waits on the owner, what is left and for whom, and where the subagents' reports were wrong. Keep the reports beside it.
