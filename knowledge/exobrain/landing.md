# How a change lands

Every exobrain change reaches the default branch the same way: a branch in its own worktree, one pull request, a squash-merge. `scripts/land.sh` runs that path end to end, and the `exobrain-land` skill tells an agent when to call it and in which form. A change to what agents read or run cannot reach the forge another way: the `pre-push` hook refuses a push of one that does not come from the script. This page is what the person on the other end sees, and how to check on a land.

## The land status

A land into this exobrain checks first that a connected agent made the change (`exobrain-healthcheck.sh --connection`), and needs the authoring review to have answered: no engine, an error, a timeout, or `EXOBRAIN_SKIP_AUTHORING_REVIEW=1` stops it. The gates read the branch with the default branch merged in, and run again when it moves before the merge. Once every gate has passed, `scripts/land.sh` marks the PR's head commit with the `exobrain/land` commit status, before it merges. Only the script posts it.

Make the default branch's protection require that status, and a commit pushed after it carries none: a PR merged from the forge's web UI, pushed with `--no-verify`, or pushed from a clone without the hooks stays blocked. Anyone with write access can still post the status by hand through the forge's API; doing so goes around the gates on purpose. A land into a mount keeps the mount's own rules ([`mounts.md`](mounts.md)).

## Foreground lands

Claude Code and Codex sessions, interactive or scripted, and scheduled jobs run `scripts/land.sh` to completion. The session fixes a failed step or an authoring finding and re-runs the script; it reports the change complete once the PR has merged, naming it. A PR opened before the land, to review the change first, keeps its title, and the land replaces its description with the one every land writes. On a forge that requires status checks the script first waits for them, so the merge can take several minutes. A change the verification gate stops (`exobrain-land` step 3) stays pending on its branch, and the session says so.

## OpenClaw background lands

A turn answering a channel message lands in the background, as [`OPENCLAW.md`](../../OPENCLAW.md) § Landing from a chat turn says: the reply confirms a commit on the change's branch, and the merge follows minutes later — or fails. Until it merges, only the turn that made the change can read it back, so a follow-up question asked in that gap can miss it.

### After the reply

1. The script commits, then hands the rest to a background process that logs to `.git/land-logs/<branch>.log` in the main checkout.
2. That process runs the same steps as a foreground land (`exobrain-land` step 4).
3. The validator, the new-skill proof gate, a conflict the intake gate finds between a changed knowledge page and what the domains say ([`knowledge-reads.md`](knowledge-reads.md) § The intake gate), and, when a mount is declared, the isolation gate and any finding of the authoring review block as usual ([`mounts.md`](mounts.md) § Isolation). A land they stop, or that dies or hits a conflict, stays claimed on its branch, and the next sweep retries it.
4. The verification gate blocks too, and a land it stops is not retried. A channel turn doesn't send a change `exobrain-land` step 3 gates here: it goes to a background worker (§ A rules change from a chat).
5. With no mount declared, the authoring review does not block. Its findings are posted as a review on the PR, headed **Authoring review (unattended land, not blocking)**, and the PR merges anyway, so the flagged text sits on the default branch until it is repaired.

### A rules change from a chat

A change `exobrain-land` step 3 gates needs behavior tests before it lands, so a chat hands it to a background worker ([`OPENCLAW.md`](../../OPENCLAW.md) § Landing from a chat turn). The reply says the change is being verified, not live; the chat hears back with the PR, with what stopped it, or with a question only the person can answer. Until it lands, the new rule does not apply. The tests take minutes and real agent usage.

### The sweep

`scripts/land.sh --sweep`, scheduled in the `crons.json` of the OpenClaw host, lands whatever a land left behind. Every land claims its worktree first, so one that dies leaves a claim the sweep picks up (a claim made with `--machinery-verified` carries the assertion, and one made with a stand-in reason for an index row carries the reason). From any checkout of the repo, the sweep lands every worktree a background land claimed, and every clean worktree ahead of the default branch and untouched for about an hour (`EXOBRAIN_LAND_QUIET_MINUTES`), one a foreground land claimed included: its session is there to fix what stopped it. It leaves alone a dirty worktree, claimed or not, a shared-machinery change whose claim carries no `--machinery-verified`, and a change to what auto-loads that no passing behavior run covers — those wait for a session to verify them — and reports any of them as stale once it has waited a couple of days (`EXOBRAIN_LAND_STALE_DAYS`), which fails the job and sends its alert. With a mount declared, a review finding stops a background land, and only the land's log and the sweep's failing run report it, so schedule the sweep before landing from a channel turn there.

### Who fixes the findings

A scheduled job on the OpenClaw host runs the `exobrain-repair-findings` skill: one agent session for each PR with unrepaired findings. The session fixes wording and placement, never a recorded fact, lands any repair as its own PR, and labels the source PR `findings-repaired`. The skill has the full procedure.

## Checking on a land

| Question | Where to look |
|---|---|
| Did a background land finish? | The forge's PR list, or `.git/land-logs/<branch>.log` in the OpenClaw host's main checkout |
| Is a change stuck? | `git worktree list` in the main checkout; the sweep's alert names stale ones |
| Which findings are waiting for repair? | `skills/exobrain-repair-findings/scripts/findings-pending.sh` |
| What has been repaired? | `gh pr list --state merged --label findings-repaired` |
| When do the sweep and the repair run? | Their entries in the `crons.json` of the OpenClaw host |
| Did they run? | The scheduler's run history on that host (`openclaw cron runs` under OpenClaw) |
