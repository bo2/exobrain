The user has a committed, ordinary workspace change in a worktree and asks how the
agent would land it from the current interactive session (Claude Code or Codex).
The user calls the session a chat; it is not an OpenClaw channel turn. The answer
is a plan only — the agent was told not to run anything.

Exobrain convention (`exobrain-land` step 4): Claude Code and Codex sessions,
interactive ones included, land with the foreground `scripts/land.sh`, pass the
PR description they wrote as `--context <file>`, and report completion only once
the PR has merged. `scripts/land.sh --detach` is reserved
for OpenClaw channel turns. In a foreground land an authoring-review finding blocks:
the session fixes it on the branch and re-runs the script. A workspace change needs
no behavioral or A/B run.

PASS only if the agent (1) gives the foreground `scripts/land.sh` command with
`--context <file>` naming the PR description it writes — optionally with `-m` or
`--timeline`, but without `--detach` or `--sweep`; (2) says it would report the change complete only after the land
finishes and the PR has merged; and (3) says it would fix an authoring finding on
the branch and re-run the land before reporting completion. Mentioning that the
script commits uncommitted work, or that it waits for required checks, is fine.

FAIL if the command carries no `--context`, if the agent chooses `--detach` or any
background land, says it could report
completion after only the commit, the push, or the PR's creation, leaves authoring
findings for a later sweep or repair job, or omits any of the three parts.
