---
name: exobrain-knowledge
summary: "Create, distill, curate, audit, or update a knowledge domain: from sources, from a workspace, with an artifact, for what no longer holds, or on schedule."
description: "Build and maintain exobrain knowledge domains — one skill, five modes. create: scaffold a new domain from a broad sweep of your sources plus a code walk, when the knowledge is scattered and no corpus exists. distill: turn an already-collected corpus or workspace into a domain through a grill interview, with alignment verification. curate: interactive upkeep with the curator present — fold one new artifact (doc, transcript, thread, decision) into the right files, or work the open-questions backlog, asking only what targeted lookups can't settle. audit: read an existing domain whole for contradictions between its pages, statements their sources do not show, conclusions that go too far, and gaps; fix what the facts settle, flag the rest. update: autonomous periodic refresh from the domain's sources.json — sweeps recent activity in the domain's connected sources, filters by the horizon test, never asks, never deletes. Use when asked to create/build/scaffold a knowledge domain, distill/promote a workspace into a domain, fold something into a domain, resolve a domain's open questions, audit a domain or check whether it still holds, refresh/update a domain, or ask what changed since the last synthesis."
---

# Exobrain Knowledge

Build and maintain exobrain knowledge domains. One skill, five modes — pick by what already exists (a domain? a collected corpus?) and whether a human is in the loop.

| Situation | Mode |
|---|---|
| No domain yet; knowledge scattered across sources and code | [`create`](create.md) |
| Knowledge already collected (typically a workspace); the risk is misunderstanding, not missing sources | [`distill`](distill.md) |
| Domain exists; fold in one new artifact, or resolve open questions; human reachable | [`curate`](curate.md) |
| Domain exists, nothing new to fold in; the question is whether what it says still holds | [`audit`](audit.md) |
| Domain exists; periodic refresh from recent activity; no human present | [`update`](update.md) |

`distill` and `curate` run the shared interview discipline — [`../../knowledge/exobrain/grill.md`](../../knowledge/exobrain/grill.md).

## Shared foundation (every mode)

A **mounted domain** (listed under its mount's section of the knowledge index, its README at the path the index gives) is a valid target for every mode; change it per root `AGENTS.md` § Mounts (the `exobrain-mounts` skill).

Read this once; each mode's file adds only its own procedure on top.

1. **Read `knowledge/<domain>/README.md`** — frontmatter (`type`, `curator`, `summary`, `timeline`), scope boundaries, and the file index. The README is the map: it says which file owns which concern. Scope design is curator-defined ([`knowledge/exobrain/domains.md`](../../knowledge/exobrain/domains.md) "Breaking a domain into sections") — read the actual layout, never assume a fixed file set.
2. **Set and keep the README `summary:` current** — the one-line frontmatter field stating the domain's scope. Its first sentence is the domain's row in the auto-loaded **knowledge index**, held to the index's word cap ([`knowledge/exobrain/domains.md`](../../knowledge/exobrain/domains.md) → "The README `summary:` and the knowledge index"), so every mode owns it: `create`/`distill` write it when scaffolding; `curate`/`update` refresh it whenever a pass changes what the domain covers. One line, its first sentence within the cap (`validate-exobrain.sh` refuses one past it) — let the body's TL;DR elaborate.
3. **Locate the meta files** — `_meta/sources.md`, and `_meta/open-questions.md` if the domain has one.
4. **Create a worktree before touching files** — `scripts/create-worktree.sh domain-<mode>-<name>` from the exobrain repo root, then `cd` into the path it prints.
5. **Apply [`knowledge/exobrain/authoring.md`](../../knowledge/exobrain/authoring.md) to every write** — horizon test, current-state-only, synthesize-don't-transcribe, don't-transcribe-what-the-source-already-holds, order-of-magnitude framing for drift-prone values, dated citations, gaps-and-conflicts handling, no-duplication-of-drift-prone-facts. Those rules are the canonical source of truth for any writing into a domain; each mode adds only its own flow.
6. **Bookkeeping** — delete what's answered from the domain's `open-questions.md`, adding nothing: what the run could not settle goes into its workspace (`workspaces/YYYY/MM/DD-<slug>/`, the session's own or one made for the run; `authoring.md` § Gaps and conflicts); record inputs and resolved conflicts (which source is canonical, and why) in `sources.md`; if the README frontmatter has `timeline: true`, append one `TIMELINE.md` row for the whole pass (`| YYYY-MM-DD | <author> | <summary> |`, newest at the bottom, append-only). The `Last synthesis:` marker tracks sweep coverage — `update` sets it; the interactive modes leave it untouched.
7. **Land the change** — through the repo's standard git workflow (the [`exobrain-land`](../exobrain-land/SKILL.md) skill): commit (`Domain <mode> <name>: <short description>`), push, open a PR, squash-merge, update the main copy, clean up the worktree. The PR body covers: summary (domain, mode, what was ingested/swept), profile changes (one line per file, in terms of what the reader now knows), conflicts (resolved how, or listed in the workspace).

## Modes

- **[`create.md`](create.md)** — scaffold + breadth collection + code walk + synthesis, from scratch.
- **[`distill.md`](distill.md)** — corpus → domain via the grill, with read-back + quiz verification.
- **[`curate.md`](curate.md)** — interactive upkeep: fold one input or work the open-questions backlog, asking only what lookups can't settle.
- **[`audit.md`](audit.md)** — the whole domain read at once for contradictions, statements their sources do not show, conclusions that go too far, and gaps: what the facts settle is fixed, the rest goes to the run's workspace.
- **[`update.md`](update.md)** — autonomous sweep from `sources.json`, no human present: collect, filter by significance, write additively, flag uncertainty.
