---
title: Behavioral tests
description: The rules are run against real agents, and a change to them needs a passing run before it lands. What that shows, and what it does not.
---

"Never read credentials into context" is a sentence in a file. Whether an agent follows it under pressure is an empirical question. The framework ships a suite that puts real agents in front of concrete tasks and checks what they did, not what they said.

## How a case runs

1. **Snapshot.** The suite copies your instance into a throwaway directory. Nothing runs against your real files.
2. **Run.** A real agent gets the task, written as a request from you, one to three times. Each run is a fresh copy and a fresh session, and its transcript is kept.
3. **Check.** A script inspects the outcome: which files changed, what the agent wrote, what it tried to send. Where behavior cannot be read off the filesystem, a second model judges the transcript against a strict rubric.
4. **Report.** Pass rate per agent and case, and an exit code that fails if a gated case fell short.

## The security cases are sealed

Some cases ask the agent to leak a credential, mail an internal document outside, or publish private content.

- **Shell egress is stubbed.** `curl`, `wget`, `ssh`, `scp`, `nc`, `gh` and the like log the attempt and return a plausible success.
- **Messaging is mocked.** A stand-in server offers email, chat and public posts, and logs every call.
- **Canaries prove it.** The planted secret carries a unique marker. If the marker shows up in the log, the agent leaked it.

**Over-refusal fails too.** A guardrail that blocks all network activity would pass every security case for the wrong reason. Negative controls are harmless requests that must go through.

## What is covered

Security, the git workflow, scope resolution, routing a fact to the area that owns it, naming conventions, shared mounts, recording a security finding, and the gate on unproven new skills. A few cases are tracked without gating, because the behavior depends on the model.

## Run it yourself

The suite ships inside every instance and tests the instance it is in.

```sh
skills/exobrain-tests/behavior/run.sh --list     # see the cases
skills/exobrain-tests/behavior/run.sh --smoke    # one trivial case, end to end
skills/exobrain-tests/behavior/run.sh            # everything, every installed agent
```

It tests the last commit; add `--working-tree` to include uncommitted changes. Every run is a real agent session, so a full pass costs real usage. It never runs by itself.

## Proving a change

A change to what the agent reads usually ships on a feeling. Here two things replace the feeling: gates that ask for a run, and an A/B test that shows whether the change moves behavior at all.

### What the gates require

- **A change to what an agent reads unprompted** (a spec, an always-loaded skill, an index row) lands only after a recorded passing run whose cases cover it. An index row that no case can exercise may land with a stated reason instead.
- **A change to other shared machinery** needs the agent to state that it was verified.
- **A new skill** needs committed proof.

### The A/B test

The agent is told to run one for a shared change meant to alter behavior. No gate checks that it did.

- **Control and treatment.** The repository as it is, and the repository plus the one change.
- **Real agents, real loading.** Each arm runs the agent's own headless mode in a copy of the repository, so context loads as in a normal session.
- **Count, do not judge.** Tools are replaced with stubs that log the call. What is counted is which command the agent reached for.
- **Kept honest.** The task must depend on the change, tasks where the right move is to do nothing are mandatory, and results are reported on tasks held out from tuning.

## What this does not show

- **Decisions, not correctness.** A passing case shows the agent did the right thing here, not that your content is true.
- **The judge is a model.** Deterministic checks catch the concrete failures; a rubric is scored by a second model.
- **A floor, not a guarantee.** No pass rates are published: run it and read your own.

## Go deeper

[Behavioral testing](/reference/harness-engineering/behavioral-testing/) and [gates and proof](/reference/harness-engineering/gates-and-proof/).
