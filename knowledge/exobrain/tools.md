# Tools

A **tool** is an external system an agent reads from or acts on — a calendar, an email account, a GitHub org, a database, an API. Tools are an optional capability layer on top of *browse the repo* and *connect a local agent*; each is independent, and you set up only the subset you need.

This file covers the *concept and machinery*. The catalog itself — which tools exist, what each does, what credentials it needs — is the set of per-tool docs under [`tools/`](../../tools/) plus any group/person/host overlays.

## Why tools are opt-in

Browsing the repo and connecting an agent are one-time: clone, connect, done. Tools are different — each is its own setup, with its own credentials, prerequisites, and verifier. Some are OS-specific; some require a VPN; some require an account another party grants. Making each tool an independent opt-in keeps onboarding from being all-or-nothing: get a working agent first, then add tools as needs arise.

## Catalog vs. state

Two different things, often conflated:

| Concern | Where it lives | Maintained by |
|---|---|---|
| **Catalog** — what tools exist and how they're set up | one markdown doc per tool: `tools/<name>.md` (global) + overlays at any scope, all tracked | You (or the people of a shared scope) |
| **State** — what's connected on *this* machine | `.exobrain.json` at the repo root, gitignored | Written as you add/refresh tools |

The catalog says *"the calendar tool needs an OAuth token"*; the state says *"calendar is connected on this laptop, verified 2026-06-07."* The catalog is shared truth; the state is per-machine — connecting a tool is an authorization act that differs per host, so it is never committed.

## One doc per tool

Each tool is a single self-contained markdown file, `<name>.md`, where the filename stem is the tool's name. There is no JSON entry and no separate connector doc — the file *is* the connector, and its presence at a scope *is* its registration. Its shape, the scopes a file can sit at and how they resolve, and the use-case glossary onboarding maps goals against are the catalog's own page, [`tools/README.md`](../../tools/README.md).

`connect-agent.sh` regenerates the auto-loaded **tools index** on every relink: one row per tool, its name and the first sentence of its purpose, capped and grouped under the doc path the rows share ([`skills.md`](skills.md) § Index rows). There is no hand-maintained summary table — the index is a pure function of the committed docs.

## State: `.exobrain.json`

Gitignored, at the repo root. Holds the **identity** keys (`person`, `connected_scopes`, `agents` — written by the `connect-agent.sh` wizard) and, optionally, a **tools** block keyed by tool name with per-tool state (`wanted`, `env`, `verify`, `verified_at`) a **mounts** block keyed by mount name (`enabled`, `path` — [`mounts.md`](mounts.md)), and a **budgets** block with this machine's `context_words` ([`scopes.md`](scopes.md) § Budgets). `connect-agent.sh` preserves the tools block when it rewrites identity, so a tool keeps its state even if its doc moves between scopes.

## Connecting a tool

**Propose one when the task needs it.** When a task would be materially better served by a tool that isn't set up on this machine — a not-connected or missing-credential error is the usual sign — name the tool, say what it unlocks for this task, and offer to connect it. Setup involves credentials, so the human drives it; the agent never connects one unasked. A tool the task doesn't need goes unmentioned.

Connecting is per-machine. To connect a tool, follow its doc's **Setup**, then run its **Verify** by hand — or invoke the `exobrain-tools` skill, which automates the flow (`onboard` / `status` / `add <tool>` / `refresh <tool>` / `doctor`): it discovers tools by globbing the scope locations, reads each doc on demand, drives Setup/Verify, and records per-tool state in `.exobrain.json` — never reading or storing a secret value itself.

## Adding a new tool

Follow [`tools/README.md`](../../tools/README.md) § Adding a tool.

## Cross-references

- [`/AGENTS.md`](../../AGENTS.md) → *Tools* — the opt-in rule and per-tool-doc entry point
- [`/tools/`](../../tools/) — the per-tool catalog; [`/tools/README.md`](../../tools/README.md) — a tool file's shape, scopes, use-case glossary, how to add one
- [`scopes.md`](./scopes.md) — how the scope hierarchy resolves tools alongside skills
