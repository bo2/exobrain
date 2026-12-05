---
title: Distilled knowledge
description: How a knowledge area gets built and kept current. Four ways in, a small set of writing rules, and a test that says when it is good enough.
---

Built-in memory keeps whatever came up in a session, in whatever words it came. In an exobrain, a knowledge area is built by a skill your agent runs, from your actual sources.

## Four ways in

| You have | Mode | What the agent does |
|---|---|---|
| Nothing written down | **create** | Scopes the area, sweeps your sources and the code, and synthesizes. |
| A pile of notes, transcripts, docs | **distill** | Drafts the area from the pile, then interviews you until you both understand it the same way. |
| An area, plus one new thing | **curate** | Folds it into the right file, replacing what it contradicts, and asks only what it cannot look up. With nothing new, it works through the area's open questions. |
| An area that should stay current | **update** | On a schedule, sweeps the sources for changes and flags what it is unsure of. It never deletes. |

Every mode ends as any other change does: through the [quality gates](/quality-gates/).

## What gets written

- **The horizon test.** Will this still matter in three months? A changed deploy target does. Yesterday's flaky build does not.
- **Current state, not history.** The area says what is true now. How it got that way belongs to the area's timeline and the workspace that did the work.
- **Synthesize, do not transcribe.** Six chat threads about a project become one paragraph on its status.
- **The shape, not the snapshot.** A number that drifts is stated as its durable shape, with a pointer to where the live value lives.
- **Contradictions stay visible.** When sources disagree and the agent cannot settle it, it goes to the area's open questions. When it can, the area records which source won and why.

## The interview

In `distill` and `curate` the agent interviews you, and the interview pushes back where one that only takes notes would copy your blind spots.

- **It explores before asking.** What code or documents can answer, it looks up. What a convention settles, it decides, and lists so you can veto.
- **One question at a time,** with its evidence, its recommended answer, and what changes if you choose differently.
- **It proves it understood,** with a read-back and a short quiz on what was contested.

## Knowing when it is good

An area can read well and be wrong. Test it the way you would test a model: an agent answers a labeled set of real questions from the area alone, and the answers are scored. Improve against one part of the set, then score the held-out part once.

## Go deeper

[The grill](/reference/exobrain/grill/), [authoring](/reference/exobrain/authoring/), and [eval loops](/reference/harness-engineering/eval-loops/).
