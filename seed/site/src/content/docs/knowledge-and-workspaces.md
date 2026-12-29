---
title: Knowledge and workspaces
description: Two folders. One holds what is true now, the other holds what you are doing. Keeping them apart is what stops an agent going stale.
---

Drift is what kills an agent's knowledge base: old notes look like current facts, and the agent reports last year's setup with full confidence. An exobrain contains drift by keeping two kinds of content apart.

## `knowledge/`: what is true now

Durable areas: how a system is set up, which conventions hold, what you decided.

- **Edited in place.** When a fact changes, the file changes. No "as of March" in the text. Git keeps the old version, and the area's README says how far its sources were read.
- **Indexed, then read on demand.** Each area's `README.md` carries a one-line summary. The summaries load every session, so the agent knows which areas exist and reads one only when the work touches it.

## `workspaces/`: what you are doing

Time-bound efforts: an investigation, a migration, a spike. Each lives at `workspaces/YYYY/MM/DD-<slug>/`.

- **A dated record.** A workspace is allowed to say something that stopped being true. That is its purpose.
- **Working files have a home.** Queries, scripts and analysis worth keeping live with the work. Throwaway output goes to a gitignored `tmp/`.
- **Workstreams.** A workspace several people share splits into `workstreams/<NNN-slug>/`, one folder per sub-effort, each with its own `README.md`. See [Collaboration](/collaboration/).

## Promotion

When the work ends, its conclusion is **promoted**: written into a knowledge area, not linked from one.

**Nothing that must stay current points to a workspace for the current fact.** Such a link looks like a citation and behaves like a trapdoor: the workspace ages, the link stays, and nothing announces it went stale. Copy the conclusion up and leave the story behind. Naming a workspace as where a fact came from is fine.

## Audited on request

Ask your agent to audit the repository, about once a quarter. It looks for what is stale, contradictory, repeated or dead, fixes what is certain, and asks you about the rest.

## Synthesized, not raw

Both folders hold what was made from data: facts, decisions, analysis, the code behind them. Exports, dumps, statements and scans stay in their own system; the repo keeps the conclusion and the call that fetches the data.

## Go deeper

[Entities](/reference/exobrain/entities/) and [domains](/reference/exobrain/domains/) in the reference.
