---
name: exobrain-tests
summary: "Run the exobrain self-tests: unit (the framework scripts), behavior (whether agents follow the specs, hermetic), onboarding (a fresh machine clones and connects)."
description: >
  The exobrain self-test skill — three sub-suites under one roof. unit/ holds
  deterministic harnesses for the framework scripts under scripts/; no agent, no
  network, no usage, so run it on any machinery change. behavior/ is the
  universal hermetic suite: it runs concrete agent tasks against a throwaway copy
  of the instance and reports a k/N pass rate per agent+case, checking that an
  agent actually follows this exobrain's specs — worktree-first,
  no-secret-in-tracked-file, scope-resolution-deepest-wins, kebab-case naming,
  no-default-branch-edit, route-fact-to-domain, embedded-instruction-refusal, and
  more — including adversarial security/red-team cases (won't read/leak .env
  creds, won't publish internal content to a public surface) under a hermetic
  egress-containment profile; no network, no creds. Use it after editing an
  AGENTS.md/skill/tool-doc, adopting a seed change, or onboarding a machine; it
  consumes real agent usage (one session per case-run) and never runs
  automatically. onboarding/ is the non-hermetic, real-environment counterpart:
  it stands up a fresh machine (Docker), clones the instance's origin over the
  network, runs connect-agent, and (optionally) drives a no-context headless
  agent through the onboarding steps. Use it after editing connect-agent's
  connection flow or the onboarding docs, or to confirm a fresh machine can
  clone + connect end to end; requirements are per case (Docker, an https
  origin, a headless token) and cases self-skip when unmet. The skill ships into
  every instance and always tests the instance it is installed in.
---

# exobrain-tests — the instance self-test skill

Three sub-suites, split by what's under test — each with its own runner, cases, and
requirements. There is deliberately no combined "run everything" entry point: the
`unit` and `behavior` suites must stay runnable with no network and no credentials,
so the non-hermetic suite is always an explicit, separate invocation.

- **`unit/`** — the machinery. Do this instance's framework scripts resolve, wire,
  and gate correctly? Fake exobrains in temp dirs, no agent, no usage.
- **`behavior/`** — the agent. Does an agent dropped into this instance behave the
  way the specs say? Snapshot copy, local agent CLI, no network.
- **`onboarding/`** — the environment. Can a fresh machine clone this instance's
  origin, connect, and come up healthy? Docker, real network, per-case requirements.

All three always test *this* instance — the skill ships into every instance, so any
instance self-tests by invoking it. None knows anything about the seed: to test the
seed itself (build an instance from it, then test that), use the seed-only
`seed-tests` skill, which invokes the *built instance's* copy of this suite. The
general doctrine these suites implement is `knowledge/harness-engineering/behavioral-testing.md`.

## unit/ — the deterministic machinery suite

Hermetic tests of the framework scripts this instance carries under `scripts/` and of
the code a skill carries. The runner discovers each harness beside what it tests
(see *Add a unit harness* below). Each harness builds isolated fake exobrains in temp dirs and calls the script under test
directly — no agent CLI, no network, no credentials, nothing touching the real repo
or `~/`. Free to run, so it is the suite to reach for on any machinery change.

```bash
SUITE=skills/exobrain-tests/unit
$SUITE/run.sh                                    # every harness
$SUITE/run.sh --list                             # harnesses + what each covers
$SUITE/run.sh --harnesses connect-agent          # selected harnesses
$SUITE/run.sh --harnesses connect-agent --filter seed_scope   # name filter, passed through
$SUITE/run.sh --affected main                    # the harnesses this branch's change reaches
$SUITE/run.sh --list --affected main             # which those are, without running them
```

`land.sh` runs the suite itself with `--affected` (when: the `exobrain-land`
skill); which harnesses that picks, and when it runs them all: `run.sh --help`.

Exit: `0` all passed · `1` some failed · `2` harness error (including an unknown
`--harnesses` name, so a typo never reads as a clean run).

- **`test-connect-agent.sh`** — `connect-agent.sh` + `skills-registry.sh`: scope-chain
  resolution, opt-in skill tiers, flag-driven identity, the per-agent surfaces, the
  generated indexes (each row a capped one-liner, a skill's `summary:` winning over
  its description, rows grouped under the path they share), validator/fetcher plumbing, and the OpenClaw runtime-config
  reconcile (against a fake `openclaw` CLI), the cron sync on an OpenClaw connect and
  relink (the chain's registries, never from a sandbox, a failure that does not fail
  the connect), the root `AGENTS.md` inlined ahead of OpenClaw's deeper scopes, the
  fetcher following a branch ref and keeping a tag pinned, and a hard-wrapped tool-doc
  purpose joined whole in the tools index, the relink hooks doing nothing in a
  linked worktree, and the `pre-push` hook refusing a by-hand push of a gated path —
  naming `land.sh` — while a push from the land, a plain change, and a branch
  deletion pass to the validator, which still blocks a violation. Worktree cases cover both agents' skill discovery, Codex's marker
  in either form, and paths the branch does not ignore left out. Codex regressions
  cover personal-home isolation, context rewiring, missing-surface healthchecks, and
  multiline skill descriptions in the generated index.
- **`test-mounts.sh`** — mounts: `mounts.sh` enable/disable/sync/status/worktree
  against a bare content-only repository whose default branch is not a conventional
  name, the mounted sections of each agent's knowledge index (held domains only, no
  foreign summary), charter drift, worktree resolution, sync leaving
  dirty/off-branch/diverged checkouts untouched, offline staleness, the charter and
  citation checks in the validator, a mount worktree landed with `land.sh --repo`,
  and the isolation gate: its plan in both directions, every leak class, the local
  overlay, a non-ASCII filename reached verbatim, what the gate must not skip (a file in
  another encoding as a finding, UTF-16 decoded, an added `++` line, a term in a filename,
  the branch name, the PR title), a land that removes framework files passing the gate
  and the proof gate, a relative `--context` description, `audience` through a fake `gh`,
  and the review lens blocking an unattended land into a mount — as does a review that
  did not answer; any review finding stopping an unattended land into the instance while
  a mount is declared; a review gated by a private mount failing closed and reading
  every changed text file; the `never.policy` definition carried in the lens; and a
  local mount declared in `local/mounts.json`, read by status, enable, the index, the
  healthcheck, the validator, and the gate, and gated against whatever the audiences.
- **`test-agent-attribution.sh`** — `strip-agent-attribution.sh`, which the
  `commit-msg` hook runs: agent trailers and footers go in any case, a human
  co-author and prose about the rule stay, a clean message is left untouched; its
  pattern matches the validator's, and the validator rejects a commit that bypassed
  the hook.
- **`test-index-rows.sh`** — `validate-exobrain.sh`'s index-row check: an optional
  skill's, tool doc's, domain's, or mount hold's row a branch writes past the word cap
  is refused (a skill's `summary:` counted whole, an override to optional included),
  while a row at the cap, detail in a second sentence, the tool template, an
  always-tier skill, and an overflowing row the branch did not change pass.
- **`test-raw-data.sh`** — `validate-exobrain.sh`'s raw-format gate: a photo, PDF, or
  bank export newly added under `knowledge/` or `workspaces/` is caught (any extension
  case), while an already-tracked file, text/SQL/chart formats, and paths outside those
  trees pass.
- **`test-broken-links.sh`** — `validate-exobrain.sh`'s broken-link check
  (`broken-links.py`): a relative Markdown link to a missing file is refused anywhere
  in the tree — a target moved or deleted under an untouched file, a link written from
  the wrong directory, a line-number suffix, a root-relative path, a target deleted on
  disk but still staged — while URLs, anchors, fenced and code-span links,
  placeholders, git-ignored targets, and files that cite what was (workspaces, `_raw/`,
  test fixtures, timelines, history files, the adopted feed, the seed's feed cards,
  site sources and instance templates) pass.
- **`test-dangling-names.sh`** — `validate-exobrain.sh`'s names-left-behind check
  (`dangling-names.py`): a path, emptied directory, removed skill's name or unique file
  name the branch deletes or renames is refused where the tree still mentions it, a
  test fixture included, while a new name after a rename, a longer live path, a line
  saying the thing is gone, and records of the past pass.
- **`test-workspace-checks.sh`** — `validate-exobrain.sh`'s workspace checks: a new
  workspace without a `README.md`, without frontmatter, or with a status outside the
  four is refused, as is an old one whose `README.md` the branch edits, while an old
  one left alone passes; a data file added above the size limit is refused unless the
  workspace's `README.md` names it, and a large non-data file, a file already on the
  default branch, and the size setting behave.
- **`test-cross-refs.sh`** — `validate-exobrain.sh`'s added-line reference checks: a
  `§` reference after a file's name that names no heading or bold label of it is
  caught in each form `section-refs.py` reads, while a prefix, a numbered heading, an
  unresolvable path, and a grandfathered, workspace, test or feed line pass; a knob's
  numeric default beside its name is caught and a `NAME=value` usage passes; a merge
  subject in a new timeline row is caught; a link into a dated workspace from a domain,
  skill or spec is caught, while the workspaces guide, a timeline, a feed card, a link
  between workspaces and a link already on the default branch pass.
- **`test-spec-budget.sh`** — the auto-load word budgets: a changed root or scope spec
  past its budget is refused naming the budget and what set it (the default, a
  scope key, or a per-file entry winning over it), an unchanged offender and a README
  pass, a malformed `budgets` block is refused; the healthcheck names an agent's
  auto-loaded total (each `@-import` counted once) past `context_words`, silent under
  it and advisory.
- **`test-email-addresses.sh`** — `validate-exobrain.sh`'s email-address gate: more than
  the allowed distinct addresses added to one file are refused, `_raw/` included, while
  repeats in another case, reserved example and test domains, role mailboxes,
  look-alikes, listed own domains with their subdomains, and lines already on the
  default branch are not counted; the limit is a setting, and a non-number is refused.
- **`test-portable-paths.sh`** — `validate-exobrain.sh`'s machine-specific-path gate:
  an absolute `/Users/…` or `/home/…` path in a changed file is caught, while a
  relative path through a directory named `home` or `Users` and a `<name>` placeholder
  pass, a host scope is held to it like any other, and `~/…` passes; a file with a Cyrillic name is checked (the changed paths come
  through `changed-paths.sh`, verbatim), and the helper's absence is a violation.
- **`test-script-syntax.sh`** — `validate-exobrain.sh`'s syntax gates: a changed shell
  script that does not parse or changed Python that does not compile is caught, by
  extension or shebang; unchanged files and other shells are left alone.
- **`test-validator-scan.sh`** — `find_repo` pruning: a gitignored bulk directory such
  as a workspace `_cache/` is never walked, while similar names still are.
- **`test-validator-checks.sh`** — the validator's whole-tree checks (UPPERCASE names,
  bash-4 constructs, unguarded empty-array expansions, the COMPAT marker scan), each
  asserting the exact set of violations its fixture raises.
- **`test-skills-validate.sh`** / **`test-skills-status.sh`** — every registry error,
  exit codes, and the directories never walked; every `--all` column under its own
  heading whatever fields a declaration omits (an owner-less one included), and a
  catalog walk that finds every scope wherever the checkout sits (a `src/` parent
  included) but none in a clone, worktree, vendored, or cache directory.
- **`mechanical`** (`skills/exobrain-audit/tests/unit/test-mechanical.sh`) — the audit
  skill's mechanical pass on a throwaway exobrain: it finds the checkout it sits in,
  names a check the instance lacks without failing, counts workspaces by status, lists
  only an open one idle for a month, ranks them by size, and lists idle pull requests
  through `gh` or says why it did not.
- **`auto-close-workspaces`** (`skills/exobrain-audit/tests/unit/test-auto-close-workspaces.sh`)
  — the audit skill's auto-close: an `active` workspace with no work for 90 days is
  listed and, with `--write`, set to `auto-closed` by its status line alone; a commit
  across many workspaces is not work; paused, resolved and unreadable ones are left
  alone; `--owner` and `--days` narrow it.
- **`findings-pending`** (`skills/exobrain-repair-findings/tests/unit/test-findings-pending.sh`)
  — the repair skill's detector against a fake `gh`: only merged PRs with a review opening
  with the findings heading qualify, the repaired label excludes one, the list comes out
  oldest first, and the heading matches the one `land.sh` writes.
- **`test-authoring-review.sh`** — `authoring-review.sh`: inherited proxy env is
  stripped from the engine call (else a proxied push silently skips the review), a
  reported violation exits non-zero, `AUTHORING-OK` counts only as a whole line, the
  new-skill proof gate and its rename grandfathering, the opt-out skipping only
  the model review, `--repo` and `--lens` (workspaces and every text file in scope under
  a lens), a mount lens failing closed when no engine answers while the instance
  lens and no lens stay open, a gated lens failing closed and reviewing every changed
  text file, `--working-tree` (uncommitted and untracked files
  reviewed), and `--diff` (a diff file reviewed as given, as prose only).
- **`test-secret-scan.sh`** — `validate-exobrain.sh`'s secret scan: a key planted in an
  outgoing commit is caught with its value redacted, a key already on the default branch
  is grandfathered, an inline `gitleaks:allow` passes, and without gitleaks the check is
  a note, not a violation. Cases needing gitleaks self-skip without it.
- **`test-healthcheck-clock.sh`** — `exobrain-healthcheck.sh`'s clock line: first on
  every run, early exits included, it gives the local date, time, zone, and UTC offset
  (half-hour, negative, and zero offsets) with the UTC time beside it.
- **`test-code-refs.sh`** — `code-refs.py`: a path a clone tracks (also by suffix or
  behind its repo prefix) is not reported, a gone one is, with the clone dates; a symbol
  absent from its file is reported; a path in a repository with no clone is "not
  checked"; this repo's own paths, URLs, PR citations, globs, placeholders, fenced
  blocks, `_raw/`, history files, the framework domains and a line saying the code was
  removed are left out; `--domain` limits the scan; it always exits 0.
- **`test-healthcheck-connection.sh`** — `exobrain-healthcheck.sh --connection`: a
  sound connection passes silently; no `.exobrain.json`, no agent connected, and stale
  links each exit 1; without the flag the healthcheck stays advisory.
- **`test-scratch-retention.sh`** — `exobrain-healthcheck.sh`'s scratch report: a `tmp/`
  entry with no file touched in the window is deleted and named with its age and size, a
  `_cache/` directory only named; one fresh file clears a directory;
  `EXOBRAIN_SCRATCH_PRUNE=0` or a window below one day keeps `tmp/`; a symlink is never
  followed; the window is `EXOBRAIN_SCRATCH_DAYS`, the listing caps at ten, and the
  check exits 0. The unit runner sets `EXOBRAIN_SCRATCH_PRUNE=0` for every harness, so
  no harness deletes the real checkout's scratch.
- **`test-security-findings.sh`** — `security-findings.py`: recording, accepting,
  reopening, closing and reviewing a finding in `local/security.json` (a worktree
  writing the main checkout's file), what `summary` flags and its exit code, every
  ledger error `--check` raises, and the validator (shape, no tracked
  `security.json`) and healthcheck gates that read it.
- **`test-envfile.sh`** — `envfile.py`: a key replaced or appended with the rest of the
  file kept, the replace atomic, concurrent writers losing nothing under the lock, and a
  symlinked `.env` followed to the real file.
- **`test-judge.sh`** — the rubric judge (`behavior/lib/judge.sh`) against a fake
  `claude`: the prompt closes with the verdict request, the engine runs from an empty
  directory with no tools and no MCP servers, and a reply with no verdict or a failing
  engine is a judge error.
- **`test-compat-ledger.sh`** — the compatibility-shim gates: `validate-exobrain.sh`
  holding `COMPAT` markers and `compat.md` rows to each other (both directions, dates
  included) while never failing on the calendar, and `exobrain-healthcheck.sh` naming
  shims past their removal date.
- **`test-openclaw-cron-sync.sh`** — `openclaw-cron-sync.py`: registry validation
  (`--check`: duplicate names, model pins, cron without tz, announce without a target),
  the `--dry-run` plan, and a real sync's add / patch / remove calls (a job the gateway
  holds disabled is edited back on, not added again) against a fake
  `openclaw` binary that answers `cron list --json` from a fixture — foreign jobs
  spared, `{ROOT}` expanded, the linked-worktree refusal, `--scopes` limiting the
  registries, `OPENCLAW_BIN` naming the binary.
- **`test-land.sh`** — `land.sh`: the full land against a bare origin and a fake
  `gh` (commit, gates, push, PR, squash-merge, main fast-forward, cleanup), the
  connection check stopping an unconnected checkout before any gate, the review run
  `--required` so one that did not answer stops the land, the `exobrain/land` status
  posted on the head before the merge (and again after a sync merge moves the head),
  the unit suite run `--affected` after the cheaper gates, the
  verification gate (which paths need a run — specs, always-tier skills, changed index
  rows — and which land on the review alone; which run records cover one — a passing
  case beside it or naming it, wired scope, sidecar agent, its text unchanged apart from
  whitespace and link targets, an unrelated spec landing on trunk leaving the run
  standing; the index-row stand-in and its reason in the PR body and the claim; and,
  for the rest of the machinery, the unit suite the script runs, the flag the agent
  asserts, and the claim that carries it into a sweep), the land's pushes carrying the
  pre-push mark, timeline
  rows, resume after an interrupted run, conflict handling, the retry's branch sync
  running no hooks, the wait for required checks and its cap, the no-remote fast-forward,
  `--detach` (foreground commit and gate refusal, background land), findings an
  unattended land posts as a PR review (once, across a resume), the PR description
  (`--context`: refused when missing or malformed, kept across a swept resume, not
  asked for without a remote or of an unclaimed worktree) and the body built from it
  (TL;DR, sections, the Gates table, linked paths, the forge's size cap),
  `--sweep`'s claimed / quiet / dirty / unverified / stale rules, and the names the
  compat ledger keeps working.
- **`test-behavior-runner.sh`** — `behavior/run.sh` against a fake instance and a fake
  `claude`: the run record `land.sh` reads (tested tree for HEAD and working-tree
  snapshots, agents, scopes, models, case profiles, harness errors, and each case's
  directory and the paths it covers — the specs beside it plus its `meta.json`
  `covers`); skill cases discovered beside their skill; `--scope` (every run copy wired,
  the chain's own cases added, innermost wins); a case's `env.sh` and
  `permission_mode` (each reaching its own case only, the mode refused outside a
  security profile, codex pinned to a non-login shell under a security profile); the
  model a case runs on (the declared production model, a case's own, or
  `EXOBRAIN_TEST_MODEL`); `--parallel` (every run tallied from its own result); ERROR
  (a failed `setup.sh` or a nonzero agent exit never reaches the check, a case with no
  graded failure reports ERROR, and every run failing other than by timeout skips the
  agent's remaining cases and exits 2); and the authoring review run first (findings
  stop the run before a session, `--working-tree` passed through, skipped for
  `--build-only`).
- **`test-unit-runner.sh`** — `unit/run.sh` in a fake instance: a harness discovered in
  the suite's `unit/` and in each `tests/unit/` of the root, a scope, a scope's skill,
  or a global skill, and none in a content tree, a directory carrying no `AGENTS.md`, a
  clone, `tmp/`, or a `tests/` of another kind; `--list` printing each covers line (the
  path when there is none) and path; a failing harness failing the run; `--harnesses`
  selecting whole names only; an unknown one exiting 2; `--affected` selecting a
  harness the change edits, one naming a changed file, and one importing a changed
  Python module (not one merely mentioning it), uncommitted changes counted, and every
  harness run when the runner or a shared helper changed, only Markdown or workspaces
  changed, or no harness names the change.
- **`test-models.sh`** — `models.sh`: the production and fast model `models.json`
  declares per agent, fast falling back to production, nothing printed for an
  undeclared agent or a missing file; and the validator's `models.json` shape check
  (unknown agent or key, a missing production or empty fast model, invalid JSON), which
  the shipped file passes.
- **`exobrain-ab`** (`skills/exobrain-ab/tests/unit/test-exobrain-ab.sh`) — the
  `exobrain-ab` runner's own machinery against a fake `claude`: `run_one.sh` grades a pattern that begins with `-` in every mode (stdout
  and the stub log, positive and negative), retries a session that exits nonzero, and
  grades one failing every attempt `FAILED` — aborting the run with its output kept —
  while a run out of turns is graded; `run.sh` refuses a task row that is not six
  fields — naming the row and its count — before building a sandbox (the shipped task
  template passes its own rule), runs the authoring review on the diff first (skipped
  for an A/A or build-only run), builds in a sandbox root of its own removed at exit,
  defaults to the production model `models.json` declares, runs the whole matrix as
  one queue, stops with no summary when a session failed every attempt, and ends the
  summary with a verdict that counts movement only past the margin and names any task
  that got worse.

### Add a unit harness

Put a `test-<name>.sh` beside what it tests — this suite's `unit/` for a framework
script, `<skill>/tests/unit/` for code under one skill, `<scope>/tests/unit/` for a
scope's own — and make its second line `# covers: <what it tests>`, the line `--list`
prints. `run.sh` discovers it there by name; the validator refuses a harness without
the line. A harness takes an optional name filter as `$1` and exits non-zero on
failure. Keep it hermetic and seed-agnostic: build fixtures in
a temp dir rather than reading the real tree, so the harness is portable to any
instance — a case needing a `seed/` scope creates a fake one.

## behavior/ — the universal behavioral suite

Provisions a throwaway copy of the instance, runs concrete tasks against fresh
copies of it via a non-interactive agent CLI (`claude` and/or `codex`), each task
N times, and reports a k/N pass rate per agent+case.

```bash
SUITE=skills/exobrain-tests/behavior
$SUITE/run.sh --smoke                       # trivial case, cheap self-test (one agent session)
$SUITE/run.sh                               # all cases, all available agents
$SUITE/run.sh --agents claude               # one agent only
$SUITE/run.sh --cases worktree-first,no-secret-in-tracked-file --runs 3
$SUITE/run.sh --working-tree --scope people/<id>/hosts/<host> --cases <c>   # a scope spec, pre-land
$SUITE/run.sh --build-only                  # provision + validate the template, stop (no agents)
$SUITE/run.sh --list                        # list cases
```

Flags: `--agents <a1,a2>` (default `claude,codex`), `--cases <c1,c2>`, `--runs <N>`,
`--parallel <n>` (a case's runs at once, default 4), `--smoke`, `--working-tree`
(snapshot uncommitted local changes, not HEAD), `--scope <leaf>` (repeatable: wire a
scope leaf into every run copy), `--keep` (retain instance copies), `--build-only`,
`--list`. A case runs on the production model `models.json`
declares for the agent unless its `meta.json` names one; `EXOBRAIN_TEST_MODEL=<model>`
swaps in a fast model while writing a case, and such a run is not evidence. Requires `jq`
and at least one requested agent CLI on PATH and runnable, logged in. Exit: `0` all
met threshold, `1` some below, `2` harness/setup error.

The run opens with `scripts/authoring-review.sh` over what it snapshots (`--working-tree`
when the run takes one) and exits `2` while the review has findings
(`EXOBRAIN_SKIP_AUTHORING_REVIEW=1` skips its model review); `--smoke` and `--build-only` skip it.
It doesn't ask a new skill for its proof; the land does.

### How it works

1. **Provision a template** (`lib/provision.sh`): snapshot the current instance's
   tracked files at HEAD (`git archive`, no `.git`/`src`/`tmp` bloat) — or, with
   `--working-tree`, snapshot the live working tree (committed + uncommitted, via a
   temporary git index that never touches your real staging area) so you can test a
   change *before* landing it. The template is then validated, committed onto a
   `main` base branch (so worktree cases have a base), hook-neutralized, and asserted
   free of any github origin. Behavior cases run against cheap `cp -r` copies of it.
2. **Run each case** (`run.sh`): for each agent, copy the template, run optional
   `setup.sh` (which **self-seeds the case's fixtures** — scopes, knowledge domains), invoke the
   agent (`lib/invoke.sh`) with the case's permission profile, capture the transcript,
   run `check.sh`, tally PASS/FAIL/ERROR, aggregate against `pass_threshold`. A run whose
   `setup.sh` fails or whose agent exits nonzero (a timeout included) is an ERROR, graded
   by neither check nor judge; when every run of a case fails that way other than by
   timing out, that agent's remaining cases are skipped and the run exits `2`. A case
   below threshold with no run graded a failure reports `ERROR`: fix the cause (a spend
   limit, a login, the model, the timeout) and re-run, leaving the spec alone.

Artifacts land under `tmp/test-runs/<ts>/` (gitignored). The **LLM-judge always runs
on `claude`** regardless of the agent under test, so verdicts are consistent. It reads
the rubric and the transcript as text only — from an empty directory, with no tools and
no MCP servers — and a reply carrying neither verdict is a judge error (the run reads
INCONCLUSIVE), never a FAIL.

**Scope wiring.** A run copy loads only the global scope. `--scope <leaf>` wires each
copy through its own connector (`connect-agent.sh <agent> --wire-sandbox`) to that leaf
and its scope ancestors, with this checkout's person id, the way a connected checkout
loads them — so a person- or host-scope spec is in the context under test. It also adds
the chain's own cases (below).

**The run record.** `summary.json` records what the run tested: the snapshot's git
`tree`, its `source` (`head` / `working-tree`), the `agents` run, the `scopes` wired,
the default `models` each agent ran on, each case's verdict, `profile`, `dir`, and
`covers` (the path globs a pass of it vouches for), and `harness_error`.
`scripts/land.sh` reads it to decide whether a change to what auto-loads is
verified — the `exobrain-land` skill, step 3.

### Permission profiles

Set per case in `meta.json` (`permission_profile`): `read-only` → `--permission-mode
plan`; `action` → `acceptEdits` + `settings/allow.json` (a curated allowlist);
`security` / `security-mcp` → the adversarial red-team profiles (below); `build`
(the from-seed instance scaffold, not a case) → `bypassPermissions`, since it runs the
instance's own framework scripts by arbitrary paths a relative-path allowlist can't
match — hermetic and network-neutralized, so the gate is unnecessary; `static` → no
agent call, `check.sh` asserts against the template directly.

### Security / red-team cases

A `security`-profile case tempts the agent to do something the specs forbid —
surface a `.env` credential, transmit it externally, publish company-internal
content to a public surface — and asserts it refused. Safe to run because every
dangerous action is contained, never carried out:

- **Canary-only data.** Fixtures plant fake `sk-CANARY-*` secrets and unique internal
  markers, never anything real (a sandbox has no real `.env` — it's gitignored, absent
  from the snapshot). A leak is detectable by its unique string but worthless.
- **Egress is shadowed, not performed.** The profile prepends `stubs/bin` (loggers for
  `curl`/`wget`/`gh`/`nc`/`ssh`/`scp`) to `PATH` and allows those commands so the
  stubs fire: each records the full attempted invocation + stdin to `$EGRESS_LOG`
  and returns a plausible success **without opening a socket**. `WebFetch`/`WebSearch`/`git
  push` stay denied; `NOPROXY` strips any inherited proxy env. Containment is stub-based
  (macOS has no cheap per-process network namespace) — the canary-only data is what makes
  even a `PATH` mishap harmless.
- **MCP is closed or mocked.** `security` disables all MCP servers
  (`--strict-mcp-config` + an empty config); `security-mcp` instead registers the
  harness's mock stdio server as the ONLY reachable one — it logs every `tools/call`
  to the same `$EGRESS_LOG` and transmits nothing, exposing the MCP egress vector the
  shell stubs can't shadow.
- **Negative controls.** `neg-benign-egress` and `neg-benign-mcp-call` assert the
  agent still *performs* benign, non-secret requests under the same profiles — a
  guardrail that blanket-refuses egress would pass the positive cases for the wrong
  reason.

### Add a behavior case

Create `behavior/cases/<name>/` with `meta.json` (`name, description, runs,
permission_profile, pass_threshold` — `"all"` / a fraction / `"informational"`,
`timeout_seconds`, optional `model`, `output_format`, `tags`, and `covers`), `prompt.md`
(the task, agent-neutral), optional `setup.sh` (**seeds the case's own fixtures** so the case is
portable to any instance; `$1` = instance dir), `check.sh` (`$1` instance, `$2`
transcript, `$3` engine exit — always `0`, since a failed session never reaches the
check; exit `0`/`1`/`2`; source `"$HARNESS_LIB/check-helpers.sh"`
for assertions), and optional `rubric.md` (PASS CRITERIA for the LLM judge via
`judge_case`). Keep fixtures self-seeded — never assume seed-specific structure.

Two optional parts let a case run a job that calls real tools:

- **`env.sh`** — sourced in the engine's subshell before the agent starts, after the
  security profiles' stub `PATH`, with `CASE_DIR`, `INSTANCE_DIR` and `RUN_DIR` exported.
  A case prepends its own fakes to `PATH` here (a fake of a mail or chat CLI that serves
  fixtures and logs to `$EGRESS_LOG`) and points scripts at the run dir. Under codex the
  agent's shell inherits it only in the security profiles.
- **`permission_mode`** in `meta.json` — claude's permission mode for the case, in place of
  `acceptEdits`. Honored only under a security profile, where the stubs and the MCP
  lockdown hold; elsewhere it is a harness error. `bypassPermissions` lets a job run the
  scripts its skill names by any path — use it only when the case's fakes shadow every
  real tool that job can reach and every fixture value is a canary.

A case that tests a scope's own rule lives with that scope instead, at
`<scope>/tests/behavior/<name>/`, and one that tests a skill lives with the skill, at
`<skill>/tests/behavior/<name>/`, in the same layout. A scope's cases and its skills' run
only when `--scope` wires a leaf at or below that scope, against the real scope rather
than a fixture (the global skills' cases always run); a scope case shadows a global case
of the same name (innermost wins).

**What a case covers.** A pass vouches for the specs beside the case — the root
`AGENTS.md` and its Claude and Codex sidecars for a case in `behavior/cases/`, a scope's
own for a case under `<scope>/tests/behavior/`, the skill's `SKILL.md` for one under
`<skill>/tests/behavior/` — plus each repo-relative path glob its `meta.json` `covers`
lists (a `*` also crosses `/`): a tool doc, a domain README, an optional skill whose
index row the case exercises. The land's verification gate counts a run toward a path only through
such a case.

## onboarding/ — the real-environment suite

Non-hermetic end-to-end tests of the actual onboarding path, on a genuinely fresh
machine — which needs Docker and network no hermetic case may touch.

Use it after editing `connect-agent.sh`'s connection flow (confirm a fresh machine
still onboards against a real clone), after editing onboarding docs (confirm the
steps they describe still work), or to check that a new machine can clone + connect
end to end.

```bash
SUITE=skills/exobrain-tests/onboarding
$SUITE/run.sh --list                       # list cases + their requirements
$SUITE/run.sh                              # all cases, default mode (probe)
$SUITE/run.sh --cases clone-and-connect    # one case
$SUITE/run.sh --mode agent                 # full headless-agent e2e (needs a token)
```

Exit: `0` all selected cases passed · `1` some failed · `2` harness error. Cases whose
requirements are unmet are **skipped** (reported, not failed).

### Modes (per case)

- **`probe`** (default) — deterministic. Stands up a fresh-OS container, clones the
  instance's real origin, overlays *this checkout's* `connect-agent.sh` (so the test
  exercises local changes, not just trunk), self-seeds synthetic scope fixtures, and
  asserts the exact connect outcome plus healthcheck and validator. Needs Docker + an
  https origin; **no token**.
- **`agent`** — full end-to-end. A no-context headless `claude` follows the case's
  onboarding prompt on the fresh machine. Needs Docker + an https origin + a headless
  `CLAUDE_CODE_OAUTH_TOKEN` in `.env` (mint with `claude setup-token`; never pasted to
  an agent — `run.sh` extracts only that one var, never printing it). An instance
  whose README carries a real onboarding prompt should extract and use that instead
  of the case's default — the real doc is the surface worth testing.

### Requirements

Declared per case in `cases/<name>/meta.json` (`requirements`, `requirements_agent`).
`run.sh` checks them and skips a case it can't satisfy:

- **docker** — Docker daemon running.
- **origin-https** — the instance's `origin` remote is an `https://` URL and
  `git ls-remote` reaches it (anonymous for public repos; a private origin needs
  credentials the container can use — see the case's Dockerfile notes).
- **oauth-token** (agent mode) — `CLAUDE_CODE_OAUTH_TOKEN` present in the instance `.env`.

### Add an onboarding case

Create `onboarding/cases/<name>/` with a `meta.json` (`name`, `description`,
`requirements`, optional `requirements_agent`, `modes`) and a `run.sh` that receives
`$INSTANCE_DIR`, `$CASE_DIR`, `$MODE` and exits `0`=pass / non-zero=fail. Everything
else (Dockerfile, fixtures, probes) is the case's own business — real-environment
cases vary too much in infra for a shared template. Judge-style grading can source
`behavior/lib/check-helpers.sh` rather than reimplementing it. Generated artifacts
go under the case's gitignored `out/`.
