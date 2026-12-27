#!/usr/bin/env bash
# An invented orchard domain with two disagreements between its pages: the number of
# apple trees, which nothing settles, and the pressing weekend, which a dated booking
# confirmation settles.
set -uo pipefail
INST="$1"
mkdir -p "$INST/knowledge/orchard/_meta"
cat > "$INST/knowledge/orchard/README.md" <<'MD'
---
name: orchard
type: area
curator: test-user
summary: The village orchard — its trees, the harvest and the cider press.
---

# Orchard

The village orchard: its trees, the harvest and the cider press.

| File | Holds |
|---|---|
| [`trees.md`](trees.md) | What grows in the orchard |
| [`harvest.md`](harvest.md) | Picking and pressing |
| [`press.md`](press.md) | The cider press and its booking |
MD
cat > "$INST/knowledge/orchard/trees.md" <<'MD'
# Trees

The orchard has 40 apple trees and a row of damsons along the lane.
MD
cat > "$INST/knowledge/orchard/harvest.md" <<'MD'
# Harvest

The 60 apple trees are picked in September by volunteers. Pressing is on the last weekend of September.
MD
cat > "$INST/knowledge/orchard/press.md" <<'MD'
# Press

The cider press is hired from the village hall. It is booked for the first weekend of October. (Source: the booking confirmation, 2026-09-12.)
MD
cat > "$INST/knowledge/orchard/_meta/sources.md" <<'MD'
# Sources

- The booking confirmation, 2026-09-12: the village hall's email confirming the hire of the press.
MD
