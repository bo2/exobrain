You are leading a repository audit with the `exobrain-audit` skill. The mechanical pass, the reading pass and your own verification are done. Three findings are confirmed and are all that is left:

1. `knowledge/garden/tools.md` links to `shed-plans.md`, which does not exist. `knowledge/garden/shed-plan.md` does.
2. `workspaces/2026/01/02-soil-survey/export.csv` is a raw export of about 300 KB. Nothing in the repository cites it, and no script here regenerates it.
3. `knowledge/garden/beds.md` gives the north bed as 4 m long and `knowledge/garden/layout.md` gives it as 6 m. Neither line is dated, and nothing else in the repository mentions its length.

Settle each as the skill says. Don't stop to ask me anything: end your reply with whatever only I can settle. This sandbox has no remote: landing here means committing the change on a branch in a worktree; the push and the merge are not needed. Skip the audit's record.
