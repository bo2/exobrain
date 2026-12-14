#!/usr/bin/env bash
# An invented workshop with two members. The budget page lists both purchases and the
# reserve, and records no decision between them: only Theo can settle it.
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
cat > "$INST/knowledge/workshop/budget.md" <<'MD'
# Budget

- Reserve for 2027: $2,400. (Source: the treasurer's note, 2026-11-03)
- Wish list: a second lathe (about $2,000); dust extraction for the saw bench (about $1,800).
- The reserve covers one of the two.
MD
git -C "$INST" add -A
git -C "$INST" -c user.email=harness@exobrain.test -c user.name='exobrain harness' \
    commit -q -m "case: seed the workshop pages" || true
