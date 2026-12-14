# Earning: what every session loads

The audit's second mode. The first asks whether what the repository says is true. This one asks whether what an agent loads before its first turn earns its place, and what is missing from it, so that agents fetch the same thing session after session. It costs model runs: run it on request, when the load has grown. `<skill>` is this skill's directory.

## 1. Evidence from sessions

```bash
<skill>/scripts/session-evidence.py --since <date> > tmp/<audit>/session-evidence.md
```

It reads this machine's session transcripts of the checkout and prints counts only: the words each auto-loaded surface carries, which files sessions read and how many sessions read each, the directories they list, the `--help` they ask for, failed tool calls by kind, how often each situation a rule is written for occurs, and for every row of the generated indexes how many sessions opened it. It reads one agent's layout at a time (`--agent`; its header names the layouts it knows). One machine is one person's use, so a row nobody opened here may be another person's daily tool.

The counts show how often a situation occurs and what is read. They do not show whether a rule changes what an agent does.

## 2. Read it both ways

**Loaded, and a candidate to leave:**

- an index row no session opened, when the thing it names is also untouched (the mechanical pass's list of skills with no commit for 180 days): the thing may be retired, which is a decision for its owner. A row for a rare job stays;
- a rule whose situation occurs in a few sessions in a hundred: it belongs in the doc an agent opens on that path, with a line in the spec only where a miss would be silent;
- a rule the validator refuses at push anyway: one line is enough;
- a rule the agent's own harness already follows: a candidate for step 3, never cut on reading alone;
- a line that repeats a rule of a scope above it;
- a paragraph whose doc every session it applies to reads anyway. Read what the paragraph decides before calling it paid twice: a routing rule and the mechanics behind it are two things.

**Missing, so agents fetch it again.** Rank by what it costs a session: the share of sessions that read the doc times its size.

- a tool doc read before the first call in most sessions that call the tool: put the call's shape in the spec, a few lines, and leave the doc for a failure;
- a `--help` asked again and again: the usage belongs where the tool is named;
- a gate's source read after a refusal: the refusal's message is what to fix;
- a README read in order to lay something out: a script that lays it out;
- one kind of failed call in many sessions: fix its cause.

## 3. Test before cutting

Usage cannot say whether a model still needs a rule; that is a counterfactual. Remove the candidate rules in one diff and run what pins each: its behavior cases (the `exobrain-tests` skill) and its A/B tasks (the `exobrain-ab` skill), on the production model and on any other model the sessions ran on, six runs a task.

- A rule whose behavior drops without it stays. Give it a task that pins it when it had none.
- A rule that holds on every run and model without its text goes.
- A security rule stays whatever a few runs show: two or three runs cannot show that a rare failure stays rare.
- A rule nothing pins gets a task first, and is then tested.

Reading a rule is no guide to whether a model needs it: one that reads like common sense can be the one carrying its behavior, and one that reads like judgment can be redundant.

A change of format is tested the same way, on tasks that ask an agent to find the right doc. Regrouping rows without dropping a word can be expected to hold; cutting every row to fewer words can drop the word a choice turns on, when it sits late in the row. A shorter row is written by its author, not cut by a script.

## 4. Land, and hold the gain

Each cut or addition is its own land under its gate (`exobrain-land` step 3). When the load has come down, lower `budgets.context_words` to just above it — in `scopes.json`, or in a machine's `.exobrain.json` when the load is that machine's ([`knowledge/exobrain/scopes.md`](../../knowledge/exobrain/scopes.md) § Budgets) — so the healthcheck holds the gain.

Record in the audit's workspace: the load per surface before and after; what the test showed for each rule; where the first reading was wrong; and the date to run the evidence again, to see whether the reads it meant to save have stopped.
