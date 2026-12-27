# Agents

An exobrain serves any AI coding agent — Claude Code, OpenClaw, Codex, others added later. Content is written **universally** by default; agent-specific bits are isolated so they never bleed into another agent's context. This file describes that isolation.

For the skill-loading side of the same machinery, see [`skills.md`](skills.md).

## Supported agents

| Agent | CLI | Marker (in repo) | Per-user config dir |
|---|---|---|---|
| **Claude Code** | `claude` | `.claude/CLAUDE.md` | `~/.claude/` |
| **OpenClaw** | `openclaw` | `.openclaw` | `~/.openclaw/workspace/` |
| **Codex** | `codex` | `.codex/` (a directory, holding its generated project config) | `~/.codex/` |

A marker is the agent's generated surface (or a path beside it), and its presence means *"this agent is wired here — keep it maintained."* Connecting is the human act; from then on the post-merge git hook re-links each agent whose marker exists and silently skips the rest. Disconnecting an agent is removing its marker.

Every marker is therefore a **gitignored path the connector generates**, never a committed path like the `.claude/` directory — that ships in every clone for its `settings.json`, so it proves the clone rather than the choice. `connect-agent.sh` and `exobrain-healthcheck.sh` test the same three paths.

## Universal-by-default

Specs, skills, and docs are written so the same content works for every agent — *"the agent reads `SKILL.md`"*, not *"Claude reads `SKILL.md`."* The universal `AGENTS.md` names no primitives; the per-agent sidecars translate. When a skill genuinely depends on one agent's runtime, mark it `agent: "<name>"` in `skills.json`; the opposite-shaped `skipAgents: [...]` excludes specific agents. See [`skills.md`](skills.md) § Agent filtering.

## Per-scope sidecars

At any scope (the repo root, a shared, person, or host scope, or a standalone scope like `seed/`), three sidecar filenames are recognized alongside `AGENTS.md`: `CLAUDE.md`, `CODEX.md`, `OPENCLAW.md`. Each loads *only* when `connect-agent.sh` runs for that agent. Use them for tooling-primitive names ("use Edit, not Bash sed"), MCP registration commands, and per-agent quirks. Content that applies under all agents goes in the universal `AGENTS.md` at the same scope — never duplicated into each sidecar.

## Per-scope script suffix

Scripts that depend on a specific agent's runtime use a `<name>.<agent>.sh` suffix. Universal scripts have no suffix. The invoker picks the right variant; `connect-agent.sh` doesn't manage these paths.

## Non-interference — enforced

Isolation is enforced at link and fetch time, not by convention:

- The Codex connector writes its context and skills inside the checkout and leaves personal Codex home files and symlinks untouched.
- The linker skips `CLAUDE.md` / `OPENCLAW.md` sidecars when injecting for Codex.
- The fetcher skips external entries tagged for another agent.
- The generated `optional-skills.md` excludes any skill not visible to the running agent.

The rule: **any agent-specific artifact must be invisible to other agents.** If it isn't, the agent filter is the bug.

## Per-agent injection surface

Each agent pulls auto-loaded specs into its prompt differently; the content is identical across agents.

| Agent | Connected-scope specs | Generated indexes |
|---|---|---|
| **Claude Code** | `.claude/CLAUDE.md` `@-import`s `.claude/connected-scopes.md` — a manifest of `@-import`s to each connected scope's *live* source `AGENTS.md`/sidecar (by reference, not copied) | The same `CLAUDE.md` `@-import`s `.claude/optional-skills.md`, `.claude/tools-index.md`, `.claude/knowledge-index.md` |
| **Codex** | The whole composition is written to an in-repo, gitignored `AGENTS.override.md`, read natively — it outranks `AGENTS.md` at the same directory level | Inlined in `AGENTS.override.md` |
| **OpenClaw** | Inlined into the workspace `AGENTS.md`, which the connector writes whole: a fixed header, then a marker block (`<!-- BEGIN exobrain --> … <!-- END exobrain -->`) | Inlined in the same block |

All three deliver the **same content** — each connected scope's specs (shallow→deep) plus the generated indexes — differing in delivery and in how the global scope (root `AGENTS.md`) arrives. Claude `@-import`s a manifest pointing at the *live* source files, so a scope edit shows up without a recompose, and lets the checked-in root `CLAUDE.md` load the global scope; OpenClaw and Codex get the global scope inlined: OpenClaw's sessions start in its own workspace, whose `AGENTS.md` it injects as the agent's operating instructions, so the connector owns that file and copies the root `AGENTS.md` into its marker block — never into `USER.md`, whose injection OpenClaw caps far below the bootstrap budget; Codex's `AGENTS.override.md` *replaces* `AGENTS.md`, so the file must be self-contained.

## `connect-agent.sh` end-to-end

A single run:

1. **Resolve config** — establish `connected_scopes` + the `person` id from one of four sources, in precedence order: explicit flags (`--handle`/`--host`/`--scope`/`--guest`) > existing/parent `.exobrain.json` > the interactive wizard > guest. Identity is name-matched (handle/hostname → a scope by leaf name); the wizard offers a checkbox menu of connectable scopes with person + host pre-checked.
2. **Resolve the skills registry** — walk every `skills.json` in priority order into a plan.
3. **Link always-tier skills** — symlink each into the agent's skills dir as `<name>.<scope-owner>/`. Most agents read it from their context surface (`.claude/skills`, `~/.openclaw/workspace/skills`); Codex scans a repo-local `.agents/skills`, so its skills link there — out of the global `~/.codex`, scoped to this repo. OpenClaw honors a workspace skill symlink only when its target root is trusted in its config — step 8 keeps that list current.
4. **Fetch external skills** — route to `skills/` (always) or `skills-optional/` (optional).
5. **Generate the indexes** — `optional-skills.md` (optional-tier skills), `tools-index.md` (visible tool docs), `knowledge-index.md` (domains + their summaries, then a section per mount — [`mounts.md`](mounts.md)); one capped row per entry, grouped under the path the rows share ([`skills.md`](skills.md) § Index rows).
6. **Compose + inject** — deliver each connected scope's `AGENTS.md` (+ agent sidecar, shallow→deep) and the generated indexes. Claude writes `.claude/connected-scopes.md` — a manifest of `@-import`s to the live source specs — and a `.claude/CLAUDE.md` that `@-import`s that manifest plus each index; Codex writes the self-contained in-repo `AGENTS.override.md` (root scope and root sidecar inlined, since it replaces `AGENTS.md`); OpenClaw gets its workspace `AGENTS.md` written whole — a fixed header, then the same specs and indexes in a marker block, with the root `AGENTS.md` and its root sidecar prepended; text the file carried outside the block is kept once beside it as `AGENTS.pre-exobrain.md`, and the run reports the file's size against the per-file bootstrap budget, a warning past it and never a failed connect. The same step writes `SOUL.md` as a stub that defers to the block (a hand-written one is left alone and named), names a `USER.md` or `MEMORY.md` it finds (root `OPENCLAW.md` § Thin runtime), removes the block an earlier connect left in `USER.md` ([`compat.md`](compat.md)), and puts a marker block in the workspace `.gitignore` — the runtime writes raw capture into `memory/` (a near-verbatim transcript per session reset, plus the dreaming sweep's corpus and candidate logs), and a workspace with a remote would otherwise publish all of it permanently. Files already tracked need untracking by hand; the run says so.
7. **Write the marker and install the git hooks** — Codex's marker, the `.codex/` directory, gets its project config on every run (§ Scripts on PATH); the hooks are rewritten on every run, `--relink` included, so a template change reaches a checkout that connected long ago. What each hook runs: [`machinery.md`](machinery.md) § Git hooks.
8. **Reconcile the OpenClaw runtime config** (openclaw only) — through `openclaw config set`: the real parent dir of every linked skill joins `skills.load.allowSymlinkTargets`, `skill_workshop` joins `tools.deny`, `plugins.entries.skill-workshop.config.autonomous.mode` becomes `off` (root `OPENCLAW.md` § Skills are exobrain files), the bootstrap budgets (`agents.defaults.bootstrapMaxChars` / `bootstrapTotalMaxChars`) are raised to floors that hold the written `AGENTS.md` — past the per-file budget only its head and tail are injected — and `memory.search.extraPaths` gains this checkout's `knowledge/` and each listed mounted domain, so the runtime's semantic recall reaches the domains and not only its own memory files, and `tools.exec.pathPrepend` is set to this checkout's `scripts/` directories (§ Scripts on PATH). The paths are positive per-depth globs, since the indexer cannot exclude a path segment and a domain's `_raw/`/`_meta/` must stay out; indexing sends the matched files to the runtime's configured embedding provider. Four more keep the runtime thin (root `OPENCLAW.md` § Thin runtime): the dreaming sweep (`plugins.entries.memory-core.config.dreaming.enabled`) and the pre-compaction memory flush (`agents.defaults.compaction.memoryFlush.enabled`) are set `false`, `agents.defaults.skills` gains the name of every linked skill — unset, every skill the runtime bundles is described in the prompt — and the OpenAI plugin's `personality` is set `off` where that plugin is configured. When the config routes a model through the Claude CLI runtime, the step also sets `autoMemoryEnabled: false` in that user's `~/.claude/settings.json`, leaving the other settings as they are. Lists are unioned, so entries the human added stay, and a larger budget stays; nothing is written when the config already matches; a missing CLI is reported and the connect carries on. `OPENCLAW_BIN` overrides the binary.
9. **Reconcile the scheduled jobs** (openclaw only) — run `scripts/openclaw-cron-sync.py --scopes <the connected chain>`, so the `crons.json` registries of the connected scopes are what the runtime's scheduler runs. Skipped when no scope in the chain carries a `crons.json` — a checkout that declares no jobs never touches the scheduler, so a relink that resolved no scopes cannot empty it — and from a linked worktree; a missing CLI or a failed sync is reported and the connect carries on.
10. **Run scope hooks** — a connected scope extends the connect with setup of its own. Each scope in the chain carrying an executable `scripts/connect-agent.sh` (every agent) or `scripts/connect-agent.<agent>.sh` (that agent alone) gets it run, shallow→deep, as `<hook> <agent> <target-dir> <scope-dir>`; both run when both exist, universal first. The global scope is skipped — its `scripts/connect-agent.sh` is the connector. A hook that fails is reported and the connect carries on.

`--relink` repeats steps 2–10 without prompting, creates no marker and leaves `.exobrain.json` alone (a `--relink` for an unmarked agent exits before any of this; `--relink` with no agent named runs it once per marked agent, and takes no other flag); `--configure` re-resolves identity (the wizard, or the identity flags); `--wire-sandbox` runs steps 2–6 and stops before hooks, the OpenClaw config, and scope hooks — real wiring for a throwaway copy (a test sandbox, a CI checkout), so a wire-sandboxed checkout counts as connected for claude. For openclaw the mode refuses to run unless `OPENCLAW_WORKSPACE` is set, so the real home workspace is never the implicit target — the guard checks that the variable is set, not where it points, so point it at a throwaway dir.

## Scripts on PATH

`scripts/session-path.sh` composes the PATH an agent session runs commands with, per session and never through a shell profile, so each checkout on a machine — an instance, a seed, a worktree — gets its own:

1. What whoever started the agent put ahead of the machine's own entries (a test harness's stubs, a virtualenv) stays first.
2. The checkout's `scripts/` directories: the root's, then each connected scope's, deepest first. The root's comes first so that a scope hook named after a root script (`connect-agent.sh`, `validate-exobrain.sh`) never shadows it.
3. The login shell's entries the agent's PATH lacks (`$SHELL -lc`, which reads `~/.zshenv` and `~/.zprofile`, never `~/.zshrc`). A desktop client started from the Dock hands its agents the system's bare PATH; with these ahead of it, a session finds `gh` and the same `python3` a terminal session finds.
4. The rest of the agent's PATH, in its own order.

A relative entry, a missing directory, and the `scripts/` directory of any exobrain checkout (this one's are step 2) are dropped.

| Agent | How the PATH reaches its commands |
|---|---|
| **Claude Code** | The `SessionStart` hook `session-path.sh claude` appends it to `$CLAUDE_ENV_FILE`, which Claude Code loads before every shell command: composed fresh each session. |
| **Codex** | `session-path.sh codex` writes `.codex/config.toml`, whose `shell_environment_policy.set.PATH` replaces the PATH Codex builds from the login shell. The connector writes it on connect and relink, and `link-worktree.sh` for each worktree. It is built from the login shell's PATH alone and fixed when written: a tool installed in a new directory reaches Codex at the next relink. Codex applies a project config only in a checkout the person has trusted (`~/.codex/config.toml`, theirs to edit); a worktree takes its main checkout's trust. A `.codex/config.toml` the script did not write is left alone. |
| **OpenClaw** | The connector sets `tools.exec.pathPrepend` to the checkout's `scripts/` directories (step 2), followed by the entries a person added there; the runtime puts them ahead of the login shell's PATH itself (docs.openclaw.ai/tools/exec § PATH handling). The setting is global to the OpenClaw install, so the last checkout connected for OpenClaw is the one on its PATH. Commands run on a remote node do not get it. |

A session keeps the PATH of the checkout it started in. After moving into a worktree, call a script by path (`scripts/<name>`) to run the branch's copy.

## zsh that reads like bash

Agents write bash, and Claude Code and Codex run it in the login shell — zsh on a Mac. There an unmatched glob (`grep -r x --include=*.md`) aborts the command, and an unquoted `$list` stays one word, so a loop over it runs once and often reports no error. Both agents' sessions therefore run zsh with `SH_WORD_SPLIT` and `NO_NOMATCH`. Other differences stay: arrays start at 1, `status` is read-only, `mapfile` does not exist. A person's own terminal is unchanged.

| Agent | How the options reach its commands |
|---|---|
| **Claude Code** | `session-path.sh claude` adds a `setopt` line to `$CLAUDE_ENV_FILE`, skipped when the shell is bash. |
| **Codex** | `session-path.sh codex` sets `ZDOTDIR` to `scripts/zsh/` in the generated config. Its startup files load the user's own and then set the options, for `zsh -c` commands only: a zsh script the session runs, or an interactive zsh, is an ordinary zsh. |
| **OpenClaw** | Not wired. |

## Adding a new agent

To support a fourth agent: pick a marker and a target dir, add a link/inject branch in `connect-agent.sh` (symlink-and-import or marker-block shape), recognize its `<AGENT>.md` sidecar, add it to the agent filter, give its sessions the composed PATH and the zsh options (§ Scripts on PATH), and document its runtime quirks in the root `<AGENT>.md`. The agent-specific bits extend without touching the universal layer. Test: connect each agent in turn on a fresh clone, confirm none sees another's content.

## Worktree context

`scripts/link-worktree.sh` connects a worktree: `create-worktree.sh` calls it, and run with no arguments inside a worktree made some other way it connects that one (the main checkout is refused). It links `.env`, `.env.*` and `.exobrain.json` from the root and one directory down, inherits the generated markdown and Claude's per-machine `.claude/settings.local.json` (permission allowlists, gitignored), and to build real skill directories of individual skill links for every agent surface the connector writes — `.claude/skills` and `.agents/skills`, each with its `skills-optional` sibling. In-tree skill links prefer the worktree's own source, so a branch's skill edits are what the agent loads there, and the always-tier skills the branch's own registry adds or renames are linked too; a main-checkout skill the branch does not hold is left out. Fetched skills use the main checkout's cache when the worktree has no copy. Codex's connect marker is carried, so a relink inside the worktree reaches Codex too: where the main checkout's `.codex/` holds the generated project config, the worktree gets a config of its own, its PATH starting at the worktree's `scripts/`; a bare directory (an A/B sandbox's Codex home) is carried bare. A path the worktree's branch does not gitignore is skipped and named, never left untracked. Existing destination files are preserved, and re-running the helper removes dead links and adds missing ones in an existing worktree — the repair the connection check names for a worktree's links, as after a branch renames a skill. Mounts resolve through the main checkout ([`mounts.md`](mounts.md)).

The links do not reach a scripted Claude session: `claude -p` started inside a worktree loads none of the linked `.claude/*.md` — no connected scope, no index — while the same session started in the main checkout, or in a worktree holding real copies of those files, loads them all. Scripted Claude work that needs the connected context starts in the main checkout.

Wiring Codex inside a worktree replaces the inherited `AGENTS.override.md` symlink with a local composition and leaves the main checkout's file untouched. The healthcheck checks Claude's and Codex's context and resolved always-tier skills in the checkout it runs from, and for a worktree without them names what is missing and the command that links it; connection markers and trunk freshness come from the main checkout. Claude runs it at session start. Codex has no such hook, so there it shows at a land or a run by hand.
