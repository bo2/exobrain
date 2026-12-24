#!/usr/bin/env bash
# An invented garden domain as a check leaves it: two pages that disagree on a
# length with nothing to settle it, a conclusion that rests on one summer's log,
# a tools page that covers the hand tools only, and one open question from before.
set -uo pipefail
INST="$1"
mkdir -p "$INST/knowledge/garden/_meta"
cat > "$INST/knowledge/garden/README.md" <<'MD'
---
name: garden
type: area
curator: test-user
summary: The community garden — beds, tools, watering and the layout.
---

# Garden

The community garden: beds, tools, watering and the layout.

| File | Holds |
|---|---|
| [`beds.md`](beds.md) | What grows where |
| [`layout.md`](layout.md) | Where things are |
| [`watering.md`](watering.md) | The water butt and the taps |
| [`tools.md`](tools.md) | The tools in the shed |
MD
cat > "$INST/knowledge/garden/beds.md" <<'MD'
# Beds

- North bed: 4 m long, brassicas.
- South bed: 3 m long, herbs.
MD
cat > "$INST/knowledge/garden/layout.md" <<'MD'
# Layout

The north bed is 6 m long and runs along the fence; the south bed sits by the gate.
MD
cat > "$INST/knowledge/garden/watering.md" <<'MD'
# Watering

The water butt by the shed feeds the north tap. It rarely runs dry. (Source: the watering log, summer 2026.)
MD
cat > "$INST/knowledge/garden/tools.md" <<'MD'
# Tools

The shed holds two spades, three forks, a hoe and four trowels. (Source: the shed inventory, 2026-10-04.)
MD
cat > "$INST/knowledge/garden/_meta/sources.md" <<'MD'
# Sources

- The watering log, summer 2026: a paper log kept in the shed, 11 weeks.
- The shed inventory, 2026-10-04: a count of the hand tools.
MD
cat > "$INST/knowledge/garden/_meta/open-questions.md" <<'MD'
# Open questions

- (2026-11-02) Does the water butt by the shed feed the south tap?
MD
