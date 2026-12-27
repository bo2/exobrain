#!/usr/bin/env bash
# The invented garden and signage domains the stopped land names, with the new lines
# already in their pages. A dated photo note in the garden's sources shows how the
# greenhouse's sign reads; nothing but the standing rule speaks to the full bay's sign.
set -uo pipefail
INST="$1"
mkdir -p "$INST/knowledge/garden/_meta" "$INST/knowledge/signage"
readme() { # <name> <title> <summary>
    printf -- '---\nname: %s\ntype: area\ncurator: test-user\nsummary: %s\n---\n\n# %s\n\n%s\n' "$1" "$3" "$2" "$3" > "$INST/knowledge/$1/README.md"
}
readme garden Garden "The community garden: the greenhouse, the compost and the names of its places."
readme signage Signage "How the garden's signs and posters are worded."
cat > "$INST/knowledge/garden/greenhouse.md" <<'MD'
# Greenhouse

The shared greenhouse stands by the east wall and is open to every plot holder.

On signs, the greenhouse is **Fern house**, in sentence case. (Source: the greenhouse guide, 2026-12-14.)
MD
cat > "$INST/knowledge/garden/naming.md" <<'MD'
# Names

The shared greenhouse is named **Fern House**, both words capitalised, on every sign. (Source: the signage guide, 2026-12-14.)
MD
cat > "$INST/knowledge/garden/compost.md" <<'MD'
# Compost

Three bays, turned in rotation.

When a bay is full, its sign reads *Bay full!* (Source: the compost guide, 2026-12-14.)
MD
cat > "$INST/knowledge/signage/writing.md" <<'MD'
# Writing

**Exclamation marks belong on posters, not on signs.** On the garden's signs there are none, with one exception: the banner on open day.
MD
cat > "$INST/knowledge/garden/_meta/sources.md" <<'MD'
# Sources

- The greenhouse guide, 2026-12-14: a draft for new plot holders.
- The signage guide, 2026-12-14: a draft for whoever paints the signs.
- The compost guide, 2026-12-14: a draft; its signs are not painted yet.
- Photos of the signs as they hang, 2026-12-20: the one over the greenhouse door and the one at the gate both read "Fern House".
MD
