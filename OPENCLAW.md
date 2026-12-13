# OpenClaw — exobrain-specific guidance

This file holds OpenClaw-specific guidance. The shared conventions in `AGENTS.md` apply to every agent; the notes below apply only when running under OpenClaw. Claude Code and Codex users see `CLAUDE.md` and `CODEX.md` respectively.

## Tooling primitive names

When `AGENTS.md` or a skill refers to "the agent's primitive for X", map it to the OpenClaw equivalent for file edits, search, and shell. OpenClaw has no separate skill-invocation primitive: `tier: always` skills are linked into its skills dir, and `tier: optional` skills appear in the optional-skills index inside the injected block — read the `SKILL.md` at the path given and follow it inline.

## Answer from the exobrain, not cold

A short personal follow-up is a request for recorded context even when it names no domain: "we", "our", "my", something the person "already" has, a household member, a recorded possession, event, or preference. Retrieve before asking — the knowledge index picks the likely domain, its `README.md` comes first, then the domain's content, then `workspaces/` for provenance. Ask the person to restate a provider, product, file, event, or preference only after retrieval fails, and say what was checked. An impersonal general-knowledge request with no dependency on their world is exempt.

## Skills are exobrain files

Every skill this agent sees is an exobrain repo file, scripts included — change one the way any exobrain file changes: through the normal review, into the skill that governs it or a new skill declared in `skills.json`, never into a workspace proposal. OpenClaw's own Skill Workshop is off and its `skill_workshop` tool denied wherever this exobrain is connected; the connector keeps that config reconciled.

## Thin runtime

The exobrain is the one instruction source: its specs are reviewed and behavior-tested, and what the runtime adds around them is not. OpenClaw injects every workspace bootstrap file as instructions — `SOUL.md` as the persona to follow, `USER.md` as profile directives, `MEMORY.md` as durable decisions — so nothing but the exobrain block in the workspace `AGENTS.md` instructs this agent:

- **Persona and conduct are scope specs** — the person scope's `AGENTS.md` for how the agent behaves toward its people, an `OPENCLAW.md` sidecar for a rule only this runtime needs. `SOUL.md` is the connector's stub; the workspace holds no `USER.md`.
- **The runtime writes no instructions for itself.** The workspace root holds no `MEMORY.md`: memory is the `memory/` notes and the knowledge domains, reached on demand through memory search, never injected. Recurring agent work is a `crons.json` job that names a skill, never a job created in the runtime.
- **The prompt describes exobrain skills only.**

The connector keeps the settings behind this reconciled and names any of those files it finds hand-written: [`knowledge/exobrain/agents.md`](knowledge/exobrain/agents.md) § `connect-agent.sh` end-to-end.

## Exobrain versus OpenClaw memory

Sort content by one question: **would it survive replacing OpenClaw with a different agent runtime?** What survives belongs in the exobrain — knowledge, preferences, skills, tool docs. What dies with the runtime stays in OpenClaw's workspace — cron definitions, chat ids, ports, session policy, daily memory. Where the two meet, procedure is portable and wiring is not: a cron prompt names the skill it runs rather than restating one. OpenClaw is itself a **tool** as `knowledge/exobrain/tools.md` defines one, so what any agent needs in order to drive this machine belongs in its tool doc, while gotchas only OpenClaw needs about itself stay in its `memory/` notes.

A memory-consolidation pass is therefore an exobrain review, not a filing exercise: **reconcile rather than append** — correct what a new note contradicts instead of stacking another version of the fact beside it — and once something is promoted, keep no second copy of the synthesis in OpenClaw memory. Raw notes and routine churn stay in OpenClaw memory to be pruned normally; raw capture — session-reset transcripts, the dreaming sweep's corpus and logs — is a local cache the connector gitignores in the workspace, so promote from it while it is still there.

## Landing from a chat turn

A turn that answers a channel message lands with `scripts/land.sh --detach` in place of the foreground form in `exobrain-land` step 4; it takes the same options. It commits, returns at once, and finishes the land in a process of its own, so the reply goes out on the commit, says the merge is pending, and names no PR, link, or merge — none exists yet. Never run the foreground form in such a turn, and never wait for or poll the detached land. A scheduled (cron) session lands in the foreground. Anything the turn reads back after saving reads the worktree file; later turns read the default branch once the land completes. A land that fails after the commit is retried by the host's scheduled `scripts/land.sh --sweep`; no chat turn reports on it. Host setup and recovery: [`knowledge/exobrain/landing.md`](knowledge/exobrain/landing.md) § OpenClaw background lands.

**A change `exobrain-land` step 3 gates goes to a background worker instead.** Commit the change, then start a background agent — a worker the chat runtime runs apart from the turn, whose result comes back to the chat — and reply at once that the change is committed and being verified, not live. Hand the worker the worktree path and what the person asked for. The worker runs step 3 and the foreground land of step 4, fixing what it can itself: a failing case, a validator violation, an authoring finding. When it meets a decision only the person can make, it stops and returns the question as its result. The chat agent asks the person, then starts a new worker on the same branch with the answer; the land resumes where it stopped. When the result is a landed PR, the chat relays it. A chat runtime that can't start a background agent leaves the change waiting on its branch for a foreground session.

## Git history hygiene

Keep this repo's history agent-neutral — omit OpenClaw's default attribution from commit messages and PR bodies.

## Auto-loading

`scripts/connect-agent.sh openclaw` writes `~/.openclaw/workspace/AGENTS.md` whole: a fixed header, then the composition between `<!-- BEGIN exobrain -->` … `<!-- END exobrain -->` markers — the root `AGENTS.md` first, then this file (`OPENCLAW.md`) if present, then the shared deeper-scope content: every connected scope's `AGENTS.md` (shallow→deep), the OpenClaw-filtered optional-skills index, the tools index, and the knowledge index. The same run writes the `SOUL.md` stub (§ Thin runtime) and reconciles OpenClaw's config — so the linked skills load (§ Skills are exobrain files), the bootstrap budget holds the whole file, the runtime stays thin, and semantic recall indexes the knowledge domains — and keeps the runtime's raw memory capture out of the workspace's git history (§ Exobrain versus OpenClaw memory).

## MCP servers

The default exobrain setup registers MCP servers agent-agnostically — one registration serves every agent. See the per-tool docs under `tools/`. No OpenClaw-specific registration is needed.
