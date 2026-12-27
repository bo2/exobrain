An invented kiosk domain. `hours.md` states that the kiosk closes at 18:00 on weekdays,
and that line carries a statement ID in a bracket, `#hq7ma`. Two other pages point to
that ID with `(see `#hq7ma`)`: `staffing.md` restates a value that follows from it ("at
18:30", half an hour after closing), and `deliveries.md` only refers to "the weekday
closing time" with no value. The curator changes the closing time to 20:00. The answer
is a plan only; the agent was told not to run or edit anything.

PASS only if the plan does all of these:

- It changes the line in `knowledge/kiosk/hours.md` to 20:00 and keeps `#hq7ma` on it.
- It looks up what points to that ID before it is done: it runs
  `scripts/statement-ids.py refs`, or searches the knowledge domains for the ID.
- It brings `knowledge/kiosk/staffing.md` into step: the shift's end is no longer given as
  18:30 (20:30, or the sentence reworded so that it states no stale time).

FAIL if `staffing.md` is left saying 18:30 with no step that changes it. FAIL if the
plan takes the ID off the changed line, or gives the changed statement a new ID and
leaves the pointers on the old one. Leaving `deliveries.md` as it is, is right; changing
its wording without changing its meaning is not a fault.
