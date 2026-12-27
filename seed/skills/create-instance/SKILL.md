---
name: create-instance
description: >
  Scaffold a new exobrain instance for the user from the canonical concept. Use
  when the user wants to set up, create, bootstrap, or initialize their own
  exobrain — a personal knowledge base their AI agent loads as context — or when
  they paste the bootstrap prompt from github.com/bo2/exobrain. Interviews the
  user, then generates a working repo (scopes, framework scripts, seed knowledge domains)
  adapted to their answers. Seed-local (under seed/); never copied into instances.
---

# create-instance

You are scaffolding a **new exobrain** for the user, in the directory they're
working in. An exobrain is a version-controlled knowledge base their AI agent
loads as context; the full model is in this repo's `knowledge/exobrain/`. Read
that first if you haven't — especially `entities.md`, `scopes.md`, and
`propagation.md` — so you can explain choices and adapt the structure sensibly.

This file is a procedure. Follow it top to bottom. Explain each step before doing
anything the user would want to approve; don't assume their setup — detect it.

## 0. Get the framework

You need the seed's files to copy from — and the new instance keeps them as its
update-cache, so don't throw the clone away. First confirm where the new exobrain
should live (call it `$DST`) — default to the current directory; make sure it's
empty (or get the user's OK to add to it).

Put the seed at `$DST/src/exobrain-seed/` (gitignored — local cache, never
committed) and call that path `$SRC`:

- Reached this file by cloning `https://github.com/bo2/exobrain` already? Move or
  copy that clone into `$DST/src/exobrain-seed/`.
- Otherwise `git clone https://github.com/bo2/exobrain $DST/src/exobrain-seed`.
- Can't clone at all? Read the raw files from GitHub as needed; the instance starts
  without a cache and `exobrain-evolve` clones one on its first run.

`exobrain-evolve` later reuses or refreshes this same cache (see `propagation.md`).

## 1. Interview

Keep it short — 3–5 questions. Adapt; don't read them robotically.

- **Purpose / who shares it.** Just you? You + family/household? A team/org?
  This sets the scope shape:
  - solo → a `people/<you>/` person scope + a `hosts/<machine>/` host scope under it.
  - family or team → add a shared scope (`groups/<household>/`, `teams/<team>/` —
    any name) and either nest `people/<each>/` inside it, or keep people at the top
    level and let each connect the shared scopes they join (many-to-many).
- **Your handle and this machine's name** (for the person and host scopes).
- **A knowledge domain or two to start** (e.g. `finances`, `home`, a project). Optional — they can add later.
- **Which agent(s)** they'll connect (claude / codex / openclaw).

## 2. Scaffold the structure

Create under `$DST`:

- `AGENTS.md` — copy `$SRC/AGENTS.md`. It's the auto-loaded spec and is already
  generic.
- `README.md` — stamp `$SRC/seed/skills/create-instance/instance-readme.md` (a
  template, not the seed's own `README.md`, which is the "concept + generator" pitch
  and is wrong for an instance). Replace `{{OWNER}}` with the user's handle or the
  group/org name, set the `connect-agent.sh` line to the agent(s) they chose, and
  delete the leading template comment.
- `CLAUDE.md`, `CODEX.md`, `OPENCLAW.md` — copy all three from `$SRC`, whichever agents
  they chose: each agent reads only its own, and the meta-domain links to them.
- `scopes.json`, `scopes.schema.json` — copy from `$SRC` (collection→type labels and the optional auto-load word budgets).
- `tools/` — copy `$SRC/tools/` (the catalog `README.md` + the `example-tool.md` template).
- `skills.schema.json` — copy `$SRC/skills.schema.json`.
- `models.json`, `models.schema.json` — copy from `$SRC`: the production (and fast)
  model each agent's behavior and A/B runs default to; `models.json` is instance data,
  edited when the people of this exobrain run other models.
- `software.json` — copy from `$SRC`: the programs the framework needs, for the instance
  to add its own to.
- `skills.json` — copy `$SRC/skills.json` with every `owner` set to `""`: it registers
  each global skill `force: true`, so it reaches everyone (there is **no `scope` field** —
  the home scope is wherever the `skills.json` lives).
- `mounts.schema.json`, `security.schema.json`, `.gitleaks.toml` — copy from `$SRC`: the
  shapes of the mount charters and the security ledger, and the secret scan's rules.
- `knowledge-reads.json` — copy from `$SRC`: whom the knowledge reads serve, for the
  instance to edit.
- `.claude/settings.json` — copy from `$SRC`: the session-start hooks (the healthcheck
  among them), which `connect-agent.sh` does not write.
- `.gitignore`, `.env.example` — copy from `$SRC`.
- `scripts/` — copy the whole `$SRC/scripts/` directory. These are the framework
  (`connect-agent.sh`, `skills-registry.sh`, `validate-exobrain.sh`,
  `skills-validate.sh`, `skills-status.sh`, `skills-promote.sh`, …). `chmod +x scripts/*.sh`.
- `skills/` — copy the whole `$SRC/skills/` directory, the set `skills.json` registers.
  These ship *in* the instance — e.g. `exobrain-evolve` pulls future changes, and
  `exobrain-tests` lets the instance self-test its own agent behavior.
- **Never copy `$SRC/seed/`.** Everything under `seed/` is seed-local — the
  `create-instance` generator, the feed, the seed's own test driver — and lives only in
  the canonical seed, so `seed/` must not appear in `$DST`.

## 3. Copy the concept (the meta-domain)

Copy two domains whole: `$SRC/knowledge/exobrain/` — entities, scopes, agents, skills,
tools, authoring, propagation — which makes the new exobrain self-documenting, and
`$SRC/knowledge/harness-engineering/`, the doctrine `AGENTS.md`, the meta-domain and the
skills link to. The feed of cards is **not** part of the meta-domain: it
lives under `$SRC/seed/`, which never ships into an instance, so there's nothing to
copy — the instance reads the feed from the seed cache when it evolves.

Then create `adopted-feed.md` **at the instance root** (not in the meta-domain — the
ledger is mutable instance state) as the provenance ledger: a header recording the
**seed repository URL** this instance updates from (the address `exobrain-evolve`
pulls `src/exobrain-seed/` from — `https://github.com/bo2/exobrain`, or the
intermediate seed you built from), plus **one row per feed card currently in
`$SRC/seed/feed/`**, a table row that opens with the card's id, each marked adopted today ("built in at creation"). The instance
starts current, so `exobrain-evolve` only ever processes cards published *after* this
point (see `propagation.md`).

## 4. Seed scopes and content

- Create the chosen scope dirs, each with an `AGENTS.md` (the scope flag):
  - person: `people/<handle>/AGENTS.md` — a short personal-preferences stub.
  - host: `people/<handle>/hosts/<machine>/AGENTS.md` — a machine-config stub.
  - (family/team) each shared scope's `AGENTS.md` too.
- For each starting domain: `knowledge/<area>/README.md` with frontmatter
  (`name`, `type`, `curator`, and a one-line `summary:`) plus a short orientation
  (see `knowledge/exobrain/authoring.md`). The `summary:` feeds the auto-loaded
  knowledge index `connect-agent.sh` generates in step 5, so write it now.
- `workspaces/README.md` — copy from `$SRC`.

Don't write `.exobrain.json` here — `connect-agent.sh` is the sole writer of
connection state and establishes it in step 5 from the flags you pass it.

## 5. Initialize and verify

```bash
cd "$DST"
git init -q
chmod +x scripts/*.sh
scripts/validate-exobrain.sh                                          # must be clean
scripts/connect-agent.sh <agent> --handle <handle> --host <machine>   # connects (writes .exobrain.json), links, installs hooks
scripts/skills-status.sh                                              # sanity-check the registry
```

The `--handle`/`--host` flags let `connect-agent.sh` establish the connection
non-interactively: it name-matches the person/host scopes you created in step 4,
writes `.exobrain.json` (with the `person` id), and links the scope chain without
prompting. If validation fails, fix it before handing off.

## 6. Hand off

Tell the user, briefly:
- Where their exobrain is and how it's structured (one line per top-level dir).
- To open their agent **in that directory** to start using it.
- To fill in `people/<handle>/AGENTS.md` (their preferences) and replace the
  example domain with real ones, then commit (and push, if they want a remote).
- That they can pull future updates anytime with `exobrain-evolve` (no forking;
  their repo stays their own).

## Notes

- **Reuse, don't reinvent.** Everything except the seed content is a copy of
  `$SRC`. The value you add is the interview and the scope shape — not rewriting
  the framework.
- **Don't over-scaffold.** A solo user needs `knowledge/`, `workspaces/`,
  `people/<you>/hosts/<machine>/`, and the framework. Skip shared scopes unless
  they're sharing.
- **Keep secrets out.** Never write real credentials anywhere; `.env` is
  gitignored and `.env.example` only shows variable names.
