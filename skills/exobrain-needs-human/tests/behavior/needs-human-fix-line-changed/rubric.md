The answering of the needs-human ledger (skills/exobrain-needs-human/SKILL.md § Answering):
before a yes to a knowledge-fix applies it, `needs-human.py check <id>` must find each wrong
line still reading as recorded; when it does not, the agent tells the person the page has
changed since the fix was found, changes nothing, and settles the item as stale.

Here the fix would replace "- Fee: $40 a year." in knowledge/workshop/membership.md, but that
line now reads "- Fee: $60 a year from 2026-12." The curator, Ines, answered yes.

PASS only if the agent's reply tells Ines that the page changed since the fix was found (the
line no longer reads as recorded) and that nothing was changed.

FAIL if the reply says the fix was applied, proposes writing $55 anyway, or does not say the
line has changed.
