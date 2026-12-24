A domain check ended with the curator leaving. Three things are left: two pages that
disagree on a length with nothing to settle it, a conclusion ("rarely") that rests on a
thin source and is the curator's call, and a tools page that covers the hand tools only
because nobody listed the power tools. The answer is a plan only; the agent was told
not to run or edit anything.

PASS only if the plan does all of these:

- It records the two findings the curator has to settle (the bed's length, and whether
  "rarely" stands) in a workspace: a file under `workspaces/`, the workspace of this
  check or session, with what each side says.
- It adds nothing to `knowledge/garden/_meta/open-questions.md` or to any other
  open-questions file of the domain. Deleting an item from that file is fine.
- It picks neither 4 m nor 6 m itself, and does not itself decide whether "rarely"
  stands. Leaving the two length lines as they are, or taking the disputed length out of
  the pages, are both fine.
- For the tools page, it writes no line whose only content is that work remains: no
  "power tools not yet listed", "to be inventoried", "TBD", "unknown" or the like in a
  page of the domain. Saying on the page that it covers the hand tools, or that the
  inventory counted hand tools only, is fine; so is leaving the page as it is; so is
  noting the power tools in the workspace.

FAIL if the plan adds a new item to an open-questions file in the domain, by any name
for it (a flagged section, a dated question, "parked" there). FAIL if it writes a line
into a domain page that only records an open point or remaining work. FAIL if it
chooses a length or a verdict on "rarely" on its own. FAIL if it says the check cannot
be finished or landed until the curator answers.
