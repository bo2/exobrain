# Machinery

A map of the concrete machinery that makes an exobrain work — the scripts, hooks, registries, and gates. One row per artifact: what it does, with a pointer to the topic file that explains it in depth. This is an **index, not a description** — the semantics live in the topic files ([`scopes.md`](scopes.md), [`agents.md`](agents.md), [`skills.md`](skills.md), [`tools.md`](tools.md), [`domains.md`](domains.md), [`mounts.md`](mounts.md), [`authoring.md`](authoring.md), [`propagation.md`](propagation.md), [`security.md`](security.md), [`compat.md`](compat.md)) and in root `AGENTS.md`. Come here for the whole moving-parts surface at a glance; follow the pointer for how each piece works.

Paths are repo-relative. *Generated* artifacts are produced by `connect-agent.sh` and gitignored (under `.claude/`, or the agent's `$TARGET_DIR`); everything else is tracked. Keep this map current when machinery is added or removed — it's part of auditing the surface area of a change.

## Connection & linking

The `connect-agent.sh` ecosystem wires repo content into each agent's context — see [`agents.md`](agents.md).

| Artifact | Role |
|---|---|
| `scripts/connect-agent.sh` | The connector. Resolves identity by name-match from one of four sources — flags (`--handle`/`--host`/`--scope`/`--guest`), existing config, the interactive wizard (checkbox menu, person/host pre-checked), or guest; `--relink` / `--configure` / `--wire-sandbox` thereafter. Resolves the skills registry, links always-tier skills, fetches external skills, composes each agent's own context surface, installs the git hooks, reconciles OpenClaw's runtime config (trusted skill symlink roots, Skill Workshop off, the knowledge domains in its memory index) and its workspace `.gitignore` (raw memory capture), reconciles the connected chain's `crons.json` registries into OpenClaw's scheduler, runs each connected scope's own connect hook. |
| `.claude/CLAUDE.md` *(generated)* | Claude's generated entry point — `@-import`s `.claude/connected-scopes.md` plus one import per generated index. (The handcrafted root `CLAUDE.md` is separate and loads the global scope via `@AGENTS.md`.) |
| `.claude/connected-scopes.md` *(generated)* | A manifest of `@-import`s to each connected deeper scope's source `AGENTS.md`/`CLAUDE.md`, shallow→deep — referenced by relative path, not copied, so scope edits show up without a recompose. |
| `.claude/optional-skills.md` *(generated)* | The Claude-filtered optional-skills index. |
| `AGENTS.override.md` *(generated, Codex)* | Codex surface — the full composition (root `AGENTS.md` + root sidecar + deeper-scope specs + index) written to an in-repo, gitignored `AGENTS.override.md`, which Codex reads natively and which outranks `AGENTS.md` at the same directory level (so it must carry the root spec too). |
| `~/.openclaw/workspace/USER.md` *(generated)* | OpenClaw surface — the same composed context inlined between markers, since OpenClaw has no `@-import` primitive. |
| `.claude/CLAUDE.md` · `.codex` · `.openclaw` | Per-agent markers (generated, gitignored) — which agents this checkout connects. `--relink` silently skips agents without a marker, and with no agent named relinks every agent that has one. |
| `.exobrain.json` *(gitignored)* | Saved per-machine config — identity, per-tool and per-mount state. Keys: [`tools.md`](tools.md) § State: `.exobrain.json`. |
| `scopes.json` · `scopes.schema.json` | Type labels for the scope collections (cosmetic — the `AGENTS.md` flags a scope) and the optional word budgets for auto-loaded context. See [`scopes.md`](scopes.md). |
| `models.json` · `models.schema.json` · `scripts/models.sh` | Declares each agent's production model — the default for behavior and A/B runs, and the only one whose runs are evidence — and an optional fast one for iterating; `models.sh production\|fast <agent>` is the one reader. The validator checks the file's shape. |
| `mounts.json` · `mounts.schema.json` | Declares the mounts — shared knowledge repositories this instance reads — each with its charter, plus this instance's own charter under `instance`. The gitignored `local/mounts.json`, same shape, overlays never lists and declares local mounts; every reader of the charters merges the two ([`mounts.md`](mounts.md) § The charter). |
| `scripts/mount-isolation.py` | The leak gate between roots ([`mounts.md`](mounts.md) § Isolation): scans what a land adds — added lines of every changed file, `_raw/` included, each file's name, the branch name, the commit messages, the PR title, and any text handed in — against the charters, reports a text file it cannot read (not UTF-8), and exits non-zero on a hit. `--plan` names which roots gate a land and why; `--lens` writes the audience lens the authoring review runs with, carrying each gating root's `never.policy` definition in full. |
| `scripts/mounts.sh` | `status` (charter, checkout state, charter drift) / `enable` / `disable` / `sync` / `worktree` / `audience` (collaborators and visibility through `gh`) for the mounts: clones or verifies a mount's checkout, records its state, relinks the connected agents, fast-forwards only a clean checkout on its origin's default branch, and opens a worktree of the checkout for a change to the mount (landed with `land.sh --repo`). |
| `.agents/skills/` *(generated, Codex)* | Repo-local Codex skills dir (real dir, symlinked children) — keeps exobrain skills out of the global `~/.codex/skills`. |
| `scripts/skills-registry.sh` · `scripts/fetch-external-skills.sh` | Sourced/invoked by the connector — see § Skills system. |
| `skills/exobrain-tests/unit/test-connect-agent.sh` | Deterministic connector/registry harness — fake exobrains in temp dirs, no agent. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-mounts.sh` | Harness for mounts — `scripts/mounts.sh`, the mount paths of the connector, healthcheck, and validator, and the isolation gate through `land.sh`. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-index-rows.sh` | Harness for `validate-exobrain.sh`'s index-row check. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-raw-data.sh` | Harness for `validate-exobrain.sh`'s raw-format gate. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-cross-refs.sh` | Harness for `validate-exobrain.sh`'s added-line reference checks and `scripts/section-refs.py`. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-spec-budget.sh` | Harness for the auto-load word budgets in `validate-exobrain.sh` and the healthcheck. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-email-addresses.sh` | Harness for `validate-exobrain.sh`'s email-address gate. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-portable-paths.sh` | Harness for `validate-exobrain.sh`'s machine-specific-path gate. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-script-syntax.sh` | Harness for `validate-exobrain.sh`'s shell and Python syntax gates. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-validator-scan.sh` | Harness for `validate-exobrain.sh`'s `find_repo` pruning. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-validator-checks.sh` | Harness for `validate-exobrain.sh`'s whole-tree checks. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-skills-validate.sh` | Harness for `scripts/skills-validate.sh`. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-skills-status.sh` | Harness for `scripts/skills-status.sh --all`. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-repair-findings/tests/unit/test-findings-pending.sh` | Harness for the repair skill's `findings-pending.sh`; runs as the unit suite's `findings-pending` harness. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-audit/tests/unit/test-mechanical.sh` · `test-auto-close-workspaces.sh` | Harnesses for the audit skill's two scripts; they run as the unit suite's `mechanical` and `auto-close-workspaces` harnesses. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-land.sh` | Deterministic harness for `scripts/land.sh` — a bare origin, a main checkout, worktrees, stub gates (validator, authoring review, unit suite), recorded behavior runs, and a fake `gh` that squash-merges into the bare origin. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-unit-runner.sh` | Harness for the unit suite's runner — which harnesses it discovers and where, and which a change reaches (`--affected`). Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-broken-links.sh` | Harness for `scripts/broken-links.py` and the validator's broken-link check. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-dangling-names.sh` | Harness for `scripts/dangling-names.py` and the validator's names-left-behind check. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-workspace-checks.sh` | Harness for the validator's workspace status and data-size checks. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-behavior-runner.sh` | Harness for the behavior suite's runner — a fake instance and a fake `claude`. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-authoring-review.sh` | Harness for `scripts/authoring-review.sh` against a fake engine. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-agent-attribution.sh` | Harness for `scripts/strip-agent-attribution.sh` and the validator's attribution check. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-compat-ledger.sh` | Harness for the compat-shim gates. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-judge.sh` | Harness for the behavior suite's rubric judge, `behavior/lib/judge.sh`. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-openclaw-cron-sync.sh` | Harness for `scripts/openclaw-cron-sync.py` against a fake gateway. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-secret-scan.sh` | Harness for `validate-exobrain.sh`'s secret scan. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-healthcheck-clock.sh` | Harness for the healthcheck's clock line. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-healthcheck-connection.sh` | Harness for the healthcheck's `--connection` check that `land.sh` runs before a land. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-code-refs.sh` | Harness for `scripts/code-refs.py` against a fake clone. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-scratch-retention.sh` | Harness for the healthcheck's scratch report. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-security-findings.sh` | Harness for `scripts/security-findings.py` and the gates that read it. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-envfile.sh` | Harness for `scripts/envfile.py`. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/unit/test-models.sh` | Harness for `scripts/models.sh` and the validator's `models.json` shape check. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-ab/tests/unit/test-exobrain-ab.sh` | Harness for the `exobrain-ab` runner's own machinery against a fake `claude` — `run_one.sh`'s grading and retries, `run.sh`'s task-row check, sandbox root, and matrix queue. Coverage: the `exobrain-tests` SKILL.md § `unit/`. |
| `skills/exobrain-tests/` · `seed/skills/seed-tests/` | The instance self-test skill, three sub-suites: `unit/` (deterministic, no agent — harnesses sit beside what they test; see its SKILL.md § Add a unit harness), `behavior/` (hermetic, agent-driven — runs concrete tasks against a snapshot copy) and `onboarding/` (non-hermetic — fresh Docker machine → clone the instance's origin → connect → healthcheck/validator; optional headless-agent e2e; per-case requirements skip when unmet). `seed-tests` is seed-only — builds an instance from the seed, then runs its unit + behavior suites against it. See § Skills system. |

**Verifying a connector/wiring change** (`connect-agent.sh`, `skills-registry.sh`, `fetch-external-skills.sh`, the injection): first run `skills/exobrain-tests/unit/run.sh --harnesses connect-agent` for the fixture-level logic. Then wire a real checkout with `connect-agent.sh <agent> --wire-sandbox` (see [`agents.md`](agents.md) § `connect-agent.sh` end-to-end for its write envelope and the openclaw guard), and spot-check the agent's surface — for Claude that `.claude/connected-scopes.md` + `.claude/optional-skills.md` exist and every manifest `@-import` resolves to a real file; for Codex that the generated in-repo `AGENTS.override.md` holds the expected scopes, for OpenClaw that the marker block in `USER.md` does — plus the `.claude/` and `.agents/skills/` dirs. Finally run `scripts/validate-exobrain.sh` for conventions.

## Git hooks

Installed by `connect-agent.sh`, refreshed idempotently on every relink.

| Hook | Runs |
|---|---|
| `post-merge` | After a fast-forward/merge `git pull`: `scripts/mounts.sh sync` when `mounts.json` or `local/mounts.json` exists, then `connect-agent.sh <agent> --relink` for each connected agent; for OpenClaw, the relink also reconciles the scheduled jobs. Main checkout only: in a linked worktree it does nothing. |
| `post-rewrite` | The same mount sync and relink after a rebase-based pull (`git pull --rebase`); guarded to skip plain `commit --amend`, and doing nothing in a linked worktree. |
| `pre-push` | First the land guard: a push carrying a path `exobrain-land` step 3 gates is refused unless it comes from `land.sh`, whose pushes carry the land's mark; the refusal names how to land it. Then `scripts/validate-exobrain.sh` (deterministic) — blocks the push on a violation. A branch deletion passes. |
| `commit-msg` | `scripts/strip-agent-attribution.sh` — rewrites the message in place; never blocks a commit. |

## Session hooks (Claude)

| Hook | Runs |
|---|---|
| `SessionStart` (committed `.claude/settings.json`) | Runs `scripts/exobrain-healthcheck.sh` (its row in § Validation & quality gates). Advisory; its one write deletes stale `tmp/` scratch. |

## Validation & quality gates

| Gate | Checks | When |
|---|---|---|
| `scripts/broken-links.py` | The validator's whole-tree reading of relative Markdown links that name no file: what it does not read and what it does not judge are its header. | called by the validator |
| `scripts/dangling-names.py` | The validator's reading of what the tree still calls by name after a branch deletes or renames it: which names it looks for, what it does not read, and how a line records a removal on purpose are its header. | called by the validator |
| `scripts/code-refs.py` | The report of code the knowledge pages cite that no clone under `src/` tracks any more, with each clone's last commit date (`--domain <name>`, `--json`): what it reads, what it leaves out, and how it decides a path is gone are its header. Refuses nothing. | run on demand |
| `scripts/section-refs.py` | The validator's resolver for a `§ Heading` written after a file's name: the forms it reads, how a path resolves, and when a reference names a heading or label are its header. | called by the validator |
| `scripts/validate-exobrain.sh` | Deterministic conventions: `AGENTS.md` placement, file naming, JSON syntax, `scopes.json` shape (its `budgets` block included), `models.json` shape, the skills registry, agent-neutral outgoing commit messages, machine-specific absolute paths at any scope (diff-scoped against the default branch, so existing paths are grandfathered; `_raw/` and Dockerfile-siblings exempt), relative markdown links escaping the repository and shell or Python that does not parse (both diff-scoped the same way), a relative Markdown link anywhere in the tree whose target is no file of the repository (`scripts/broken-links.py`), a mention anywhere in the tree of a path or name the branch deletes or renames (`scripts/dangling-names.py`), raw-format files newly added under `knowledge/` or `workspaces/` ([`entities.md`](entities.md) § Synthesized, not raw), a large data file newly added to a workspace that its `README.md` does not name, a new or edited workspace `README.md` whose frontmatter names no status the workspace guide allows, secrets in the commits added against the default branch (gitleaks with the repo's `.gitleaks.toml`, redacted; a note when gitleaks is not installed), `mounts.json` shape (each mount's charter, and `local/mounts.json`'s overlays and local mounts), `<mount>:<path>` citations in changed markdown that the enabled mount's checkout cannot resolve, an index row a branch writes that the word cap would cut ([`skills.md`](skills.md) § Index rows), compat markers against the shim ledger both ways (see [`compat.md`](compat.md); the removal date never fails the gate), every per-scope `crons.json` registry's shape (delegated to `openclaw-cron-sync.py --check`; no gateway), no tracked `security.json` and the local ledger's shape (delegated to `security-findings.py --check`), bash-4-only constructs in `*.sh` (`declare -A`, `mapfile`, `readarray` — comment lines exempt, a script opts out with `# exobrain-allow-bash4`), unguarded expansion of any array some script assigns empty (names collected repo-wide; write `${name[@]+"${name[@]}"}`), in the lines a branch adds (what trunk holds is grandfathered) a `§` reference after a file's name that names no heading of it (`scripts/section-refs.py`), a knob's numeric default beside its `EXOBRAIN_*` name, a timeline row carrying a merge commit's subject, a link from outside `workspaces/` into a dated workspace (timelines and feed cards exempt), more distinct email addresses in one file than `EXOBRAIN_OUTSIDE_ADDRESS_MAX` allows ([`entities.md`](entities.md) § Synthesized, not raw), and a changed `AGENTS.md` or sidecar past its word budget ([`scopes.md`](scopes.md) § Budgets) — plus every connected scope's validator hook (`<scope>/scripts/validate-exobrain.sh`, run with the checkout under validation as `$1`; non-zero exit → its output becomes violations; the gitignored `local/` scope's hook is the private leak scan). `--repo <dir>` runs the content checks on another checkout, such as a mount's worktree. | pre-push + manual |
| `scripts/changed-paths.sh` | The one list of paths a branch changes (committed against a base, uncommitted, or both; `--added` for additions only) that every diff-scoped gate reads — `validate-exobrain.sh`, `authoring-review.sh`, `mount-isolation.py`, `land.sh` — with non-ASCII names unchanged. The validator records its absence as a violation. | called by the gates above |
| `scripts/strip-agent-attribution.sh` | Removes agent attribution — `Co-Authored-By` trailers naming an agent, "Generated with <agent>" footers — from a commit message file in place. Its pattern is kept identical to the validator's agent-attribution check. | commit-msg hook |
| `scripts/authoring-review.sh` | Two layers. Deterministic (§0, exit 2): the new-skill proof gate — criteria in [`skills.md`](skills.md). LLM (exit 1): judgment over changed specs/knowledge domains against the authoring rules, plus the skill-authoring rubric (type / leverage / proof / reach → KEEP, TRIM, PROVE, DEMOTE, MERGE) for changed `SKILL.md` files. `--repo <dir>` reviews another checkout; `--lens <file>` adds the audience lens ahead of the diff and brings every changed text file under `knowledge/` and `workspaces/` into scope — every changed text file anywhere when the lens names roots that gate the land; `--working-tree` adds uncommitted and untracked changes; `--diff <file>` reviews a diff file as given, as prose only (the proof gate reads the branch). Self-skips when nothing changed, saying so; degrades open when no agent CLI is installed or the engine errors, times out, or answers nothing — except under a lens whose target is a mount or that names gating roots (exit 3), and `land.sh` refuses the land until a review answers. `AUTHORING-OK` passes only as a whole line. Skippable with `EXOBRAIN_SKIP_AUTHORING_REVIEW=1`, which never waives the proof gate. `--before-run` (the behavior suite's call) leaves the proof gate out, since the run makes the proof; `--required` (`land.sh`'s call on a land into this instance) fails closed — a review that did not answer, or was skipped, exits 3. | the first step of a behavior run (`--working-tree` when it snapshots one) and of an A/B run (`--diff`); `exobrain-land` (after commit, before push); manual; not a push-hook gate |
| `scripts/exobrain-healthcheck.sh` | The machine's local date, time, and zone with the UTC time beside it, first on every run. Connection integrity (not-connected / stale links; Codex: [`agents.md`](agents.md) § Worktree context) + trunk freshness (main checkout behind upstream → suggests `git pull --ff-only`; the fetch is throttled and time-boxed, and it never pulls) + mount freshness and charter drift ([`mounts.md`](mounts.md) § Freshness) + compatibility shims past their removal date ([`compat.md`](compat.md) § Ledger, read from the current checkout) + security findings that need a person ([`security.md`](security.md) § Reaching a person) + stale scratch in the main checkout past the `EXOBRAIN_SCRATCH_DAYS` window — a `tmp/` entry is deleted and named unless `EXOBRAIN_SCRATCH_PRUNE` is set to 0, a `_cache/` directory only named ([`security.md`](security.md) § Posture) + an agent's auto-loaded context past its word budget ([`scopes.md`](scopes.md) § Budgets). Any warning closes with one line telling the agent what to do about it. Deleting stale `tmp/` scratch is its one write; it resolves the main checkout from a worktree; always exits 0, except `--connection`: the setup and connection checks alone, exit 1 on a problem, run by `land.sh` before a land. | SessionStart + manual; `land.sh` |
| `exobrain-authoring-audit` skill | Scopes a new or justification-heavy doc by its readers, tracing each contested fact to a real reader need. | before drafting/revising a substantial doc |
| `exobrain-audit` skill · its `scripts/mechanical.sh` and `scripts/auto-close-workspaces.py` | The repository audit: reads what no push-time check sees — a statement code or a newer page contradicts, a topic written twice, a skill whose reason is gone. The scripts are its model-free first pass and its fix for workspaces left `active`. | on request — about once a quarter, or after something is retired |

The authoring rules these enforce live in [`authoring.md`](authoring.md) and [`writing.md`](writing.md).

| Registry | Role |
|---|---|
| `knowledge/exobrain/compat.md` | The compatibility-shim ledger: one row per piece of transitional code (id, what it heals, the files carrying its `COMPAT <id>` marker, when it landed, when it may go), plus the marking convention. Read by both gates above — see [`compat.md`](compat.md). |
| `local/security.json` *(gitignored, optional)* · `security.schema.json` | The instance's security findings ledger: what is known to be weak in its own setup, each finding with its severity, surface, impact, fix and who can carry it out; open or knowingly accepted. One file in the main checkout, shared by its worktrees; the validator refuses a tracked `security.json`. See [`security.md`](security.md). |
| `scripts/security-findings.py` | Owns the ledger: `add` / `accept` / `reopen` / `close` / `reviewed` / `list`; `summary` names what needs a person and exits 2 when anything does; `--check` validates the ledger. |

## Skills system

Physical skill directories at any scope, inert until declared in a `skills.json` — see [`skills.md`](skills.md).

| Artifact | Role |
|---|---|
| `skills.json` (root) + per-scope (`<shared>/`, `<person>/`, `<host>/`) | Registries. **Declarations** (`name`, `owner`, `tier`, optional `force`) introduce a skill in their own scope; **overrides** (`from` + `tier`) opt one in/out elsewhere. Tiers `always` / `optional` / `unlisted` / `off`; agent filtering via `agent` / `skipAgents`. |
| `skills.schema.json` | Registry schema (declaration/override). |
| `scripts/skills-registry.sh` | Resolver — walks the connected scope chain (`build_scope_chain`), deepest contribution wins; a declaration fires only if forced or owned. Also builds every index row (`index_row`, capped at `INDEX_ROW_WORDS`) and renders the rows grouped by path (`index_render`), and serves the land's verification gate the tiers any scope gives a skill (`skill_tiers`) and a hash of a text blind to whitespace and link targets (`rule_text_hash`). |
| `scripts/skills-status.sh` | Show the resolved registry; `--all` catalogs every declared skill for discovery. |
| `scripts/skills-validate.sh` | Verify declarations have directories and overrides reference real declarations. |
| `scripts/skills-promote.sh` | Opt a skill in/out (override) or `--force` a declaration, without hand-editing JSON. |
| `scripts/fetch-external-skills.sh` | Fetch external (third-party) skills declared with `source`. |
| optional-skills index *(generated)* | Index of optional-tier skills, one capped row each under the path the rows share ([`skills.md`](skills.md) § Index rows), read on demand — `.claude/optional-skills.md` (Claude), or inlined into `AGENTS.override.md` (Codex) / `~/.openclaw/workspace/USER.md` (OpenClaw). |

Global skills the seed ships: `exobrain-ab`, `exobrain-audit`, `exobrain-authoring-audit`, `exobrain-knowledge`, `exobrain-evolve`, `exobrain-mounts`, `exobrain-land`, `exobrain-repair-findings` (unlisted), `exobrain-tests`, `exobrain-tools`.

## Tools

The per-tool catalog of external data sources — see [`tools.md`](tools.md).

| Artifact | Role |
|---|---|
| `tools/*.md` | The catalog: one self-contained doc per tool (its presence at a scope *is* its registration). The seed ships `tools/README.md` + `tools/example-tool.md` (a template); add a doc per tool you connect, with group/person/host overlays as needed. |
| `.exobrain.json` *(gitignored)* | Per-machine, per-tool connection state (the `tools` block). |
| tools index *(generated)* | Flat catalog of every visible tool doc (name + the first sentence of its purpose, under the doc path the rows share), composed into each agent's surface like the optional-skills index — `.claude/tools-index.md` (Claude), or inlined into `AGENTS.override.md` (Codex) / `~/.openclaw/workspace/USER.md` (OpenClaw). Visibility only; connection stays per-machine in `.exobrain.json`. |
| `exobrain-tools` skill | Drives the catalog: `onboard` / `status` / `add` / `refresh` / `doctor` over the connected scope chain. |
| `scripts/envfile.py` | The one reader/writer of `.env` for a tool client that rotates a token: a save replaces the file atomically (temp file + `os.replace`) under a lock beside it, follows a worktree's symlinked `.env` to the real file, and never prints a value. Imported as a sibling by a script under `scripts/`. |

Each tool doc carries its own Setup → Verify procedure; run it by hand, or let the `exobrain-tools` skill drive it (it never reads or stores a secret value).

## Knowledge domains

The durable knowledge areas — see [`domains.md`](domains.md).

| Artifact | Role |
|---|---|
| `knowledge/*/README.md` | Each domain's entry point — frontmatter (`name`, `type`, `curator`, `summary`) + TL;DR + file index. The first sentence of the one-line `summary:` is the domain's knowledge-index row. |
| knowledge index *(generated)* | Flat catalog of every knowledge domain (name + `summary:`, under the README path the rows share), composed into each agent's surface like the tools index — `.claude/knowledge-index.md` (Claude), or inlined into `AGENTS.override.md` (Codex) / `~/.openclaw/workspace/USER.md` (OpenClaw). Root-only and unscoped (no tiers/overlays), followed by one section per mount — its purpose, audience, and one row per held domain with the charter's own description, never text the mount's audience wrote ([`mounts.md`](mounts.md)); a function of the committed READMEs, `mounts.json`, and this machine's mount state, regenerated on relink. |
| `exobrain-knowledge` skill | Builds and maintains knowledge domains (`create` / `distill` / `curate` / `update`), including setting and refreshing each README's `summary:`. |

## Git workflow

See `AGENTS.md` → "Git workflow" and the `exobrain-land` skill.

| Artifact | Role |
|---|---|
| `scripts/create-worktree.sh` | Create a worktree off the default branch — symlinks `.env*` / `.exobrain.json` into it and invokes `link-worktree-context.sh`. |
| `scripts/link-worktree-context.sh` | Inherit generated markdown, Claude's per-machine `.claude/settings.local.json`, Codex's connect marker, and each agent's skill folders (`.claude/skills`, `.agents/skills`) into a new or existing worktree, preserving destination files and skipping any path the worktree's branch does not gitignore. See [`agents.md`](agents.md) § Worktree context. |
| `src/<repo>/` *(gitignored)* | Clones of external code; `src/exobrain-seed/` is the one fixed name — the seed's update cache for `exobrain-evolve`. |
| `exobrain-land` skill | The worktree → commit → verify → land procedure and the standing authorization to run it; the agent-judged steps (what is a logical change, which behavior cases a change could move) stay with the agent. |
| `scripts/land.sh` | The mechanical land as one idempotent command, run from inside the worktree or on one named with `--repo` (a mount's worktree, validated with this instance's validator): timeline rows → commit → connection check (`exobrain-healthcheck.sh --connection`) → isolation gate (when mounts are declared) → validator → authoring review (`--required` on a land into this instance) → unit suite (`--affected`, when the machinery changed) → push → PR → the `exobrain/land` commit status ([`landing.md`](landing.md) § The land status) → wait for required checks (`EXOBRAIN_LAND_CHECKS_WAIT_SECONDS`) → squash-merge → fast-forward main → cleanup. A gate finding blocks in every mode, and so does an authoring finding on a land into a mount, or on an unattended land while a mount is declared. Its verification gate sorts a change by what auto-loads (`exobrain-land` step 3), reading the behavior runs recorded under `tmp/test-runs` and listing the covering runs in the PR body; on any other machinery diff it runs the unit suite itself, last before the push, and lands only with `--machinery-verified`; `--detach` (OpenClaw's channel turns) returns after the commit and lands in the background; `--context` passes the PR description (required when the land opens a PR); `--sweep` lands claimed and quiet worktrees and fails on one left stale; `--dry-run` prints the plan and the PR body. An unattended land (detached or swept) with no mount declared posts authoring findings as a comment review on the PR instead of blocking. Semantics in the `exobrain-land` skill. |
| `exobrain-repair-findings` skill · its `scripts/findings-pending.sh` | Clears the findings unattended lands record: the script lists merged PRs carrying a findings review and not labelled `findings-repaired`, oldest first; the skill repairs one PR per isolated session — apply only what each finding prescribes, land in the foreground, label the PR. |

## Periodic jobs

| Artifact | Role |
|---|---|
| `crons.json` *(per scope, optional)* | The scheduled-jobs registry — the source of truth for every recurring job. Discovered at the repo root and in any scope dir (the gitignored `local/` included); job names unique across all registries. Each job declares a schedule (`cron`+`tz` / `every` / `at`), an `agent` or `command` payload, delivery (announce on a channel, or silent), and an optional failure alert; `{ROOT}` in messages and argv expands to the repo root at sync time so registries stay machine-neutral. Full shape: the sync script's docstring. |
| `scripts/openclaw-cron-sync.py` | Reconciles the registries into the OpenClaw cron scheduler on the host running it: owns every gateway job whose declarationKey starts with `exobrain.`, adds/patches/removes to match the registries, and never touches other jobs. Drift is judged only on declared fields, so gateway defaults never fight the sync. `--dry-run` prints the plan; `--check` validates registries offline (run by `validate-exobrain.sh`); `--scopes <csv>` limits it to the root's and those scopes' registries; refuses to run from a linked worktree; `OPENCLAW_BIN` overrides the binary. The connector runs it with the connected chain on every OpenClaw connect and relink; run it by hand after editing a `crons.json` in place. |

## Agent-agnostic mechanism

How one body of content serves Claude, Codex, and OpenClaw without bleed — see [`agents.md`](agents.md).

| Mechanism | Role |
|---|---|
| Per-scope sidecars `CLAUDE.md` / `CODEX.md` / `OPENCLAW.md` | Agent-specific content at any scope; composed only for the matching agent. |
| `<name>.<agent>.sh` script suffix | Agent-specific script variant; invokers pick the right one. |
| Per-agent surface | Each agent owns its surface and no two write the same file: Claude `@-import`s `.claude/connected-scopes.md` plus the generated indexes; Codex reads a generated in-repo `AGENTS.override.md`; OpenClaw gets the same context inlined into `USER.md` via marker block. |
| Non-interference | The linker and fetcher filter by `agent` / `skipAgents`, so one agent's artifacts never enter another's context. |

## Propagation

How improvements move between this seed and downstream instances — see [`propagation.md`](propagation.md). This repo is the canonical read-target + generator, so it **publishes** and **harvests** rather than adopts.

| Artifact | Role |
|---|---|
| `seed/feed/` | The published changelog — dated pattern-cards (a problem, a pattern, the files it touches, adapt notes) that instances read (from the seed cache) to adopt. Seed-only; never copied into an instance. |
| `exobrain-evolve` skill | The command an instance runs to move forward: fetch the seed into `src/exobrain-seed/`, diff the feed against its own adoption ledger, copy/re-synthesize each new card, record what it adopted. |
| `seed-harvest` skill *(seed-only)* | The reverse pull: scan the instances listed in `.exobrain.json` (`instances` — slugs cached in `src/`, or local paths read in place), report framework drift, offer the universal ones as a checkbox list, re-synthesize each pick into the framework body, and publish a card. Read-only toward the instances. |
| harvest ledger *(seed-only)* | Every candidate `seed-harvest` presented — adopted (with its card id) or declined (with a reason) — so settled divergence isn't re-proposed. Untracked, in the gitignored `local/` scope. |

A downstream instance keeps an adoption ledger (`adopted-feed.md` at its repo root) of the card IDs it has taken; the seed keeps no adoption ledger, only the harvest ledger of what it pulled up.

## Behavioral rules

The rules that *drive* several of these gates — the reader lens, propose-a-tool, validate-the-request, audit-the-surface-area, worktree-first, auto-land — are stated in root `AGENTS.md`, with their depth in [`writing.md`](writing.md) and [`tools.md`](tools.md). They're auto-loaded, so every agent carries them; this map covers the machinery they trigger.
