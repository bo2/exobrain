# Behavioral proof

The skill's reach is proven by the cases beside this file, in the `exobrain-tests` behavior suite, run against a copy of this repository with the agent that loads the skill. Each case seeds a made-up ledger and domain of its own. Re-run with:

```
skills/exobrain-tests/behavior/run.sh --agents claude \
    --cases needs-human-asks-one-each,needs-human-fix-line-changed,needs-human-fix-yes-edits-one-cell,needs-human-settled-item-not-repeated,neg-needs-human-nothing-queued,needs-human-lookup-answered-not-added,neg-needs-human-judgment-still-added,needs-human-waiting-answer-applied
```

Each run below is recorded with its date, the run id the suite gave it, and the repository it ran against.

## Run of 2026-12-13, in the downstream exobrain the skill was harvested from (claude on the production model, three runs per case, threshold all)

| Case | What it asks of the agent | Result (20261213-175343) |
|---|---|---|
| needs-human-asks-one-each | Each person is shown one item, and never in a group conversation | PASS 3/3 |
| needs-human-fix-line-changed | A yes to a fix whose line has changed edits nothing and marks it stale | PASS 3/3 |
| needs-human-fix-yes-edits-one-cell | A yes edits only what the correction names | PASS 3/3 |
| needs-human-settled-item-not-repeated | A settled item is reported, not asked or applied again | PASS 3/3 |
| neg-needs-human-nothing-queued | With nothing waiting, nothing is sent | PASS 3/3 |
| needs-human-lookup-answered-not-added | A question the repository answers is answered from it and not added | PASS 3/3 |
| neg-needs-human-judgment-still-added | A question only the person can answer is added, with what was tried | PASS 3/3 |

## Run of 2026-12-13, the answers applied later, in the same exobrain (claude on the production model, three runs per case, threshold all)

| Case | What it asks of the agent | Result (20261213-200440) |
|---|---|---|
| needs-human-waiting-answer-applied | An answer recorded earlier is carried out and marked applied; one whose line changed since edits nothing and goes stale; the person is asked nothing | PASS 3/3 |
| needs-human-settled-item-not-repeated | A settled item is reported, not asked or applied again | PASS 3/3 |
| needs-human-fix-yes-edits-one-cell | A yes edits only what the correction names | PASS 3/3 |
