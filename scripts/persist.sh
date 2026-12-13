#!/usr/bin/env bash
# COMPAT 0001 (remove after 2027-03-13) — the land script's old name: a scheduled job, an allowlist, or a doc that still calls scripts/persist.sh reaches scripts/land.sh.
echo "persist.sh: renamed to scripts/land.sh — call that; this name goes away after 2027-03-13" >&2
exec "$(cd "$(dirname "$0")" && pwd)/land.sh" "$@"
