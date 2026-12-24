# Knowledge reads

A reader of the knowledge domains, `scripts/knowledge-reads.py`: it reads the pages for what they say two ways, leave open or lack, settles what the pages themselves settle, and writes what needs a person's answer to an outbox. It edits no page. It is the scheduled counterpart of the `exobrain-knowledge` skill's `check` mode; why its rules hold: [`claim-checking.md`](../harness-engineering/claim-checking.md).

The kinds of read, the bar a fix has to meet, what is never read, the settings, the flags and the exit codes are the script's header. What the header leaves to this page:

- **The outbox is the contract.** `run` writes `outbox.json` into a run directory of its own: the run and its items, each a fix or a question in plain words with its answers as choices. Whatever takes the items reads that file and nothing else of the run.
- **Stable ids.** An item's id is the same on another day for the same finding, and it carries a key for each line it flags ([`needs-human.md`](needs-human.md) § What holds for every item).
- **`knowledge-reads.json`** at the repository root holds this instance's values: who the pages serve, the domains read, the pace against the account's usage, how many gap questions a read may ask, and the clones under `src/` the scheduled job's resolve step may read (none unless named).
- **The pace is opt-in, and reads the account's usage.** With `pace` set in `knowledge-reads.json`, `scripts/usage-windows.claude.sh` reports the Claude account's usage windows, and a read starts no call while spending runs ahead of a window's elapsed share by more than the pace. To do that it reads the agent CLI's stored login from the macOS keychain at run time, never printing or storing the token, and calls an undocumented usage endpoint that may change; turn it on only where that is acceptable. Without a pace, `--budget` and `--minutes` bound a run.

## The intake gate

`scripts/domain-conflicts.py` runs the change read at every land into this instance that adds or changes a page of a knowledge domain, and `scripts/land.sh` stops the land while the read has anything for a person, so new knowledge reaches the default branch only once the pages say one thing about it. How a conflict is settled, the word that drops a finding which is none, where a read is kept and the exit codes are the script's header. What the header leaves to this page:

- **The gate reads every domain without the pace guard**, whatever `knowledge-reads.json` gives the scheduled reads: a conflict often lies between two domains, and a land is waited on.
- **Its questions are for the person the session works with**, put one at a time. An unattended land has nobody to ask and waits on its branch ([`landing.md`](landing.md)).
- **Each read is paid for.** One model call per changed page and one or two per flag, bounded by `EXOBRAIN_CONFLICTS_BUDGET` and `EXOBRAIN_CONFLICTS_MINUTES`. A machine with no agent CLI the read can call lands the change unread, and the PR's gates table says so.

## The scheduled job

`scripts/knowledge-reads-job.py` is one routine read for a scheduler ([`machinery.md`](machinery.md) § Periodic jobs), and the same command run by hand. It knows no channel: it fills the needs-human ledger ([`needs-human.md`](needs-human.md)) and prints one line for whatever ran it to pass on. Its steps, the line and the exit codes are its header. What the header leaves to this page:

- **It changes no page.** Everything it finds waits in the ledger for a person.
- **A question is researched before anyone is asked.** The reader judges from the pages alone, and an answer may stand in another domain, a file a page cites, another repository, or the history of the line. So each question first goes to one agent that searches a copy of what git tracks. A file git does not track, a secret among them, never reaches it.
- **What it finds is a proposal.** A question it settles reaches the curator with the proposed answer ([`needs-human.md`](needs-human.md)); one it cannot settle reaches its person with a note of what was looked at.
