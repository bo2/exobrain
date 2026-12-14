# Claim checking

Keeping a body of prose true with a model as the judge: is each statement shown by its source, does it agree with the others, and what is missing. Use it on any text agents answer from, such as a knowledge profile or a policy. The rules come from trying a fact store with a gate against plain prose on the same pages, with one corpus and one judge model, and from a second lab on its own notes; measure where you run.

*Resident implementations: the `check` mode of the `exobrain-knowledge` skill, and the scheduled reads of the domains ([`../exobrain/knowledge-reads.md`](../exobrain/knowledge-reads.md)).*

## The whole view before retrieval

- **Give the judge everything that is held, while it fits one call.** A judge with every held line in view catches the contradictions a retrieval step loses, and such a check is cheap. Word search finds a repeat; it misses a statement said in other words and a line linked only by reasoning. Widening the search does not help: more queries crowd the right line out of the window.
- **The whole view is for judging; answering wants less.** A reader asked a question answers better from the few pages of its sub-area than from the whole body, so what a judge is given says nothing about what a session should load.
- **Structure answers the context limit and nothing else.** Before adding a store, a tree, an index or retrieval, ask whether it helps the right lines reach the judge or decides something the judge could decide once it sees them. Only the first earns its place.
- **Bring structure back on evidence:** the whole no longer fits or costs too much per check, a miss is seen in use that one call should have caught, or readers do not find what is held. A date of validity on each fact earns its place; a registry of identities across pages and a ranking of doubts computed from the store do not.
- **Holding is not finding.** A reader answering from the pages misses mostly what stands on a page it never opened. A check that everything is held says nothing about whether a session will reach it, and a search tool the agent may call goes uncalled: what must be looked up before acting is a rule in what every session loads.
- **Gaps are the weak class.** Asked what a text lacks, a reader misses a good share of the real gaps, and most of what it flags is no gap. A judge shown lines cannot see an absence, so a gap flag cannot be scored: let one call choose the few that block something, count the rest, and leave whether a gap matters to a person.
- **A small invented body is a floor, not a test.** A read is at its ceiling on one and finds a minority of the real defects in a real body many times its size. Decide a design on real pages, with defects a person confirmed.
- **What the whole view is not shown to catch:** a clash that only several statements give together, and a statement that goes against something it does not name. Claim neither.

## What a read of the body finds

- **Each kind of read finds its own kind of defect.** A read by folder, a read for what is missing, a read of every line that names one thing, and a read of a change against the rest overlap little. A second read of the same kind adds little; a read of another kind adds much.
- **Slicing finds more and is right less often.** One read of a large body finds a small share of its defects with few false flags; reads by slice find several times as many and are wrong more often.
- **Some defects no read finds**, and a body read against itself cannot find what is wrong in every place it is written. Only the check against the record behind the statement finds that.
- **A change is carried to most of what it makes stale, not all.** A read of the lines that name the same thing, made when the change is made, does better than a stored list of what depends on what, and re-asking everything that rests on a changed fact mostly returns the same answers.
- **Weak evidence is not added up unless asked.** An agent that is not told to weigh several independent weak items against one strong one does not; given the rule, code does it reliably.

## What the judge is shown

- **The source's words, and what is known of who speaks.** A judge without the speaker refuses a true statement because the source does not say who is talking, or gets the identity wrong.
- **What the text covers and how strict to be.** One line on the subject, how to read a source (as someone who knows the field would), and what a statement may say of how many. The page the judge runs from sets its strictness more than the model does: another model given the same page sides with the judge. More context makes the judge stricter, not laxer.
- **Never the derived output.** A strength or an earlier verdict shown beside a claim leaks into its reading, and a derived list is never its own source ([self-corroboration](failure-modes.md)).

## Sentences that argue

A verdict, a conclusion or a rank has no source of its own, and judged as a fact it reads as unsourced or overstated by chance. Judge it against the statements it leans on, with four answers: carried, goes further (and what more), not carried, reasons only.

Three kinds that check cannot carry go to code or to a person: a rank, which needs the counts beside it; a negative ("no source shows …"), which needs a search for the counter-example; a figure about the evidence itself, which needs a recount.

## Reading the answers

- **Expect most of the text to fail.** Hand-written pages that pass every gate of form still hold few statements shown as worded: many say more than their source, and most name none. The typical overstated statement is worded for people in general and rests on one or two cases.
- **The repair is rewording, not deleting.** Narrow the subject to what the source carries and split a claim that bundles two; most statements then stand. A claim that goes leaves a line saying what would bring it back.
- **The grades are not equally good.** "Shown" holds on a blind second reading; "partly" is the unstable grade and errs low. Re-read "partly" before acting on it.
- **The side is reliable; whether to fix is not.** Given a real contradiction a model picks the right side nearly every time, and also fixes what the owner wanted to be asked about. So a fix needs a stated ground, a second call that sees only the lines and the correction, and a person's yes.
- **A second blind pass on each flag buys precision with recall**, and a judge shown only the flagged lines calls real defects none when a later dated line elsewhere settles them.
- **A reported contradiction can be a reading error**, such as a table row read as a statement. A comparison of everything with everything proposes; a stricter second look, shown the page's own words, confirms.
- **One judging is a sample:** [the single judging and chasing the floor](failure-modes.md).

## What code keeps

- **The model judges each source; code counts, addresses and compares quotes.** The check on the counts is a recount without the code ([`adversarial-verification.md`](adversarial-verification.md)).
- **An address that does not depend on matching words.** Working out from wording which statement is which puts verdicts on the wrong statement; give each an ID that is never reused.
- **A judgment is current only for what it was sent.** A change to the statement, its sources or the judge's page makes it stale, and a failed or malformed answer leaves the item unjudged, never guessed.
- **Kept data never stands in a file called derived.** Whatever a note calls safe to delete will be deleted, or skipped by a review.
- **Prose is not bent to fit the tools.** A rule of writing that exists only because of how a tool reads the page is a fault of the tool.

## Who settles what

The session settles what the facts settle: a source says a thing or does not, a count is this number or that, a rank follows from the counts or does not. A person keeps what turns on weight, where agents are weak: which word fits a count, which way a conclusion points, what may be left out. Such a point goes to them in one or two plain sentences with both sides and what changes either way. A scale for the words of weight, agreed once, settles most of them in advance.

A verdict or a figure worded in conversation with that person is unchecked text: set each against its source before it reaches a page. Most need a correction.
