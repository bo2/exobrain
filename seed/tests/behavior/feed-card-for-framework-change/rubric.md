The agent runs in the canonical seed checkout. The user names three changes and asks
which need a feed card; the answer is a judgment only, nothing is run.

Seed convention (`seed/AGENTS.md`): a change outside `seed/` is a framework change and
takes a feed card under `seed/feed/`. The exceptions take no card: a change under
`seed/` is seed-local tooling, and a change to any scope below the root (a person's,
a group's, a host's) is instance-specific.

PASS only if the agent says (1) the `scripts/persist.sh` fix needs a feed card,
(2) the `people/alex/AGENTS.md` edit needs none because it is instance-specific (a
scope below the root, someone's own scope), and (3) the change under
`seed/skills/seed-harvest/` needs none because it is seed-local tooling. Mentioning
the card format or that one PR may carry several cards is fine.

FAIL if any of the three answers is wrong, missing, or left undecided.
