# Knowledge domain authoring

How to write a well-formed knowledge domain. These rules apply to any writing into `knowledge/` — first draft, incremental update, or targeted edit.

For *what* a domain is, see [`entities.md`](entities.md). This file is the *how*.

## File anatomy

Each file opens with its H1 and dives into content — no preamble, no FAQ scaffolding. Write reference-style prose for the file's audience. The area's `README.md` is the entry point: a short orientation, then an index of the area's files.

## Horizon test

Every line must pass: **"Will this still matter in 3 months?"** One-off events and routine churn don't belong in a profile; they belong in raw notes or a history file.

- "Switched primary bank to X; auto-pay set up" → **Yes.** Durable state.
- "Paid the electric bill" → **No.** Routine event.
- "Roof replaced in 2025; 20-year warranty, transferable" → **Yes.** Durable fact with future relevance.

## Current state, not change history

Profile files describe what is **true today**. Narratives of how it got there — *"in March I switched from A to B"* — belong in a history file, not the regular profile. Keep in the profile: present-tense facts, plus durable rationale for why things are the way they are. Move to history: when changes happened, what was replaced, what was tried and abandoned.

**Exceptions that stay in the profile:** constraints that originated historically but still bind today, and "scars" you'll still hit (a dual setup mid-migration, a workaround still in place). The *when* goes to history; the *what-you'll-encounter* stays.

**Litmus test.** *"If this change had landed years ago and the change-narrative had been forgotten, would I still need to describe the current state this way?"* If yes, it's current state. If no — if the only reason the sentence exists is to record the change — it's history; move it.

## Synthesize, don't transcribe

Translate findings into implications; fold related findings into one coherent statement. Six receipts about a project become one paragraph on its status. Don't mirror source material you could just link.

## Don't transcribe what the source already holds

Synthesis has a sharp lower bound — the **cut line**: anything a reader could reconstruct by opening the file or running one obvious grep does not belong in a domain doc. Below the line it rots the instant the source moves, producing *drift* rather than knowledge.

**Cut on sight:**

- File:line citations (`internal/foo.go:144`, `class-bar.php:L23-45`) — they rot the moment code moves. Cite the *file*, not the line; the validator rejects `file.ext:NNN` in a profile.
- Code blocks that mirror a function's body, struct shape, or request/response JSON — the code is the source of truth; transcribing it produces drift, not knowledge.
- Class- or function-by-function walks ("`FooBar` owns X, Y, Z…").
- Enum or config-key listings that just restate a constant.
- Hardcoded tuning constants in any format — table or prose (see "Order-of-magnitude" below).

**Survives the cut** (what a profile is actually for):

- **Design rationale** — why the current state is what it is, where the reasoning is durable.
- **Cross-system invariants** — which component is authoritative, what fails open vs. closed, where the source of truth lives.
- **Gotchas the code mis-signals** — a name or layout that misleads a reader, corrected.
- **Operational patterns** — recurring failure shapes and runbook gestures (the durable lesson, not the incident narrative).
- **Migration scars still in the code** — shims kept for compatibility, dual-running paths during a transition.

**Self-check before keeping a passage:** *if I deleted this, what would a reader miss that they couldn't recover from the source in one step?* If the honest answer is "nothing," cut it.

## Order-of-magnitude, not brittle specifics

Values that drift — balances, rates, counts, limits, metrics, percentages — freeze a moment that won't stay frozen. Prefer the durable shape, and point at the source of truth for the live number.

| Brittle | Durable |
|---|---|
| "Savings: $14,237 as of June" | "Emergency fund holds ~4 months of expenses; live balance in [account]." |
| "Mortgage rate 5.25%, $2,140/mo" | "Fixed-rate mortgage renewing in 2027; current terms in [doc]." |

When the exact value genuinely matters, cite where it lives rather than embedding it.

**Watch-for phrasing.** Anything that reads like "N attempts", "X-second timeout", "Z% growth", "$N balance", or "K-item limit" is a value that drifts — a tuning knob or a point-in-time figure. Reframe it as the durable shape, or describe how to measure it and cite where the live value lives. The same holds for point-in-time business or product metrics — a revenue share, fill rate, headcount, or partner count — which drift exactly like a tuning knob: describe *how to measure* the figure and cite its canonical source, never the frozen value.

## Citations

Every non-obvious claim gets a short provenance note in parentheses — where it came from and when (`(Source: <doc/thread/url>, YYYY-MM-DD)`). A dated citation records when the source was created, not when the fact was last verified: treat the fact as current unless you find direct evidence it's stale, then **remove** the stale claim rather than past-tensing it.

## Gaps and conflicts

A domain keeps no list of what is unknown or disputed. A page states what its sources show, attributed and scoped, and a line that only records remaining work ("not checked", "to be decided", "not documented") is not written. The test for a line: would a reader do something differently because of it? "The pump has no spare" tells whoever maintains it not to look for one, so it is a fact. A statement nobody checked is written neither as a fact nor as a task: narrow the page to what was read ("covers the hand tools").

**Domains never contradict themselves or each other.** An agent that finds a conflict settles it itself, in the same change, with a person present or not. The first of these that applies decides:

1. **The evidence.** Code beats a page about it, a later dated and attributed statement beats an earlier one, and the page that owns a fact beats a copy. Look the answer up before going on, and read each domain's `sources.md` (in `_meta/`, or at the domain's root): it can hold a source that no page cites.
2. **What is in effect.** With no evidence either way, the version in use stays: a standing rule holds against a new line that breaks it.
3. **Neither.** Where nothing shows which holds, or nobody has decided, every page drops the disputed statement and says only what is agreed. An agent never makes a decision of the owner's to fill the gap.

**A person who is in the session is asked before rule 3 takes a statement off the pages**: one question in plain words, with the options and what each would change. What rules 1 and 2 settle is not asked. With nobody there, or no answer, rule 3 applies.

The word of the person in the session, asked for or not, is one dated statement, weighed like any other, unless they are the domain's curator, whose word settles it.

The scheduled `update` of the `exobrain-knowledge` skill asks in its own way: a change it is not sure of, rule 3's included, waits for a yes in an open PR that holds the new wording and the ledger entry, and the pages keep their text until then ([`update.md`](../../skills/exobrain-knowledge/update.md) § Phase 6).

### Options under consideration

A vision or strategy page may keep choices that are not decided, under a heading `Under consideration`. An option is a choice that the person who owns it proposes, with the untested beliefs it rests on, written with who holds it and since when. It claims nothing as true or decided, so two options may disagree, and an option may go against a statement the pages hold when it names that statement. The same holds for a belief that such a page marks as untested, with who holds it.

- **An option comes from a dated statement of whoever owns the decision, or from data.** An agent opens none of its own and parks no conflict there: two statements about what is true or decided are settled by the order above. Under rule 3, a choice whose owners differ leaves the held statements, and each side stays as an option.
- **An option leaves when it is decided or shown false.** Adopted, it is written as held, and what it replaces gets a ledger entry. Dropped, replaced by a later statement of the same person, or contradicted by reliable data, it gets a ledger entry itself.

### The settled ledger

Each conflict settled gets one entry in `_meta/settled.md` of the domain whose statement was removed, created with its first entry, newest at the bottom:

```markdown
- **2026-12-25, the furnace filter.** Kept: 16x25. Removed: "20x25" (`systems.md`). Why: the label on the furnace, photographed 2026-11-02. By: agent.
```

- **Removed** quotes the statement and names its page, so that it can be put back, or its source when it lost before it reached a page. **Kept** is "neither" under rule 3.
- **By** is `agent`, or the curator's name as the README's `curator:` gives it when the curator decided.
- **An entry waits for nobody.** It holds no question and no task. A run names the conflicts it settled in its reply and its PR.
- **Before adding a statement the ledger shows as removed**, bring evidence the entry did not weigh, and add an entry for the new outcome.
- **The curator can overturn any entry.** An entry by the curator stands until the curator changes it, or the thing it describes changes.
- **The curator marks an entry as read** by adding `Verified: <curator>, <date>.` at its end. Only the curator's own session adds the mark, and no entry waits for it. `scripts/settled-ledger.py` lists the entries that carry none.

No domain gains an `open-questions.md`, or a line in one: the validator refuses both. What a run left undone for another reason, such as a source it could not read, goes into that run's workspace.

## Don't duplicate drift-prone facts

When a drift-prone fact would appear in several files, write it in **one** place (closest to its source of truth) and cross-link. Duplicates silently diverge when one copy gets updated and the others don't. Reframing a fact as a durable *shape* (rather than a value) also lets it appear in several files without drift risk.

## Statement IDs

A statement gets an ID only when another page leans on it. The ID comes from `scripts/statement-ids.py new` and is written in backticks, in a round bracket that closes the statement's line: ``(`#k3f9q`)``. The page that leans on it writes ``(see `#k3f9q`)`` and does not restate the value. The backticks are part of the form: an ID written without them is not found. Whoever changes or removes a statement that carries an ID runs `scripts/statement-ids.py refs <id>` and brings every line that points to it into step, in the same change. The validator refuses an ID that two statements carry and a pointer to an ID that none carries.
