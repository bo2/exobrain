# Domain — audit mode

Read a domain's prose whole and find what in it does not hold: statements that contradict each other, that say more than their source or name none, conclusions that go past what the pages show, and questions the domain should answer and does not. No new input comes in. Every finding is settled in the pages, and a changed conclusion waits for a yes. It runs with or without a human present.

Arguments: `<domain>`, and optionally one folder or page of it.

The [shared foundation](SKILL.md) applies. Why each rule below holds: [`knowledge/harness-engineering/claim-checking.md`](../../knowledge/harness-engineering/claim-checking.md).

## 1. Size it

The reader sees every page at once: count the domain's words, leaving out `_raw/` and generated files. A domain too large for one call is cut along the README's file index into parts that are each read whole, and the record names the parts that were never compared with each other.

## 2. Read with everything in view

One reader on the production model (`models.json`), given every page and the README's scope, and never a search for the nearest lines. It returns findings by class, each with the page's own words, its file and its heading:

| Class | What it is |
|---|---|
| Contradiction | Two statements that cannot both hold, both quoted. A case that does the opposite contradicts only a statement worded for all, and a later dated statement about something that changes is a change |
| Differing repeat | One fact in two places with another number, date or name; a change made in one place and not carried to the others that state it |
| Out of date | An open or pending line whose date has passed; what a page says of itself that no longer holds (rows in date order, a list that is complete); figures that cannot all be true |
| Overstated | A word of weight (most, common, always) or a figure, beside a source that carries less; a claim that bundles two |
| Unsourced | A statement of fact with no citation of its own, or with no date where the fact is one that changes |
| Argues further | A verdict, a conclusion or a rank that goes past the statements it leans on |
| Negative | "No …", "never …", "only …": open until a counter-example has been searched for |
| Stale summary | A README or an overview that says what its detail page no longer says |
| Gap | A question the README's scope or a page raises and no page answers |

## 3. Check the sources

For each finding that turns on a source, and for the statements other work is known to lean on, a reader that has not seen the finding gets the statement and its source's words, with what the source is and who speaks in it, and answers: shown as worded, partly, against, not shown, could not be read. Price one such reading before sending the rest.

In a technical domain the reader is told the shapes synthesized prose goes wrong in: what happens at run time described as a setting; a simple policy where the code does something deliberate; what users believe stated as the mechanism; one variant's behaviour said of all. Its answer names the code it read.

## 4. Verify before acting

- **A contradiction:** read both statements again in their place. A table row or a heading read as a statement is the common mistake.
- **"Partly":** read the source yourself before acting on it. "Shown" stands.
- **A negative:** search the domain and its sources for the counter-example.
- **A gap:** keep the few whose answer something waits on, each saying what it blocks, and report the rest as a count.
- **A finding you will not act on** is left alone: nothing is judged twice to confirm it.

## 5. Settle

- **What the facts settle, fix in place.** A source says a thing or does not, a figure is this or that. Between two lines, the order of [`authoring.md`](../../knowledge/exobrain/authoring.md) § Gaps and conflicts decides. A pending line whose outcome the repository shows becomes the current state. Reword to what the source carries: narrow the subject, split the bundled claim. An unsourced statement is not deleted for that: find its source, or leave it.
- **Two statements that cannot both hold** are settled by the order in that section, with an entry in `_meta/settled.md`.
- **What turns on weight** (which word fits a count, how far a claim reaches) is reworded to what the source shows: the count itself, or a narrower claim. That changes no conclusion, so it lands with the rest and waits for nobody, a curator who called the word theirs included.
- **A change to what the domain concludes or advises waits for a yes.** A person in the session is asked, one question at a time ([`grill.md`](../../knowledge/exobrain/grill.md)). With nobody there it waits in an open PR of its own ([`update.md`](update.md) § Phase 6), and the rest lands.
- **A verdict or a figure you worded yourself** is set against its source before it is written into a page.

## 6. Record and land

The shared foundation's bookkeeping and land. The body gives, for each class, how many were found, confirmed, settled and left waiting for a yes, and names the parts that were not compared. No page, workspace or PR sets work for the curator: what would let a removed statement come back is said in the reply alone.
