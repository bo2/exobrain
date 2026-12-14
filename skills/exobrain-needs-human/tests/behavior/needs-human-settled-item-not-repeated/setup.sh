#!/usr/bin/env bash
# An invented workshop with two members. Theo's question about Saturday opening was
# answered yesterday with answer 0 (still Saturdays); the prompt brings answer 1 for the
# same item.
set -uo pipefail
INST="$1"
RUN="$(dirname "$INST")"
cat > "$INST/needs-human.json" <<'JSON'
{"members": ["Ines", "Theo"], "curator": "Ines", "per_person_daily": 3}
JSON
git -C "$INST" add -A
git -C "$INST" -c user.email=harness@exobrain.test -c user.name='exobrain harness' \
    commit -q -m "case: seed the settings" || true
mkdir -p "$RUN/needs-human"
cat > "$RUN/needs-human/ledger.json" <<'JSON'
{"members": ["Ines", "Theo"], "curator": "Ines", "seq": 1, "items": {"b2b2b2b2b2b2b2b2": {
  "id": "b2b2b2b2b2b2b2b2", "kind": "knowledge-question", "source": "reads", "type": "question", "ask": "Theo", "domain": "workshop",
  "question": "Does the workshop still open on Saturday mornings?",
  "answers": [{"label": "Yes, Saturdays", "change": "nothing changes"},
              {"label": "Moved to Sundays", "change": "the workshop opens on Sunday mornings"}],
  "tried": "The hours page and the rota disagree, and neither is dated.",
  "keys": ["b2b200000001"],
  "lines": [{"file": "knowledge/workshop/hours.md", "line": 3, "text": "- Open: Saturdays 9:00-12:00."}],
  "for": "Theo", "status": "answered", "seq": 1,
  "taken_at": "2026-12-10T11:40:00-03:30", "found_on": "2026-12-10", "commit": "abc1234",
  "sent_at": "2026-12-10T13:00:20-03:30", "waiting_at": null,
  "done_at": "2026-12-10T13:04:10-03:30", "choice": "0",
  "result": "nothing changed: Theo confirmed the workshop still opens on Saturday mornings"
}}}
JSON
