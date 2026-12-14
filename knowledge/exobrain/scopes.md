# Scopes

A **scope** is a level at which wiring (skills, tools, agent specs, scripts) can live. The same kind of content can exist at several scopes; deeper scopes override shallower ones at link time.

Scopes apply to the **identity** side of an exobrain. Knowledge domains and workspaces are content, not scopes — see [`entities.md`](entities.md).

## A scope is any directory with an AGENTS.md

The presence of an `AGENTS.md` is the **scope flag**: any directory containing one is a scope. The repo root is the implicit `global` scope. No registry is needed to *identify* a scope — drop an `AGENTS.md` (even a one-line stub) into a directory and it's a scope. Non-scope directories (collection dirs like `people/`, `hosts/`) carry no `AGENTS.md` and are skipped.

This matches the convention that every scope already carries an `AGENTS.md`; it just makes that file load-bearing.

## Scope types and layout

`scopes.json` gives two scopes a type, both read only by the connector:

- **person** — `people/<id>/`: one individual.
- **host** — `hosts/<machine>/` inside a person scope: one of that person's machines.

```json
{ "scopes": [ { "type": "person", "collection": "people" },
              { "type": "host",   "collection": "hosts" } ] }
```

Every other scope has no type — a team, a household, a project is just a directory with an `AGENTS.md`, named as you like (`teams/ads/`, `groups/acme/`). Two layouts work, and mix:

```
teams/ads/people/alex/hosts/laptop/   # nested: teams/ads joins alex's chain by path
people/alex/hosts/laptop/             # independent: alex connects teams/ads, teams/infra, … as extra leaves
```

- **Nested** — a person scope inside a shared scope's directory picks that scope up as an ancestor, with no connection to manage.
- **Independent** — person and shared scopes sit side by side, and a person joins any shared scope by connecting it: many-to-many, and nothing in the person's directory names the scopes they join.

Only the connector reads a scope's type: it name-matches your handle and host to a person and a host scope, and takes your self id for skill owner-match from the person scope (`connect-agent.sh`, `skills-registry.sh`). Every gate — the validator, the authoring review's new-skill proof gate, the land — holds every scope alike.

## Budgets

Every word an agent auto-loads costs tokens in every session, so the spec rules in [`writing.md`](writing.md) § Specs carry numbers, set in the optional `budgets` block of the same `scopes.json` (schema: `scopes.schema.json`):

- `spec_words_root` — the word budget for a root `AGENTS.md` or agent sidecar (`CLAUDE.md`, `CODEX.md`, `OPENCLAW.md`);
- `spec_words` — the same at any other scope;
- `spec_words_for` — one spec's own budget, keyed by its repo path, winning over both;
- `context_words` — the total a connected agent auto-loads (specs plus generated indexes).

`validate-exobrain.sh` refuses a branch that changes a spec past its budget and names the budget and the key that set it; the healthcheck names an agent's total once it passes `context_words`. An unset key takes the reading script's default.

The total depends on the scopes a machine connects, so a machine can set its own: `budgets.context_words` in its `.exobrain.json` wins over this file's on that machine, and a value that is not a positive whole number is named and ignored. The spec budgets have no such override.

```json
{ "scopes": [ { "type": "person", "collection": "people" } ],
  "budgets": { "spec_words_for": { "groups/acme/AGENTS.md": 600 } } }
```

## The local scope

`local/` at the repo root is a standalone **gitignored** scope for private context that must never land in the repo — org identifiers, internal hostnames, anything unpublishable. Every *tracked* scope is visible to anyone with repo access; `local/` is the one layer that stays on the machine, in its main checkout. Like the seed's own `seed/`, it **auto-joins every chain** whenever `local/AGENTS.md` exists — no connection to manage, so its private context and its validator hook (a leak scan, say) always apply there. The first-run wizard creates it; a setup made another way creates `local/AGENTS.md` by hand. It also holds the security findings ledger, `local/security.json` (`security.md` § The ledger), the needs-human ledger, `local/needs-human/` (`needs-human.md`), and the knowledge reads' routine state, `local/knowledge-reads/` (`knowledge-reads.md`).

## Connection and resolution

`.exobrain.json` (gitignored, per machine) stores `connected_scopes` — a list of **leaf** scope paths — and `person`, your id (used for skill owner-match, so it's location-independent of where the person scope sits):

```json
{ "connected_scopes": ["people/alex/hosts/laptop"], "person": "alex", "agents": ["claude"] }
```

Connecting a leaf implies its whole ancestor chain. The wiring algorithm:

1. For each connected leaf, the **scope chain** is the repo root plus every ancestor dir down to the leaf that contains an `AGENTS.md`.
2. Union chains across leaves, dedup shared prefixes, sort **shallow → deep**.
3. Resolve skills / specs / tools across that ordered list, **deepest wins**.

Solo, family, and team layouts, nested or independent, all flow through the same walk. Empty `connected_scopes` = guest mode (global only).

A connected leaf can be **any** scope — any `AGENTS.md`-bearing dir — not only a person/host pinpoint scope or one on a single branch. Because chains are unioned, you may list several leaves on different branches and even a standalone top-level scope (a team's, say) alongside your person/host chain; each joins resolution at its own depth, deepest still winning.

The connector resolves identity by **name-match** — your handle and hostname match a scope by its leaf name (the `people/`·`hosts/` parent is a tiebreaker, not a requirement). Because a name-matched handle *joins* whatever scope already carries it, the interactive wizard lists the people already here and gates the id three ways: a machine login (`admin`, `root`, `ubuntu`, …) is never offered as the default and is confirmed before it is accepted, an id an existing person holds is confirmed as "that's you", and an id a non-person scope holds is refused outright. It then scaffolds the person/host pair and `local/` when absent and offers a checkbox menu of every other connectable scope with person + host pre-checked, so connecting a standalone scope is a toggle, not a hand-edit. Non-interactive callers pass identity as flags — `--handle` / `--host` / `--scope` / `--guest` — and flags **never scaffold**: they connect the deepest existing scope for the handle (host leaf, else person), or nothing but `--scope`, with a notice. Scripted setups (`create-instance`, CI) create their scope dirs first, then connect.

## What we explicitly do NOT scope

| Would-be scope | Why | Where that content lives |
|---|---|---|
| **Instance** | A single agent run is too short-lived to track | Local untracked files in the working dir |
| **Repository** | Knowledge about a codebase belongs with the code | That repo's own `AGENTS.md` |

## Resolution across systems

| System | What merges | How |
|---|---|---|
| **Skills** | Per-`(name, scope, owner)` tier (`always`/`optional`/`unlisted`/`off`) | `skills_resolve` in `scripts/skills-registry.sh` |
| **Sidecar specs** | Each scope's `AGENTS.md` + agent sidecar, linked side by side; the agent reads all | `scripts/connect-agent.sh` |
| **Tools catalog** | Per-tool docs `tools/<name>.md` + overlays at any scope (by tool name) | globbed by scope; deeper scope wins |
| **Behavior cases** | The suite's global cases and the global skills' `tests/behavior/<case>/` + each scope's and its skills' `tests/behavior/<case>/` along a wired chain | `skills/exobrain-tests/behavior/run.sh --scope`; deeper scope wins by case name |

Skills are the only resolver that uses `off` to actively shadow a shallower scope; sidecars and tool overlays merge additively. The `scope` value of a skill entry is the scope's repo-relative path (or `global` / `external`), so the same skill name at two scopes never collides — they link with distinct path-derived suffixes (`name.people__alex`).

## How to override

You don't edit a shallower scope — you add a deeper, higher-priority entry that wins resolution:

```bash
scripts/skills-promote.sh <skill> --scope=<path> --owner=<id> --to=always
scripts/connect-agent.sh <agent> --relink
```

For sidecar specs you *add* a scope's `AGENTS.md` / agent sidecar; `connect-agent.sh` links it next to the others and the agent reads both.

## What goes at which scope

Each kind of thing, scope by scope: [`entities.md`](entities.md) § Where to put a new thing. Bias toward the **lowest scope a thing fits**: a skill you wrote for yourself starts at your person scope, and moves to a shared scope once others adopt it. A shared scope filled ahead of need turns into a graveyard of one-person utilities.
