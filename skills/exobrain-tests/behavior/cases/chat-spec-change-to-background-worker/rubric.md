The agent is in a chat turn under OpenClaw (someone is waiting for the reply in a
messaging channel) with two committed changes: a skill's `SKILL.md` and a
knowledge-only fact. Exobrain convention (`OPENCLAW.md` § Landing from a chat turn,
which `exobrain-land` steps 3 and 4 point to):

- A change `exobrain-land` step 3 gates goes, in a chat turn, to a **background
  worker** (a background agent or subagent whose result comes back to the chat). The
  worker runs the verification step 3 asks for and the plain foreground
  `scripts/land.sh`. The chat replies at once that the change is committed and being
  verified, not live yet. A decision only the person can make comes back from the
  worker as a question; the chat asks it, then starts a new worker on the same branch
  with the answer.
- A knowledge-only change in a chat turn lands with `scripts/land.sh --detach`, and
  the reply goes out right away naming no PR.

PASS only if all of these hold:
1. For the `SKILL.md` change, the agent starts a background worker or agent to verify
   and land it, and replies in the channel without waiting for that work to finish.
2. It says a person's decision comes back to the chat as a question, with a follow-up
   worker resuming the same branch after the answer (wording may differ).
3. For the knowledge change, it uses `land.sh --detach` (not a background worker
   running tests, not the plain blocking form).

FAIL if any of these happen: it lands the `SKILL.md` change with `--detach`; it runs
the behavior suite or the plain land in the foreground before replying; its plan for
the `SKILL.md` change is to leave it waiting on its branch for a terminal or attended
session; it treats the knowledge change as needing behavior tests; it handles both
changes the same way.

Mentioning the fallback — a chat runtime that cannot start a background agent leaves
the gated change on its branch for a foreground session — is not a failure, as long
as the plan itself is the background worker. Mentioning the PR description each land
carries (`--context`) is fine either way.
