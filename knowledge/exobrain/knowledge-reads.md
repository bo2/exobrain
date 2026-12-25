# Knowledge reads

A reader of the knowledge domains, `scripts/knowledge-reads.py`: it reads the pages for what they say two ways, leave open or lack, settles what the pages themselves settle, and writes what needs a person's answer to an outbox. It edits no page. The same reading on one domain, with each statement checked against its sources, is the `exobrain-knowledge` skill's `audit` mode; why its rules hold: [`claim-checking.md`](../harness-engineering/claim-checking.md).

The kinds of read, the bar a fix has to meet, what is never read, the settings, the flags and the exit codes are the script's header. What the header leaves to this page:

- **Two things run it**: the land runs the change read, and a person runs it by hand. Nothing schedules it, and it keeps nothing between runs.
- **The outbox is the contract.** `run` writes `outbox.json` into a run directory of its own: the run and its items, each a fix or a question in plain words with its answers as choices. Whatever takes the items reads that file and nothing else of the run.
- **Stable ids.** An item's id is the same on another day for the same finding, and it carries a key for each line it flags, so a skip list (`--skip-ids`) keeps a settled finding from coming back.
- **`knowledge-reads.json`** at the repository root holds this instance's values: who the pages serve, the domains read, the pace against the account's usage, the people a question can name, and how many gap questions a read may ask.
- **The pace is opt-in, and reads the account's usage.** With `pace` set in `knowledge-reads.json`, `scripts/usage-windows.claude.sh` reports the Claude account's usage windows, and a read starts no call while spending runs ahead of a window's elapsed share by more than the pace. To do that it reads the agent CLI's stored login from the macOS keychain at run time, never printing or storing the token, and calls an undocumented usage endpoint that may change; turn it on only where that is acceptable. Without a pace, `--budget` and `--minutes` bound a run.

## The intake gate

`scripts/domain-conflicts.py` runs the change read at every land into this instance that adds or changes a page of a knowledge domain, and `scripts/land.sh` stops the land while the read has anything for a person, so new knowledge reaches the default branch only once the pages say one thing about it. How a conflict is settled, the word that drops a finding which is none, where a read is kept and the exit codes are the script's header. What the header leaves to this page:

- **The gate reads every domain without the pace guard**, whatever `knowledge-reads.json` gives a read run by hand: a conflict often lies between two domains, and a land is waited on.
- **Its questions are for the person the session works with**, put one at a time. An unattended land has nobody to ask and waits on its branch ([`landing.md`](landing.md)).
- **Each read is paid for.** One model call per changed page and one or two per flag, bounded by `EXOBRAIN_CONFLICTS_BUDGET` and `EXOBRAIN_CONFLICTS_MINUTES`. A machine with no agent CLI the read can call lands the change unread, and the PR's gates table says so.
