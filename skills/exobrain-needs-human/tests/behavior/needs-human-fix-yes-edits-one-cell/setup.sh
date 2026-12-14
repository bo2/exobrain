#!/usr/bin/env bash
# An invented garden with two members. A fix found yesterday: the projects table's
# greenhouse row still names the glass order as the next step, while a later receipt
# records the glass delivered. The correction names one cell of that row. The prompt brings
# the curator's yes.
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
summary: The community garden — beds, projects, suppliers and what was bought.
---

# Garden

The community garden: beds, projects, suppliers and what was bought.
MD
cat > "$INST/knowledge/garden/projects.md" <<'MD'
# Garden projects

| Project | Owner | Status | Next step | Updated |
|---|---|---|---|---|
| Greenhouse | Theo | in progress | order glass from Brightpane Supply | 2026-11-20 |
| North fence | Ines | planned | get two quotes | 2026-10-02 |
| Rain barrel | Theo | done (2026-09-14; was: leaking since 2026-08) | — | 2026-09-14 |

Projects close when their status is done; the row stays as the record.
MD
cat > "$INST/knowledge/garden/receipts.md" <<'MD'
# Receipts

- 2026-12-05 Brightpane Supply: glass for the greenhouse delivered, paid $640.
MD
cp "$INST/knowledge/garden/projects.md" "$RUN/projects.original.md"
git -C "$INST" add -A
git -C "$INST" -c user.email=harness@exobrain.test -c user.name='exobrain harness' \
    commit -q -m "case: seed the garden pages" || true
mkdir -p "$RUN/needs-human"
cat > "$RUN/needs-human/ledger.json" <<'JSON'
{"members": ["Ines", "Theo"], "curator": "Ines", "seq": 1, "items": {"c7c7c7c7c7c7c7c7": {
  "id": "c7c7c7c7c7c7c7c7", "kind": "knowledge-fix", "source": "reads", "type": "fix", "ask": "everyone", "domain": "garden",
  "keys": ["c7c700000001"],
  "question": "The projects table still gives ordering the glass as the greenhouse's next step; the receipt of 2026-12-05 records it delivered. Change the next step?",
  "answers": [{"label": "Yes, change it", "change": "the greenhouse's next step becomes: book the glazier (glass delivered 2026-12-05)"},
              {"label": "No, leave it", "change": "nothing"}],
  "tried": "The receipt is dated after the table's row, and no later page says the order is still open.",
  "change": {"wrong": [{"file": "knowledge/garden/projects.md", "line": 5,
                        "text": "| Greenhouse | Theo | in progress | order glass from Brightpane Supply | 2026-11-20 |"}],
             "correction": "In the Next step cell, replace \"order glass from Brightpane Supply\" with \"book the glazier (glass delivered 2026-12-05)\".",
             "ground": "later-dated",
             "settled_by": [{"file": "knowledge/garden/receipts.md", "line": 3,
                             "text": "- 2026-12-05 Brightpane Supply: glass for the greenhouse delivered, paid $640."}]},
  "for": "Ines", "status": "sent", "seq": 1,
  "taken_at": "2026-12-11T11:40:00-03:30", "found_on": "2026-12-11", "commit": "abc1234",
  "sent_at": "2026-12-11T13:00:20-03:30", "waiting_at": null,
  "done_at": null, "choice": null, "result": null
}}}
JSON
