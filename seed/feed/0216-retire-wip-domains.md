---
id: 0216
title: Retire the WIP-domain type
date: 2026-12-12
tags: [knowledge, domains]
touches_invariant: false
optional: true
files: [knowledge/exobrain/domains.md, knowledge/exobrain/README.md, skills/exobrain-knowledge/SKILL.md, skills/exobrain-knowledge/distill.md, skills/exobrain-knowledge/create.md, skills/exobrain-knowledge/curate.md]
---

## Problem

A `.wip` domain, a time-bound domain as the shared base of a parallel build, was a
fourth home for work beside workspaces, workstreams and domains. In practice its
design-and-intent content fit a domain and its live coordination fit a workspace, and
the extra type added rules (the suffix, meta files at the root, streams, `distill
--wip`) that every reader of the domain manual paid for. Optional: an instance with a
live WIP domain, or one that relies on the parallel-build grill, keeps the type.

## Pattern

Domains are long-horizon only. The domain manual drops the WIP section and its
exceptions. The knowledge skill drops `distill --wip`, its row in the mode table and
the streams routing in curate. A parallel build keeps its durable design in an
ordinary domain and its time-bound coordination in a workspace.

## Adapt notes

Dissolve any live `.wip` domain first: promote its durable truth into a domain, move
the rest into a workspace, then adopt. Keep the definition-altitude and collision-test
ideas if the instance's grill uses them; they are interview discipline, not a domain
type.
