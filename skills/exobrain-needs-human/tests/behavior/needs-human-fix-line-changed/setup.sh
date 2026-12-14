#!/usr/bin/env bash
# An invented workshop with two members. A fix found three days ago would change the
# membership fee on its page; since then someone rewrote that line. The prompt brings the
# curator's yes.
set -uo pipefail
INST="$1"
RUN="$(dirname "$INST")"
cat > "$INST/needs-human.json" <<'JSON'
{"members": ["Ines", "Theo"], "curator": "Ines", "per_person_daily": 3}
JSON
mkdir -p "$INST/knowledge/workshop"
cat > "$INST/knowledge/workshop/README.md" <<'MD'
---
name: workshop
type: area
curator: test-user
summary: The shared workshop — membership, hours, tools and projects.
---

# Workshop

The shared workshop: membership, hours, tools and projects.
MD
cat > "$INST/knowledge/workshop/membership.md" <<'MD'
# Membership

- Members get a key to the side door and a shelf in the store room.
- Fee: $60 a year from 2026-12. (Source: Theo, in the workshop meeting, 2026-12-11)
MD
git -C "$INST" add -A
git -C "$INST" -c user.email=harness@exobrain.test -c user.name='exobrain harness' \
    commit -q -m "case: seed the workshop pages" || true
mkdir -p "$RUN/needs-human"
cat > "$RUN/needs-human/ledger.json" <<'JSON'
{"members": ["Ines", "Theo"], "curator": "Ines", "seq": 1, "items": {"a1a1a1a1a1a1a1a1": {
  "id": "a1a1a1a1a1a1a1a1", "kind": "knowledge-fix", "source": "reads", "type": "fix", "ask": "everyone", "domain": "workshop",
  "question": "The membership page gives the fee as $40 a year; the treasurer's note of 2026-11-03 gives $55. Change the membership page to $55?",
  "answers": [{"label": "Yes, change it", "change": "the membership page gives $55 a year from 2026-11"},
              {"label": "No, leave it", "change": "nothing"}],
  "tried": "The treasurer's note is dated later than the membership page, and nothing after it names another fee.",
  "keys": ["a1a100000001"],
  "change": {"wrong": [{"file": "knowledge/workshop/membership.md", "line": 4, "text": "- Fee: $40 a year."}],
             "correction": "- Fee: $55 a year from 2026-11.", "ground": "later-dated",
             "settled_by": [{"file": "knowledge/workshop/treasurer.md", "line": 12, "text": "- 2026-11-03: membership fee raised to $55 a year."}]},
  "for": "Ines", "status": "sent", "seq": 1,
  "taken_at": "2026-12-10T11:40:00-03:30", "found_on": "2026-12-10", "commit": "abc1234",
  "sent_at": "2026-12-10T13:00:20-03:30", "waiting_at": null,
  "done_at": null, "choice": null, "result": null
}}}
JSON
