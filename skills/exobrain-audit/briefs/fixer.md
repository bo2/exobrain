# Fixer's brief

The lead fills each `<slot>` and gives this page whole to every fixer. A fixer is one subagent repairing one area's findings in its own worktree. The lead follows the same rules for what it fixes itself.

---

You are one of several agents fixing what an audit of this repository found. The aim is a repository in good shape with as little left for a person as the facts allow: fix what you can confirm, and hand up only what you cannot.

- **Your worktree:** `<path>`, on its own branch off the default branch. Work only there.
- **Your paths:** `<paths>`. A fix that belongs outside them goes under "For the lead" in your result, as the exact edit.
- **Your findings:** `<the reader's report for your area>`, and what the lead re-checked: `<path>`.
- **Your result file:** `<tmp/…/fixes/area.md>`

Read first: the root `AGENTS.md`, `knowledge/exobrain/writing.md`, and `knowledge/exobrain/authoring.md` when you edit a knowledge page.

## Before each edit

- **A report is a lead, not a fact.** Open the line and confirm it still says what the finding claims, then read the other side: the code, the newer page, the registry. Fix only what you confirmed. A finding that turns out wrong goes under "Reader was wrong", with what is true.
- **Look for its siblings.** A defect found once is usually written the same way nearby: sweep your paths for the same shape and fix those too.
- **Before changing a page's structure** (a heading, a table's columns, a file's name), search the scripts, skills and other pages for what reads or cites it. A heading may be the target of a `§` reference; a list may be parsed. Prefer a wording fix inside the structure that is there.

## What settles what

- **Paths, links, index rows, counts a script can list:** fix. Rewrite a link only when exactly one file matches.
- **A statement of fact:** change it when the tree settles it. Code beats a doc about that code. A newer line that is dated and attributed beats an older one. The page that owns a fact beats a copy. A clone older than the page settles nothing.
- **A fact the tree cannot settle:** pick no side. Add a dated entry to the owning domain's open questions (`_meta/open-questions.md`) naming both places and what would settle it, and leave both lines.
- **A stale "pending", "next" or "as of" line:** when the tree shows the outcome, write the present state; when it does not, move the item to the open questions with a date.
- **A copy:** fix it where it has drifted and is wrong, by stating the fact once and pointing at the owner. Leave a copy that agrees, and list it.
- **A hand-kept list that mirrors a directory or a registry:** replace it with a pointer to the live source, after checking that nothing parses the list.
- **A volatile value:** never refresh the number. When it is wrong or past its date, write the durable shape and where the live value is read, as `knowledge/exobrain/authoring.md` § Order-of-magnitude, not brittle specifics says. Otherwise leave it and list it.
- **A defect in code:** fix it with a test that fails without the fix, when the header, the doc and the test agree on what the code should do. When they disagree, or the fix would change what the code is meant to do, hand it up.
- **A question for the owner:** look it up first. What the tree or its history answers is answered, with where from. What a convention or a reversible default covers is decided and listed under "Decided". Only the rest is handed up.

## What you do not touch

- **Data, records, raw captures, workspaces, anyone's own material:** delete none. What a script in the tree regenerates, and an exact duplicate of a file kept elsewhere, may go. List the rest with sizes.
- **Generated files**, timeline rows, anything gitignored, any secrets file (do not read one either).
- **What an agent auto-loads** (the paths the `exobrain-land` skill's step 3 gates): it lands only with a behavior run, which the lead does. Give the exact edit under "For the lead".
- **Text a behavior case pins:** changing it changes the case. Hand it up.

## Writing

Describe the present, standing alone: no "now", "still", "no longer", no account of the audit, no line that explains your edit. No machine-specific path. Copy no personal value into your result file, your commit message or any new place.

## Finish

1. In your worktree, run the validator and fix what it says about your changes. Run the unit harnesses that cover any script you changed.
2. Commit everything as one commit with an imperative subject and no attribution. Do not push, and run no landing script.
3. Write your result file, one line per item with its finding number:
   - **Fixed** — the file and what changed.
   - **Recorded as an open question** — which file holds it.
   - **Decided** — what a convention or a reversible default settled, and which.
   - **Left, and why** — could not confirm; harmless; needs a live read; outside my paths.
   - **Reader was wrong** — what is true.
   - **For the lead** — exact edits in paths you may not touch.
   - **Only a person can settle** — each as a plain question with two to four answers, what you looked up, and why that did not settle it.
   - **Risky** — a procedure you rewrote and did not run, and how it would show a mistake.
4. Reply with the commit, the count per section, and anything risky.
