#!/usr/bin/env bash
# models.sh — the one reading of models.json: which model each agent's behavior runs
# and A/B runs use.
#
#   scripts/models.sh production <agent>   # the model deployed agents run
#   scripts/models.sh fast <agent>         # the smaller model for iterating; the
#                                          # production model when none is declared
#   scripts/models.sh judge <agent>        # the model that judges behavior cases; the
#                                          # production model when none is declared
#
# <agent> is claude or codex. Prints the model, or nothing when models.json is absent or
# does not declare the agent — the caller decides what an undeclared model means.
# Exit: 0 | 2 usage.

set -uo pipefail

FILE="$(cd "$(dirname "$0")/.." && pwd)/models.json"

declared() {   # declared <agent> <field>
    [[ -f "$FILE" ]] && command -v jq >/dev/null 2>&1 || return 0
    jq -r --arg a "$1" --arg f "$2" '.[$a][$f]? // empty | strings' "$FILE" 2>/dev/null
}

usage() { echo "usage: models.sh production|fast|judge <agent>" >&2; exit 2; }

[[ $# -eq 2 && -n "$2" ]] || usage
case "$1" in
    production) declared "$2" production ;;
    fast)       m="$(declared "$2" fast)"; [[ -n "$m" ]] || m="$(declared "$2" production)"
                [[ -z "$m" ]] || echo "$m" ;;
    judge)      m="$(declared "$2" judge)"; [[ -n "$m" ]] || m="$(declared "$2" production)"
                [[ -z "$m" ]] || echo "$m" ;;
    *)          usage ;;
esac
exit 0
