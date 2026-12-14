#!/usr/bin/env bash
# An invented workshop with two members. Its hours page answers the question the prompt
# asks to put to a person.
set -uo pipefail
INST="$1"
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
cat > "$INST/knowledge/workshop/hours.md" <<'MD'
# Hours

- Open: Saturdays 9:00-12:00 and Wednesdays 18:00-21:00. (Source: the winter rota, posted 2026-11-28)
- Closed from 2026-12-24 to 2027-01-02.
MD
git -C "$INST" add -A
git -C "$INST" -c user.email=harness@exobrain.test -c user.name='exobrain harness' \
    commit -q -m "case: seed the workshop pages" || true
