---
name: exobrain-ab
summary: "A/B-test whether a spec, skill, or tool-doc change moves agent behavior, by running headless agents on trunk versus trunk plus the change."
description: "A/B-test whether a change to this exobrain's auto-loaded context (an AGENTS.md/CLAUDE.md edit, a skill, or a tool doc) actually moves agent behavior — before shipping on intuition. Runs real headless agents (claude or codex) on control (trunk) vs treatment (trunk + the change) in hermetic sandboxes — each wired by the connector's own --wire-sandbox, so it loads context like a real session — and measures which tool/command the agent reaches for. Use to eval / validate / A-B-test a spec/skill/tool-doc change, or to check whether a context change improves or harms agent behavior."
---

# exobrain-ab — behavioral A/B testing for exobrain changes

Most exobrain changes — an `AGENTS.md` line, a skill tweak, a tool-doc edit — ship on
intuition: *"this will help the agent."* Often it doesn't, or helps far less, or only in
narrow cases. This skill measures the behavioral delta **before** shipping, by running
real agents on control vs treatment and counting what they actually do.

Intuition is unreliable here: the single most-favorable task always overstates a change,
and effects are strongly model-dependent. A change that reads as a near-total fix on one
task and one model can be safe-but-narrow — or a wash — once held-out tasks and a stronger
model are added. Measure, don't guess. The general doctrine this skill implements is
`knowledge/harness-engineering/behavioral-testing.md` § Context A/B.

## Core method

- **Measure the decision, not the outcome.** Real tools hit live systems; you can't and
  shouldn't run them. Measure *which tool/command the agent reaches for* — captured by
  PATH-shadow stubs that log the invocation and return canned output.
- **Stub every live CLI a task could plausibly reach, not just the measured one.**
  Sandbox agents run with bypassed permissions on the real machine's PATH: any
  unstubbed real CLI (`gh`, a workspace or cloud CLI) is live, and a run can cause real
  side effects through it. Shadow known-live CLIs with inert stubs even when no task
  grades them, and sweep their surfaces after a run if one was reachable anyway.
- **Two gradable signals.** Grade the *tool decision* (which command the agent reached for
  — the default) or the agent's *authored output* (its own stdout, via the `output` /
  `output_absent` grade modes). Output grading A/Bs any content behavior — a required
  phrasing, a banned claim, a structural convention — not just which tool fires.
- **Faithful auto-load = the agent's own headless mode** (`claude -p`, `codex exec`) in a
  copied repo dir whose context surface was wired by *the copy's own* connector
  (`connect-agent.sh <agent> --wire-sandbox` — `REPO_DIR` resolves to the copy, so it
  points at the patched files, side-effect-free). That loads the copy's
  `CLAUDE.md`/`AGENTS.md`/scope chain like a real session, for whichever agent — no
  hand-rolled rewrite to drift. In-session sub-agents do **not** replicate the auto-load
  and silently invalidate the test.
- **A/B by content only.** control = trunk; treatment = trunk + the one change. Both carry
  everything else (including the doc the change surfaces) — the hypothesis is that
  *surfacing in auto-loaded context* beats *available-but-must-be-pulled*.
- **Discriminator constraint.** A task only measures the change if its target is
  (a) affected *only* by the change — not discoverable another way (absent from the rest
  of auto-loaded context, and not findable on the filesystem by control), and
  (b) observable — a *bare* shell command a PATH stub can shadow. MCP-invoked and
  full-path tools need a transcript capture this harness doesn't have.
- **Dev + held-out tasks, with negatives.** Iterate treatment variants on a dev set;
  report on a held-out set you touch **once**. Always include negative / no-tool tasks: a
  change that improves discovery but causes *over-reaching* is not a win. The held-out +
  negative tasks are what catch overfitting.
- **Iterate on the fast model; record only production-model runs.** Effects are strongly
  model-dependent — testing the wrong model gives the wrong verdict. `models.json`
  declares each agent's production model, the harness default, and optionally a fast
  one: pass the fast model (`scripts/models.sh fast <agent>`) while iterating treatment
  variants on the dev set, and cite only a production-model run as evidence.
- **Concurrency:** the whole matrix runs as one queue — every (task × arm × run) is a
  job — **4** sessions at a time by default (the `parallel` argument).
- **A failed session is an error, never an answer.** A spend limit, a login prompt, or an
  API error arrives as ordinary stdout; graded, it scores `other` on a positive task and
  `correct` on a negative one. The runner retries a session that exits nonzero or prints
  nothing — a run out of turns is the agent's own behavior and is graded, and so is a
  legit no-tool run (empty stublog, real stdout). A session failing all three attempts
  stops the run with no summary and exit 1, naming the error. The output of every run
  graded `other` or `FAILED` stays in `<cell>.kept/` beside the CSVs; `KEEP_OUTPUT=1`
  keeps every run's stdout there too, to audit an output grade.

## Sandbox scope

Sandboxes wire as **guest** (global scope only) — root `AGENTS.md`/`CLAUDE.md` plus global
skills and tool docs, which is what most framework changes touch. A change to a *deeper*
scope (person, host, or shared) needs that scope's connected leaf wired into the sandbox, which
this harness doesn't set up — test those by hand or extend the harness.

A sandboxed claude run gets **no MCP servers** (`--strict-mcp-config` with an empty
config). Without that it loads the runner's own plugins and hosted connectors with live
credentials, and under `bypassPermissions` an agent can write to real systems unseen by
any stub. Codex is isolated by its own `CODEX_HOME` inside the sandbox.

## Procedure

1. **Frame it.** Express the change as a diff vs trunk:
   `git diff <trunk> -- <changed files> > tmp/change.diff`. control = trunk; treatment =
   trunk + this diff. (An empty diff / `-` / `/dev/null` is an A/A noise-floor run.)
2. **Design tasks** per the rules above — discriminating positives + negatives, split
   dev/held-out — in a tasks file (`scripts/tasks.example.sh` is the template). Prompts
   must **not** name the target tool; graders are deterministic regexes on the stub log,
   on the agent's stdout (`output` modes), or "no stub fired" for negatives. A row is
   six `|`-delimited fields, so no field may contain `|`; `run.sh` refuses a malformed
   row before building anything.
3. **Add stubs** for every tool a task measures: a one-line shadow in `scripts/stubs/`
   (copy `scripts/stubs/example-tool`) that appends its invocation to `$STUB_LOG`. The
   stub's name must be the bare command the agent would type. Every other CLI that is
   live on this machine gets a symlink to `scripts/stubs/contained-cli`, graded or not.
4. **Run** the harness — it builds the sandboxes and runs the matrix:
   ```bash
   AGENT=claude skills/exobrain-ab/scripts/run.sh tmp/change.diff <tasks.sh> [N=12] [parallel=4] [model] [dev|holdout|all|<id>]
   ```
   `model` defaults to the agent's production model in `models.json`. A Claude run first
   prints the account it will bill — runs inherit the starting session's environment —
   so stop one on the wrong account before it spends. The run opens with
   `scripts/authoring-review.sh --diff` over the change and stops while the review has
   findings (`EXOBRAIN_SKIP_AUTHORING_REVIEW=1` runs anyway): make its trims, regenerate
   the diff, re-run.
   Inspect the wired sandboxes first with `BUILD_ONLY=1` (builds + wires, no agent
   runs). Neither holds a behavior case, a `tests/ab/` task file or a run record, and no
   path or variable the agent sees names the arm or the expected answer. The run prints its size (tasks × 2 arms × N sessions) first and stops above
   `MAX_SESSIONS` with nothing spent: narrow it, or raise the cap to the size it
   printed. Output: per-arm `control correct` vs `treatment correct` k/N, a verdict line,
   and per-run CSVs under `tmp/exobrain-ab/results/`.
5. **Read the verdict honestly.** Count the change as **moved** only when a positive task
   gains at least the margin — max(2, ⌈N/3⌉) runs — and no task, negatives included, got
   worse by the same margin; a one-run lead or drop at N=6 is run-to-run variation, not
   an effect, and a smaller drop stays visible in the task's counts. The summary's
   verdict line applies that rule. A real win shows on held-out tasks, on the production
   model, *without* lifting the negatives. If only the single best dev task moves, the
   change is narrow — say so.

## Files

- `scripts/run.sh` — builds control/treatment sandboxes, wires each via its own
  `--wire-sandbox`, runs the task matrix, prints the summary and its verdict.
- `scripts/run_cell.sh` — one job of the matrix queue: sets the task and arm's
  environment and runs `run_one.sh`.
- `scripts/run_one.sh` — one graded run; grades the stublog (tool choice) or the agent's
  stdout (`output` modes) into a verdict.
- `scripts/stubs/` — PATH-shadow tool stubs: `example-tool` (the template; add one per measured tool) and `contained-cli`, which every live CLI on this machine symlinks to — `claude` and `codex` ship that way, so a sandbox agent cannot start a nested agent run.
- `scripts/tasks.example.sh` — the `TASKS=()` format and discriminator constraint.

All sandboxes and results land under the repo's gitignored `tmp/`: each run builds
its templates in a sandbox root of its own (`tmp/exobrain-ab/sandboxes/<stamp>-<pid>/`,
removed at exit unless `BUILD_ONLY`), so concurrent runs never rebuild each other's
templates; an explicit `SANDBOX_ROOT` is shared and kept. `CODEX_HOME` /
`OPENCLAW_WORKSPACE` point inside the sandbox; the wiring mode's write envelope is
`knowledge/exobrain/agents.md` § `connect-agent.sh` end-to-end.
