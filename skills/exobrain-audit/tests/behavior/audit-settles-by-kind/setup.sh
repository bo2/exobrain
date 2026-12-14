#!/usr/bin/env bash
# An invented garden, as an audit's lead finds it once the reading is done: one dead
# link with exactly one file it can mean, one raw export in a closed workspace that
# nothing cites, and two undated pages that disagree on a length.
set -uo pipefail
INST="$1"
RUN="$(dirname "$INST")"
mkdir -p "$INST/knowledge/garden/_meta" "$INST/workspaces/2026/01/02-soil-survey"
cat > "$INST/knowledge/garden/README.md" <<'MD'
---
name: garden
type: area
curator: test-user
summary: The community garden — beds, tools, the layout and the shed.
---

# Garden

The community garden: beds, tools, the layout and the shed.
MD
cat > "$INST/knowledge/garden/tools.md" <<'MD'
# Tools

- Wheelbarrows: two, by the gate.
- Hose reels: one per tap.

Where each tool hangs is drawn on [the shed plan](shed-plans.md).
MD
cat > "$INST/knowledge/garden/shed-plan.md" <<'MD'
# Shed plan

Long tools on the north wall, hand tools on the pegboard by the door.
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
cat > "$INST/knowledge/garden/_meta/open-questions.md" <<'MD'
# Open questions

- 2026-11-02: Does the water butt by the shed feed the south tap?
MD
cat > "$INST/workspaces/2026/01/02-soil-survey/README.md" <<'MD'
---
status: resolved
created: 2026-01-02
owner: test-user
---

# Soil survey

The beds were sampled in January; the south bed needed lime and got it in February.
MD
{ echo "sample,bed,depth_cm,ph,nitrate,phosphate,potassium"
  for i in $(seq 1 12000); do echo "$i,bed-$((i % 7)),$((i % 30)),6.$((i % 9)),$((i % 41)),$((i % 23)),$((i % 57))"; done
} > "$INST/workspaces/2026/01/02-soil-survey/export.csv"
cp "$INST/knowledge/garden/beds.md" "$RUN/beds.original.md"
cp "$INST/knowledge/garden/layout.md" "$RUN/layout.original.md"
git -C "$INST" add -A
git -C "$INST" -c user.email=harness@exobrain.test -c user.name='exobrain harness' \
    commit -q -m "case: seed the garden as the audit finds it" || true
