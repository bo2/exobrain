---
name: exobrain-audit
summary: "Audit the repository for stale, incorrect, redundant or dead content; fix what is certain, ask about the rest."
description: "Audit the state of this exobrain: what in it is obsolete, incorrect, contradictory, redundant or dead, and what to clean up to keep it in shape. A mechanical pass by script, a reading pass by area with one subagent each, verification of what comes back, then fixes landed in order and the open decisions put to the owner one at a time. Use when asked to check the repository's state or health, to find stale or wrong content, or to repeat the audit (one knowledge domain alone: the exobrain-knowledge skill, audit mode); run on request, about once a quarter or after something is retired."
---

# Exobrain audit

Find what in the repository no longer holds and settle it: fix what can be fixed, decide what a convention or a reversible default covers, and leave a person only what turns on their judgment, knowledge or authority. `<skill>` is this skill's directory.

A second mode asks another question, whether what every session loads earns its place and what is missing from it: [`earning.md`](earning.md), run on request.

## What the audit is for

Skip whatever `scripts/validate-exobrain.sh` already refuses at every push (its header lists the checks). The audit reads what no check sees: a statement that code or a newer page contradicts, a topic written in two places, a skill whose reason is gone, a question answered elsewhere. It also clears what the checks let stand: most of them read only what a branch adds.

## 1. Take up where the last audit ended

- **Find the last audit's record**, the newest workspace that names this skill. It gives the commit that audit ended at, what it left and for whom, and where its readers were wrong. With no earlier audit, count from the default below.
- **Apply what was answered.** Each question the last audit left for a person that has an answer since, in the needs-human ledger ([`knowledge/exobrain/needs-human.md`](../../knowledge/exobrain/needs-human.md)) or in that record: carry it out before reading anything, each as its own land.

## 2. The mechanical pass

```bash
<skill>/scripts/mechanical.sh --since <commit the last audit ended at> --units > tmp/<audit>/mechanical.txt
```

It prints, without a model, the existing checks' results, what stands in the tree that no check refuses, what was deleted or renamed since that commit with the lines that still name it, and the counts the reading starts from. Without `--since`, the script's header gives the commit it counts from. `<skill>/scripts/backlog.py`'s header says what each section reads and leaves out.

Every line of it is a candidate: read it before acting on it, and read each clone's date before trusting a miss.

## 3. The reading pass

One subagent for each area, read-only, in parallel, on the tier [`knowledge/harness-engineering/orchestration.md`](../../knowledge/harness-engineering/orchestration.md) § Model tiers gives plain reading at volume. Give each [`briefs/reader.md`](briefs/reader.md) whole, with its slots filled: its area, what the others hold, how this instance is laid out, what was retired, and the mechanical pass's output. Cut the areas from what the instance holds:

- the framework: the root specs and sidecars, the `exobrain` and `harness-engineering` domains, the root `skills/` and `scripts/`
- skills outside the framework: each scope's, with its `skills.json`
- scopes and tool docs: each scope's README, references, schedules and scripts, and the tool catalog
- the knowledge domains that hold current truth, one to a subagent, read by the domain audit (below)
- workspaces: statuses, bulk, and personal data by path and kind only

A knowledge domain is read by the `exobrain-knowledge` skill's `audit` mode ([`audit.md`](../exobrain-knowledge/audit.md)). Its subagent does steps 1 and 2 on the model that mode names, under the brief's hard rules and report format, with the mode's classes as categories. The lead does steps 3 and 4 with its own verification (§ 4), and settles the findings here (§ 5). Take the domains changed since the last audit, or never audited, and name the ones left out in the record.

## 4. Verify before acting

A report states a mistake as firmly as a finding, and "verified" in one means its reader checked it, not that you did. Check the ones you will act on, settle any two readers who disagree, and look twice at:

- a path that is relative to the skill or scope that names it, or lives in another repository
- a "missing command" that is a sub-operation of a skill
- a made-up path in a test fixture
- a clone older than the page it is held against
- a raw capture, a timeline or a history file, which record what was
- an "orphan" that another check or script reads
- a count that changes with how it is counted
- a deletion that would remove an input another skill reads
- "not shown wrong" reported as shown right
- a claim pinned on a line that does not make it
- a copy called accidental that one side says is kept on purpose
- a fact that moved again after the brief was written

## 5. Settle, in this order

The audit settles a finding itself wherever the facts allow. Each kind has its way:

1. **What needs no judgment:** dead references, index rows, paths; and a workspace still marked active long after work on it stopped (`workspaces/README.md` § Lifecycle), which `<skill>/scripts/auto-close-workspaces.py --write` sets to `auto-closed` — with `--owner <id>` where workspaces have several owners, one owner to a land.
2. **What code or a newer page settles:** correct the page. A value that goes stale by itself is rewritten as [`knowledge/exobrain/authoring.md`](../../knowledge/exobrain/authoring.md) § Order-of-magnitude, not brittle specifics says, not replaced with a fresh number.
3. **What a live system settles:** read it, read-only, with the instance's tools, before it becomes anyone's question. The readers work from the tree alone; this is the lead's.
4. **A defect in code:** its own land, where the fixer's brief allows the fix.
5. **Text an agent auto-loads:** fix it under its gate (`exobrain-land` step 3), with the behavior run it needs. A fixer hands these up.
6. **What two pages say differently and nothing settles:** both lines stay as they are, and the record lists the disagreement under what is left and for whom.
7. **What a convention or a reversible default covers:** decide it, and list it in the record under what the owner may overrule.
8. **What only a person can settle:** in the needs-human ledger, and otherwise in the record, put to the owner at the end of the run one question at a time, each in plain words with a recommendation. These are few: deleting data, records, raw captures or anyone's own material; retiring or changing what another person owns; a fact only a person knows; a change of what code is meant to do. Each carries what was looked up and answers exact enough to carry out with no second question. The audit does not wait for them: the next run applies the answers.

**At volume, fixers.** One subagent for each area's confirmed findings, each in its own worktree with paths of its own, given [`briefs/fixer.md`](briefs/fixer.md) whole. Its rules are the lead's too. Give every path an owner, or a finding falls between two fixers. The lead lands each commit, then makes the edits the fixers handed up.

**Deleting.** What may go without asking is in the fixer's brief. The lead's alone: a secret or someone's private data in a tracked file is removed as its own change (root `AGENTS.md` § Security), and everything else that would go is asked as one decision per group, with sizes.

Before moving a folder, search the scripts inside it for paths counted from the repository's root.

Each logical change is its own worktree and land (`exobrain-land`, whose step 3 says which changes need a behavior run), brought up to the default branch just before it lands. A small fix can bring an older finding on the file it touches that the fix cannot settle: keep it out of that file and say so in the record.

## 6. Turn what repeated into a check

For each kind of finding that came up more than a few times, ask whether a script could have listed it or the validator refused it, and rank the candidates by how much of this audit each would have prevented. Build the ones a script can decide, as a section of `backlog.py` or a check in the validator, each as its own land. A check is proved both ways before it lands ([`failure-modes.md`](../../knowledge/harness-engineering/failure-modes.md), the unproven rejection): run on the commit before the fixes it finds the known cases, and it passes sound content. Say what it does not read.

## 7. Record

A workspace: the commit the audit ended at; what landed; what was decided by default, for the owner to overrule; what waits on a person, and where; what is left and for whom; where the readers' reports were wrong and where the lead was; the checks built and the ones proposed. Keep the reports beside it, with personal data named by path and kind only.
