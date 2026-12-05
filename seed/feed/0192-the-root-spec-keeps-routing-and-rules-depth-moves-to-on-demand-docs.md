---
id: 0192
title: The root spec keeps routing and the rules needed up front; depth moves to on-demand docs
date: 2026-12-05
tags: [agents-md, specs, writing, context-budget]
touches_invariant: false
files: [AGENTS.md, knowledge/exobrain/writing.md, knowledge/exobrain/README.md, knowledge/exobrain/entities.md, knowledge/exobrain/tools.md, knowledge/exobrain/machinery.md, scripts/authoring-review.sh, scripts/validate-exobrain.sh, scripts/exobrain-healthcheck.sh, skills/exobrain-authoring-audit/SKILL.md, OPENCLAW.md]
---

## Problem

The root `AGENTS.md` loads into every session of every agent, and it grows by
accretion: each rule arrives with its examples, its rationale, and the detail
of the mechanism behind it. At several thousand words it costs tokens on every
turn, and the rules that must hold before an agent reads anything else — the
security invariants, worktree-first, auto-persist — sit among paragraphs only a
few tasks ever need.

## Pattern

A rule stays in the root spec when it is **routing** (where to look for X),
when it must hold **before the agent knows which way a task goes**, or when it
has **no on-demand home**. Everything else moves to the doc the agent opens on
that path, and the spec keeps a one-line pointer saying *when* to read it
("before putting any data or file in the repo, read …", "before writing a spec,
naming a branch, or writing a commit message or PR, read …").

No rule is dropped — only its depth moves. Concretely:

- A new `knowledge/exobrain/writing.md` holds what applies to anything written:
  the reader lens with its two echo shapes, spec craft (the stay-or-move
  criteria above, standalone wording, coding discipline, agent-neutral wording),
  the list of recognized UPPERCASE file names, and branch, commit, and PR rules.
  It stays separate from the domain-authoring doc.
- Raw-data detail goes to the entities doc's synthesized-not-raw section, the
  propose-a-tool detail to the tools doc's connecting section, mount operations
  to the mounts doc, validator and review detail to the machinery index.
- The security invariants, worktree-first, and auto-persist stay verbatim.
- Every reference to a moved section — validator and healthcheck messages, the
  authoring-review rubric, skill bodies, sidecars, tests — is repointed.

The seed's root spec went from about 2,950 words to about 1,400.

## Adapt notes

Re-synthesize from your own root spec rather than copying the seed's: keep each
rule your instance relies on, and move its depth to wherever your instance
documents that area. Preserve the security bullets exactly. A/B-test any rule
you consider dropping outright; moving depth with a pointer needs no such proof,
but run the behavior suite over the cases the moved rules drive.
