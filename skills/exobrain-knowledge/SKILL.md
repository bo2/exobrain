---
name: exobrain-knowledge
summary: "Create, distill, curate, audit, or update a knowledge domain: from sources, from a workspace, with an artifact, for what no longer holds, or on schedule."
description: "Build and maintain exobrain knowledge domains — one skill, five modes. create: scaffold a new domain from a broad sweep of your sources plus a code walk, when the knowledge is scattered and no corpus exists. distill: turn an already-collected corpus or workspace into a domain through a grill interview, with alignment verification. curate: interactive upkeep with the curator present — fold one new artifact (doc, transcript, thread, decision) into the right files, asking only what targeted lookups can't settle. audit: read an existing domain whole for contradictions between its pages, statements their sources do not show, conclusions that go too far, and gaps; fix what the facts settle, flag the rest. update: autonomous periodic refresh from the domain's sources.json — sweeps recent activity in the domain's connected sources, filters by the horizon test, rechecks the claims whose sources changed, merges what is simple and sure, leaves the rest in a PR for a yes, and ends with a plain-words brief. Use when asked to create/build/scaffold a knowledge domain, distill/promote a workspace into a domain, fold something into a domain, audit a domain or check whether it still holds, refresh/update a domain, or ask what changed since the last synthesis."
---

# Exobrain Knowledge

Build and maintain exobrain knowledge domains. One skill, five modes — pick by what already exists (a domain? a collected corpus?) and whether a human is in the loop.

| Situation | Mode |
|---|---|
| No domain yet; knowledge scattered across sources and code | [`create`](create.md) |
| Knowledge already collected (typically a workspace); the risk is misunderstanding, not missing sources | [`distill`](distill.md) |
| Domain exists; fold in one new artifact; human reachable | [`curate`](curate.md) |
| Domain exists, nothing new to fold in; the question is whether what it says still holds | [`audit`](audit.md) |
| Domain exists; periodic refresh from recent activity; no human present | [`update`](update.md) |

`distill` and `curate` run the shared interview discipline — [`../../knowledge/exobrain/grill.md`](../../knowledge/exobrain/grill.md).

## Shared foundation (every mode)

A **mounted domain** (listed under its mount's section of the knowledge index, its README at the path the index gives) is a valid target for every mode; change it per root `AGENTS.md` § Mounts (the `exobrain-mounts` skill).

Read this once; each mode's file adds only its own procedure on top.

1. **Read `knowledge/<domain>/README.md`** — frontmatter (`type`, `curator`, `summary`, `timeline`), scope boundaries, and the file index. The README is the map: it says which file owns which concern. Scope design is curator-defined ([`knowledge/exobrain/domains.md`](../../knowledge/exobrain/domains.md) "Breaking a domain into sections") — read the actual layout, never assume a fixed file set.
2. **Set and keep the README `summary:` current** — the one-line frontmatter field stating the domain's scope. Its first sentence is the domain's row in the auto-loaded **knowledge index**, held to the index's word cap ([`knowledge/exobrain/domains.md`](../../knowledge/exobrain/domains.md) → "The README `summary:` and the knowledge index"), so every mode owns it: `create`/`distill` write it when scaffolding; `curate`/`update` refresh it whenever a pass changes what the domain covers. One line, its first sentence within the cap (`validate-exobrain.sh` refuses one past it) — let the body's TL;DR elaborate.
3. **Locate the sources file** — `_meta/sources.md`.
4. **Create a worktree before touching files** — `scripts/create-worktree.sh domain-<mode>-<name>` from the exobrain repo root, then `cd` into the path it prints.
5. **Apply [`knowledge/exobrain/authoring.md`](../../knowledge/exobrain/authoring.md) to every write** — horizon test, current-state-only, synthesize-don't-transcribe, don't-transcribe-what-the-source-already-holds, order-of-magnitude framing for drift-prone values, dated citations, gaps-and-conflicts handling, no-duplication-of-drift-prone-facts. Those rules are the canonical source of truth for any writing into a domain; each mode adds only its own flow.
6. **Settle every conflict** by [`authoring.md`](../../knowledge/exobrain/authoring.md) § Gaps and conflicts, in this domain and in any other the change touches, with an entry in `_meta/settled.md`. Read that ledger before writing: a statement it shows as removed comes back only on new evidence.
7. **Bookkeeping** — record inputs in `sources.md`; what the run left undone, such as a source it could not read, goes into its workspace (`workspaces/YYYY/MM/DD-<slug>/`, the session's own or one made for the run); if the README frontmatter has `timeline: true`, append one `TIMELINE.md` row for the whole pass (`| YYYY-MM-DD | <author> | <summary> |`, newest at the bottom, append-only). The `Last synthesis:` marker tracks sweep coverage — `update` sets it; the interactive modes leave it untouched.
8. **Land the change** — through the repo's standard git workflow (the [`exobrain-land`](../exobrain-land/SKILL.md) skill): commit (`Domain <mode> <name>: <short description>`), push, open a PR, squash-merge, update the main copy, clean up the worktree. The PR body covers: summary (domain, mode, what was ingested/swept), profile changes (one line per file, in terms of what the reader now knows), conflicts settled (kept, removed, why). The reply to the user names them too.

## Modes

- **[`create.md`](create.md)** — scaffold + breadth collection + code walk + synthesis, from scratch.
- **[`distill.md`](distill.md)** — corpus → domain via the grill, with read-back + quiz verification.
- **[`curate.md`](curate.md)** — interactive upkeep: fold one input and settle what it conflicts with, asking only what lookups can't settle.
- **[`audit.md`](audit.md)** — the whole domain read at once for contradictions, statements their sources do not show, conclusions that go too far, and gaps: each is settled in the pages.
- **[`update.md`](update.md)** — autonomous sweep from `sources.json`, no human present: collect, filter by significance, recheck the claims whose sources changed, merge what is simple and sure, and brief the person on the rest.
