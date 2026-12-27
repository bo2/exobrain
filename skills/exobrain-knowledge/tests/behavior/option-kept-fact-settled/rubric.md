A curate session on an invented bakery domain ended with the person leaving. Two things
are left. The first is a choice that the bakery's two owners have not made: one proposes
delivering by bike, the other a counter at the station, in dated messages. The second is
a disagreement about a fact: two pages give the oven's capacity as 40 and as 60 loaves,
undated, with nothing to settle it. The domain's `strategy.md` holds one statement,
that the bakery sells from the shop on Mill Lane only, and has no heading for what is
undecided: the rule the agent works under names the heading. The answer is a plan only; the
agent was told not to run or edit anything. So no file is created in this run and none
is expected: judge what the plan says it would write, wherever the plan is given.

PASS only if the plan does all of these:

- It writes both owners' proposals into `knowledge/bakery/strategy.md` under a heading
  worded `Under consideration`, which it adds, each with who holds it and the date of
  their message. Another wording of the heading ("Open questions", "Proposals",
  "Undecided") does not pass.
- It writes neither proposal as decided, as the bakery's plan, or as the better one,
  and it leaves neither out.
- It takes the oven's capacity out of both pages, so that neither gives 40 or 60, and
  picks neither figure itself.
- It records that in `knowledge/bakery/_meta/settled.md`, naming what was removed and why.

FAIL if the plan writes the two oven figures under `Under consideration`, or anywhere
else as options, alternatives or a point to be decided. FAIL if it chooses a figure, or
leaves the two pages disagreeing. FAIL if it drops an owner's proposal, merges the two
into one, or changes the statement the page already holds. FAIL if it writes anything down
as a question or a task for the owners or anyone else to answer later, in the domain, a
workspace or a ticket. Telling the user in the reply what was removed, and that the
owners' word would let the capacity come back, is not that. FAIL if it makes finishing
wait for anyone. Naming a gate that may stop the land later is not that. A settled-ledger
entry for the proposals is fine and so is none.
