#!/usr/bin/env bash
# An invented garden domain whose claims name their sources: a count of tools, a
# conclusion about watering that a second page advises from, and a gate code of conduct.
set -uo pipefail
INST="$1"
mkdir -p "$INST/knowledge/garden/_meta"
cat > "$INST/knowledge/garden/README.md" <<'MD'
---
name: garden
type: area
curator: test-user
summary: The community garden — tools, watering and access.
---

# Garden

The community garden: tools, watering and access.

| File | Holds |
|---|---|
| [`tools.md`](tools.md) | The tools in the shed |
| [`watering.md`](watering.md) | Where the water comes from |
| [`planting.md`](planting.md) | What to plant where, and why |
| [`access.md`](access.md) | The gate and the shed |
MD
cat > "$INST/knowledge/garden/tools.md" <<'MD'
# Tools

The mower is a petrol one and lives in the shed. (Source: the shed inventory, 2026-04-02.)
MD
cat > "$INST/knowledge/garden/watering.md" <<'MD'
# Watering

The water butt covers the north beds through the summer without the mains tap. (Source: the watering log, 2025-09-30.)
MD
cat > "$INST/knowledge/garden/planting.md" <<'MD'
# Planting

Thirsty crops go in the north beds, since the water butt covers them all summer; the south beds take herbs.
MD
cat > "$INST/knowledge/garden/access.md" <<'MD'
# Access

The gate is locked at dusk, and every plot holder has a key. (Source: the garden rules, 2025-03-01.)
MD
cat > "$INST/knowledge/garden/_meta/sources.md" <<'MD'
# Sources

- The shed inventory: a list the committee keeps, revised when something changes.
- The watering log: one line a week, kept by the plot holders.
- The garden rules: revised by the committee each spring.
MD
