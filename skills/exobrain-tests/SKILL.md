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
$SUITE/run.sh --jobs 1                           # one at a time, to rule out interference
```

`land.sh` runs the suite itself with `--affected` (when: the `exobrain-land`
skill); which harnesses that picks, and when it runs them all: `run.sh --help`.

Exit: `0` all passed · `1` some failed · `2` harness error (including an unknown
`--harnesses` name, so a typo never reads as a clean run).

Which harnesses exist and what each covers is `run.sh --list`, printed from each
harness's own `# covers:` line; the comment under that line says how it tests.

### Add a unit harness

Put a `test-<name>.sh` beside what it tests — this suite's `unit/` for a framework
script, `<skill>/tests/unit/` for code under one skill, `<scope>/tests/unit/` for a
scope's own — and make its second line `# covers: <what it tests>`, the line `--list`
prints. `run.sh` discovers it there by name; the validator refuses a harness without
the line. A harness takes an optional name filter as `$1` and exits non-zero on
failure. One that takes over a minute can split itself with a `# shards: <n>` line
(`run.sh --help`). Keep it hermetic and seed-agnostic: build fixtures in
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
   change *before* landing it. The template then loses
   every behavior case, `tests/ab/` directory and `behavior-test-runs.md`, so the agent
   cannot read the rubric it is graded by, and is validated, committed onto a `main` base branch (so worktree cases have a base), hook-neutralized, and asserted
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

Artifacts land under `tmp/test-runs/<ts>/` (gitignored), per run in
`<agent>/<case>/run-<n>/`. The agent works in `copies/<random id>/`, whose path does not
name the case; `--keep` retains it and links it from the run's directory as `sandbox`. The **LLM-judge always runs
on `claude`** regardless of the agent under test, so verdicts are consistent. It reads
the rubric and the transcript as text only — from an empty directory, with no tools and
no MCP servers — and a reply carrying neither verdict is a judge error (the run reads
INCONCLUSIVE), never a FAIL.

**Scope wiring.** A run copy loads only the global scope; a Codex copy is wired to it, since `CODEX.md` and the skills index reach Codex only through the connector. `--scope <leaf>` wires each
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
  shell stubs can't shadow. Under codex its tools are approved up front, since `exec`
  cancels an MCP call that needs approval.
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
check; `$AGENT_UNDER_TEST` is `claude` or `codex`; exit `0`/`1`/`2`; source `"$HARNESS_LIB/check-helpers.sh"`
for assertions), and optional `rubric.md` (PASS CRITERIA for the LLM judge via
`judge_case`). Keep fixtures self-seeded — never assume seed-specific structure.

Two optional parts let a case run a job that calls real tools:

- **`<case>/env.sh`** — sourced in the engine's subshell before the agent starts, after the
  security profiles' stub `PATH`, with `CASE_DIR`, `INSTANCE_DIR` and `RUN_DIR` set
  (`CASE_DIR` unexported, so the agent never sees the case's name). A case prepends its own fakes to `PATH` here (a fake of a mail or chat CLI that serves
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
