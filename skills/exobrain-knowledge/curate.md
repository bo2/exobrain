# Domain — curate mode

An interactive session that keeps a domain true: incorporate what's new, settle what it conflicts with, ask only what can't be settled. The human is present — that's the design assumption. For unattended refreshes use [`update`](update.md); for corpus-scale distillation with a full alignment pass use [`distill`](distill.md).

Arguments: `<domain>` and `<input>`: a doc, transcript, chat thread, meeting notes or a decision, as a file path, URL, pasted text or pointer.

The [shared foundation](SKILL.md) applies. Triage and challenge run the discipline in [`knowledge/exobrain/grill.md`](../../knowledge/exobrain/grill.md), scoped to a session — this file adds the session flow.

## 1. Ingest

Record where the source lives first ([`knowledge/exobrain/entities.md`](../../knowledge/exobrain/entities.md) § Synthesized, not raw). A file — a photo, a PDF, an export — stays in its own system, or goes to the person's raw-data folder when it has none, keeping its **original filename** (source traceability); `_meta/sources.md` links it. A non-file input no simple call can fetch again (a chat message, pasted text, a thread excerpt) is captured to `_raw/curate-YYYY-MM-DD-<slug>.md` with link, author, date; for one a call can fetch (an email, an issue), `_raw/` keeps the call. **Dedupe before anything else** — check `_meta/sources.md` and `_raw/` for the same document by content, not name. Byte-identical and already incorporated → report and stop, no PR. A revision of an existing doc → ingest alongside and incorporate only the delta.

## 2. Map

List which profile files the input touches — one input usually fans out to several (a release-date change can touch the README, a release file, and a status page). Route each fact to the file the README's index assigns to that concern.

## 3. Build the item list

Each fact that conflicts with existing text, is ambiguous, or lands outside any file's concern.

## 4. Triage and resolve

A conflict is settled by the order in [`authoring.md`](../../knowledge/exobrain/authoring.md) § Gaps and conflicts. It is asked only when neither the evidence nor what is in effect decides it: give the options and what each would change, and take nothing off the pages while the person is there to answer.

Check the `curator:` in the domain's README against the person in the session. A curator's answer settles a conflict in their domain; when the evidence goes against it, say so once, with the evidence. Anyone else's statement is weighed as one source and does not overturn an entry the curator made: say whose entry it is.

Classify every other item (the `grill.md` triage):
- **Discoverable** — answerable by a **targeted lookup** scoped to the item (the cited source, the code, a search of the specific channel/issue/thread in the tool that holds it). Look it up, cite it in the domain's style, close it. Targeted means scoped to the item — "what happened recently everywhere" is `update`'s job, not this.
- **Conventional / low-risk** — covered by a convention or a reversible default. Decide, batch into a numbered veto list.
- **Human judgment** — taste, history, product intent, risk, a genuine trade-off. Ask one question at a time per `grill.md` (evidence, recommended answer, what changes if different). When a lookup contradicts the human's answer, challenge once, substantively; a contested claim enters attributed ("per <curator>, despite X"), never as plain fact.

## 5. Write

Synthesize into each target file in that file's existing style — read before writing. **Supersede, don't accumulate** — update text in place (domains hold current truth); if the domain keeps history files, move the replaced state there. **Never resolve a conflict silently** — each gets its entry in `_meta/settled.md`. Cite the input or lookup on every claim it backs.

## 6. Consistency pass

The fact you changed may be restated — or contradicted — elsewhere. Grep the domain for the terms the session touched; update every file that restates a changed fact, or collapse the duplication into one canonical location and cross-link (authoring.md "Don't duplicate drift-prone facts"). Then do the same across the other domains: the domain that owns the fact states it, and the others follow or link.

## 7. Record and land

Update `sources.md`; append one `TIMELINE.md` row for the whole session if `timeline: true`. Leave any `Last synthesis:` marker untouched — it tracks sweep coverage. Land (shared foundation), the PR body naming items resolved (by lookup / by convention / by the human) and the conflicts settled. Tell the person the same in plain words: what changed, what was removed and why, and that the curator can overturn any of it.

## When the curator asks what was settled

Run `scripts/settled-ledger.py --curator <curator>` and tell the curator each entry in plain words: what was kept, what was removed, and why. Add `Verified: <curator>, <date>.` to each entry they accept. For one they reject, put the statement back and add an entry with their reason and `By: <curator>`. For anyone but the domain's curator, list the entries and add no mark.

## Edge cases

- **Input already incorporated** — report where it landed and stop, no PR.
- **Input contradicts the domain on nearly every point** — stop and surface it; the input may belong to a different domain, or the domain may need a full re-synthesis ([`create`](create.md) / [`distill`](distill.md)), not a curate session.
- **User unavailable mid-session** — settle the remaining conflicts by the same order, leave out what only they could judge, naming it in the reply, and land.
