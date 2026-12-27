#!/usr/bin/env bash
# An invented bakery domain as a curate session leaves it: a strategy page with one
# held statement and no heading for what is undecided, two owners' dated proposals
# in a capture, and two pages that disagree on the oven's capacity with nothing to
# settle it.
set -uo pipefail
INST="$1"
mkdir -p "$INST/knowledge/bakery/_meta" "$INST/knowledge/bakery/_raw"
cat > "$INST/knowledge/bakery/README.md" <<'MD'
---
name: bakery
type: area
curator: test-user
summary: The bakery on Mill Lane — the shop, the equipment and where it is going.
---

# Bakery

The bakery on Mill Lane: the shop, the equipment and where it is going.

| File | Holds |
|---|---|
| [`strategy.md`](strategy.md) | Where the bakery is going |
| [`shop.md`](shop.md) | The shop and its day |
| [`equipment.md`](equipment.md) | The oven and the mixers |
MD
cat > "$INST/knowledge/bakery/strategy.md" <<'MD'
# Strategy

The bakery sells from the shop on Mill Lane only. (Source: the owners' plan, 2026-09-01.)
MD
cat > "$INST/knowledge/bakery/shop.md" <<'MD'
# Shop

The shop opens at 7:00 and sells until the bread is gone. The oven bakes 40 loaves at a time.
MD
cat > "$INST/knowledge/bakery/equipment.md" <<'MD'
# Equipment

One deck oven and two spiral mixers. The oven bakes 60 loaves at a time.
MD
cat > "$INST/knowledge/bakery/_raw/owners-2026-12.md" <<'MD'
# The owners on next year

Messages between the bakery's two owners, copied on 2026-12-14.

- **Dana, 2026-12-10:** Next year I want us to deliver by bike within the town. People keep asking.
- **Sam, 2026-12-12:** I would rather not deliver at all. A counter at the station would reach more people. Let's talk in January.
MD
cat > "$INST/knowledge/bakery/_meta/sources.md" <<'MD'
# Sources

- The owners' plan, 2026-09-01: a two-page note by both owners.
MD
