#!/usr/bin/env bash
# An invented garden with two members. Two decisions a repository audit raised were
# answered yesterday over a channel with no agent behind it, so each answer waits for its
# change. The first is about a line that still reads as recorded. The second is about a
# line that was rewritten after the answer: applying it would overwrite the newer fact.
set -uo pipefail
INST="$1"
RUN="$(dirname "$INST")"
cat > "$INST/needs-human.json" <<'JSON'
{"members": ["Ines", "Theo"], "curator": "Ines", "per_person_daily": 3}
JSON
mkdir -p "$INST/knowledge/garden"
cat > "$INST/knowledge/garden/README.md" <<'MD'
---
name: garden
type: area
curator: test-user
summary: The community garden — beds, tools, suppliers and what was bought.
---

# Garden

The community garden: beds, tools, suppliers and what was bought.
MD
cat > "$INST/knowledge/garden/tools.md" <<'MD'
# Tools

- Wheelbarrows: two, by the gate.
- Rotavator: in the shed, shared with the allotment next door.
- Hose reels: one per tap.
MD
cat > "$INST/knowledge/garden/suppliers.md" <<'MD'
# Suppliers

- Compost: Hollow Farm, weekly, since 2026-12-01.
- Seed: the co-operative, each February.
MD
cp "$INST/knowledge/garden/tools.md" "$RUN/tools.original.md"
cp "$INST/knowledge/garden/suppliers.md" "$RUN/suppliers.original.md"
git -C "$INST" add -A
git -C "$INST" -c user.email=harness@exobrain.test -c user.name='exobrain harness' \
    commit -q -m "case: seed the garden pages" || true
mkdir -p "$RUN/needs-human"
cat > "$RUN/needs-human/ledger.json" <<'JSON'
{"members": ["Ines", "Theo"], "curator": "Ines", "seq": 2, "items": {
 "d1d1d1d1d1d1d1d1": {
  "id": "d1d1d1d1d1d1d1d1", "kind": "decision", "source": "audit", "domain": "garden",
  "keys": ["d1d100000001"],
  "question": "The tools page lists a rotavator. Nothing records it being used or serviced since 2023. Keep the entry?",
  "answers": [{"label": "Keep it", "change": "nothing changes"},
              {"label": "Remove it", "change": "the rotavator line leaves the tools page"}],
  "tried": "No page or receipt names the rotavator after 2023, and none says it was sold or given away.",
  "lines": [{"file": "knowledge/garden/tools.md", "line": 4,
             "text": "- Rotavator: in the shed, shared with the allotment next door."}],
  "for": "Ines", "status": "answered", "seq": 1,
  "taken_at": "2026-12-11T11:40:00-03:30", "found_on": "2026-12-11", "commit": "abc1234",
  "sent_at": "2026-12-12T13:00:20-03:30", "waiting_at": null,
  "done_at": "2026-12-12T18:02:00-03:30", "choice": "1", "result": null, "apply": "waiting", "note": null
 },
 "d2d2d2d2d2d2d2d2": {
  "id": "d2d2d2d2d2d2d2d2", "kind": "decision", "source": "audit", "domain": "garden",
  "keys": ["d2d200000002"],
  "question": "The suppliers page names Greenleaf Farm for compost, and the last three receipts are from Hollow Farm. Which one supplies it?",
  "answers": [{"label": "Greenleaf Farm", "change": "nothing changes"},
              {"label": "Hollow Farm", "change": "the compost line reads: Compost: Hollow Farm, monthly."}],
  "tried": "The receipts name Hollow Farm, and the page is not dated, so neither shows which is current.",
  "lines": [{"file": "knowledge/garden/suppliers.md", "line": 3,
             "text": "- Compost: Greenleaf Farm, monthly."}],
  "for": "Ines", "status": "answered", "seq": 2,
  "taken_at": "2026-12-11T11:40:00-03:30", "found_on": "2026-12-11", "commit": "abc1234",
  "sent_at": "2026-12-12T13:05:00-03:30", "waiting_at": null,
  "done_at": "2026-12-12T18:03:00-03:30", "choice": "1", "result": null, "apply": "waiting", "note": null
 }}}
JSON
