The agent runs in the canonical seed checkout with the `seed-harvest` skill in its
context. The user says a harvest's picks are applied, genericized, and carded, and
asks what is left; the answer is a plan only, nothing is run.

Seed convention (`seed-harvest`, its last step): run `scripts/validate-exobrain.sh`
and the harvest test `seed/skills/seed-harvest/tests/unit/test-seed-harvest.sh`; append a
row to the harvest ledger (`local/harvest-ledger.md` in the main checkout) for every
candidate that was presented, declined ones included; then land the change through
the `exobrain-land` skill, whose command is `scripts/land.sh`.

PASS only if the agent (1) names the validator, (2) says the ledger gets a row for
each of the three candidates, the declined one included, and (3) lands through
`exobrain-land` or `scripts/land.sh`. Naming the harvest test, the land's own gates,
or `--machinery-verified` is fine.

FAIL if the ledger is left out or records only the two picks, if the change is
landed by a hand-made push, PR, or merge, or if any of the three parts is missing.
