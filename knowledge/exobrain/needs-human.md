# Needs-human

The ledger of what an agent could not settle alone and that waits for a person's judgment, knowledge or authority, whatever found it. One ledger per instance holds every such item: readers add to it, one skill asks, and channels carry the asking.

## Parts

| Part | What it does |
|---|---|
| `scripts/needs-human.py` | The ledger: takes items in, routes each to a person, says what to ask next, settles items, and checks a fix's lines before it is applied. Its header holds the item's fields, the kinds, the statuses and the commands |
| `local/needs-human/ledger.json` | The state, in the main checkout's gitignored `local/` ([`scopes.md`](scopes.md) § The local scope), shared by its worktrees and never tracked. A write holds a lock beside it |
| `needs-human.json` | This instance's values, at the repository root: who can be asked, which of them is the curator, and how many new items a person is sent in a day |
| The `exobrain-needs-human` skill | Researching before an item goes in, presenting a person their next item, acting on the answer by its kind |
| Readers | Whatever raises an item: `take` reads a reader's outbox whole — the knowledge reads' ([`knowledge-reads.md`](knowledge-reads.md)) among them — and `add` records one item from a session |
| Channels | How an item reaches a person and an answer comes back |

## What holds for every item

- **It says what was tried.** An item with no account of what was looked up, and why that did not settle it, is refused.
- **It is routed once**, when it is taken in: a fix to the curator, a question to the member it names, anything else to the curator.
- **A person is asked one item at a time**, and no more new ones in a day than the settings allow. An item left unanswered for long is named by `counts`: that person's queue waits on it.
- **Nothing settled is raised again.** A reader asks for the skip list before it reads: the id of every settled item, and a key for each line an open item flags, so nobody is asked twice about a line.
- **A question may arrive with a proposed answer**: one a reader found in the repository, with the lines that show it and why. It is routed to the curator and still waits for a person, who confirms it or picks another; nothing is applied before.
- **A fix is applied only on a yes, and only while its lines still read as found.** Otherwise it goes stale, nothing is applied, and a reader may find it again.
- **An answer may be recorded before its change is made.** An answer that arrives where no agent can act on it, or whose change is more than the asking session should make, is recorded as waiting; `unapplied` lists such answers, and the next run of whatever raised the item, or any session, makes the change and marks it `applied`. A waiting answer whose lines have changed since goes stale instead.
- **A kind brings its own fields and its own handling**, from a table in the script.

## Research before asking

Before an item is added, an agent runs the triage of [`grill.md`](grill.md) § Explore before asking: what a lookup answers is looked up and closed; what a convention or a reversible default covers is decided and said; only what turns on a person's judgment, knowledge or authority goes in. The skill holds the procedure.

## Channels

A channel carries an item to a person and the answer back. Channels are bindings of an instance; the ledger is their one source and knows none of them. A channel must be private: a direct conversation with the one person an item is for, never a group. Any item may travel over such a channel.

Every instance has one channel, the session-start line: `scripts/exobrain-healthcheck.sh` prints a note when items wait, with a count per person and the skill that asks them, and a second note when answers are recorded whose change is not made yet. The person then asks for them in a session, where the agent presents their items one at a time.
