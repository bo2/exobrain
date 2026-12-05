---
id: 0183
title: Each agent's production model is declared once, in models.json
date: 2026-12-05
tags: [ab, tests, registries, scripts]
touches_invariant: false
files: [models.json, models.schema.json, scripts/models.sh, scripts/validate-exobrain.sh, skills/exobrain-ab/scripts/run.sh, skills/exobrain-ab/scripts/run_one.sh, skills/exobrain-ab/SKILL.md, skills/exobrain-tests/behavior/run.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-tests/unit/test-models.sh, scripts/persist.sh, scripts/mount-isolation.py, skills/exobrain-evolve/SKILL.md]
---

## Problem

Agent behavior is strongly model-dependent, so a behavior run or an A/B result
says something about deployed agents only when it ran on the model those agents
run. The A/B harness hardcoded one model per agent in two scripts, the behavior
runner left the choice to each CLI's own default — which differs per machine —
and nothing recorded which model a behavior run used. Moving to a new model
meant finding every hardcoded name; a run on a machine whose CLI defaults to a
smaller model passed as evidence.

## Pattern

A root `models.json` declares, per agent the harnesses run, the `production`
model and an optional `fast` one, in whatever form the agent's CLI accepts. One
small reader, `scripts/models.sh production|fast <agent>`, prints it (fast
falls back to production; an undeclared agent prints nothing and the caller
decides). Both harnesses default to the production model: the A/B harness
refuses to run without one, the behavior runner uses it unless a case names its
own model, and its run record names the model each agent ran on. An
environment override swaps in the fast model while writing a case.

The doctrine lives in the A/B skill: iterate on the fast model, cite only a
production-model run as evidence.

The file has a JSON schema and a validator shape check (known agents only, a
non-empty production model, no empty fast model, no unknown keys). It counts as
machinery for the land gate and as a framework file a mount may never hold.

## Adapt notes

`models.json` is instance data — the instance declares the models its people
run; the schema and reader are framework copies. An instance whose harnesses
gate a land on recorded runs can also refuse a record whose model is not the
declared production model.
