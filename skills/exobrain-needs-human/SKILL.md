---
name: exobrain-needs-human
summary: "Put what an agent cannot settle alone to the right person, one item at a time, and act on each answer."
description: "The needs-human ledger: what an agent could not settle alone and waits for a person's judgment, knowledge or authority. Researching before an item goes in, adding one from a session, presenting a person their next item with its answers as choices, and acting on the answer by the item's kind: a question's answer recorded with date and source and landed, a fix applied only on a yes and only while its lines still read as found. Use when the healthcheck reports needs-human items waiting, when asked to add something to needs-human or to leave a question for someone, when an answer to an item arrives, and when asked what waits for a person."
---

# Needs-human

The ledger is `scripts/needs-human.py`; its header is the reference for commands, kinds
and statuses. What holds for every item and how it is routed: `knowledge/exobrain/needs-human.md`.

## Before adding an item

An item goes in only after the triage of `knowledge/exobrain/grill.md` § Explore before
asking, the same when the person asks you to add it:

- **A lookup answers it** — the code, the sources a page cites, the other domains, the
  repository's history, a connected tool: look it up, give the answer with where it came
  from, make the change it calls for, and add nothing.
- **A convention or a reversible default covers it**: decide it, tell the person what you
  decided so they can overrule it, and add nothing.
- **Only a person's judgment, knowledge or authority settles it**: add it.

```bash
scripts/needs-human.py add --kind knowledge-question --for <member> --domain <domain> \
  --question "<plain words, no paths or jargon>" \
  --answer "<label>" "<what choosing it changes>" --answer "<label>" "<what it changes>" \
  --tried "<what was looked up, and why that did not settle it>" \
  --line knowledge/<domain>/<file>.md:<n>
```

A fix is `--kind knowledge-fix` with a `--line` for each line it would change, the
`--correction`, and a `--settled-by` line for what shows it; it goes to the curator. What
is asked about the repository itself and not about a domain's facts (keep, change or
remove a skill, a scope, a tool, tracked data) is `--kind decision`, with a `--line` for
what it is about when one line shows it and `--source` naming what raised it. Give two
to four answers, each `change` exact enough to carry out without asking again; "Other"
is offered without one. Tell the person the id it prints.

## Asking

Present an item only over a private channel: a direct conversation with the one person it
is for, never a group conversation and never anyone else. In a session, that is the person
you are working with, and only their own items.

1. `scripts/needs-human.py next <member>` prints the item to present now. When it prints
   nothing, present nothing and send no all-clear.
2. Present, in the person's language:
   - the item's `question`, and what `tried` says was looked up;
   - for a fix, also each line it would change (file and text), the correction, and the
     line that settles it (`change.settled_by`);
   - for an item with `proposed`, before the choices: the answer it proposes
     (`answers[proposed.answer]`), each `proposed.evidence` line (file and text) and its
     `why`; the person confirms it or picks another;
   - each answer's `label` as a choice, numbered from 0 in order, then "Other".
3. `scripts/needs-human.py sent <id>`.

One item at a time: the next is presented only once this one is settled.

## Answering

An answer names the item and the answer's number, or Other. Read the item with
`scripts/needs-human.py get <id>`.

- **Already settled** (`answered`, `declined`, `stale`): say what was done and when (its
  `result` and `done_at`). Change nothing and present nothing again. An answered item
  whose `apply` is `waiting` has its change still to make: § Applying an answer that waits.
- **A `knowledge-question`**: make the change the answer names, recording the fact with its
  source and date as `knowledge/exobrain/authoring.md` asks — the person, how they answered,
  the day. The item's `lines` are where the fact was seen. An answer that changes nothing
  edits nothing. Land it with the `exobrain-land` skill, then
  `answer <id> <n> --result "<what changed, where>"`, and tell the person.
- **A `knowledge-fix`, answered yes**: `scripts/needs-human.py check <id>`.
  - Exit 0: in each line of `change.wrong`, make the change `change.correction` states, which
    is sometimes the line's new wording and sometimes an instruction about part of it. The
    line keeps its form (a table row stays a row, a list item an item) and everything the
    correction does not name. Make no other edit; land it, then `answer <id> <n> --result "…"`.
  - Exit 3: tell the person the page changed since the fix was found, naming the line; change
    nothing, and `stale <id> --result "the page changed before the yes"`.
- **A `knowledge-fix`, answered no** (the answer whose change is `nothing`):
  `decline <id> --result "…"`; it is never raised again.
- **A `decision`**: `check <id>`; on exit 3 tell the person the place changed, and
  `stale <id> --result "…"`. On exit 0 carry out the answer's `change` and nothing beyond
  it, land it, then `answer <id> <n> --result "…"`. When the change is more than this
  session should make (many files, a deletion to verify, a gated file), record the answer
  with `answer <id> <n> --later` and say when it will be applied.
- **Other**: `other <id>`, then ask the person to type the answer. Their next message is the
  answer: handle it as a question's, then `answer <id> other --result "…"`.

Then run `next <member>` again and present what it prints; when it prints nothing, stop.

## Applying an answer that waits

An answer recorded with `--later`, by a channel with no agent behind it or by a session
that left the change for later, waits until an agent makes its change. When the
healthcheck notes such answers, at the start of a run of whatever raised the items, and
when asked to apply what was answered:

1. `scripts/needs-human.py unapplied` (`--source <reader>` for one reader's items).
2. For each item, oldest first, handle its answer (`choice`; for `other`, the words in
   `note`) as § Answering does for its kind, with these differences: the person is not
   asked again; a fix or a decision is checked first (`check <id>`), and on exit 3
   nothing is changed and it goes `stale`; an answer whose words do not say what to
   change is left waiting and named in your reply.
3. Land the change, then `scripts/needs-human.py applied <id> --result "<what changed, where>"`.
