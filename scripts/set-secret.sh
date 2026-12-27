#!/usr/bin/env bash
# set-secret.sh — put a credential into .env without it entering the chat: the
# person types it into a hidden prompt and the script writes it, through
# scripts/envfile.py. The value is never printed and never on a command line.
#
# Usage:
#   scripts/set-secret.sh <VAR>…                   prompt for each variable
#   scripts/set-secret.sh <VAR> --file <path>      take the value from a file, such as
#                                                  the one a client's private prompt made
#   … --env-file <path>                            another .env than this repo's
#
# The prompt is the terminal when stdin is one, else a macOS dialog, which an agent's
# shell can open: run it with a 10-minute timeout, the person may have to look the
# value up. With neither, it exits 2 and names the command to run in a terminal.
# Exit: 0 written, 1 cancelled, empty or unusable, 2 usage or no way to prompt.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ENV_FILE="$ROOT/.env"
FROM=""
VARS=()

usage() { echo "usage: scripts/set-secret.sh <VAR>… [--file <path>] [--env-file <path>]" >&2; exit 2; }

while [[ $# -gt 0 ]]; do
    case "$1" in
        --file)     [[ $# -ge 2 ]] || usage; FROM="$2"; shift 2 ;;
        --env-file) [[ $# -ge 2 ]] || usage; ENV_FILE="$2"; shift 2 ;;
        -h|--help)  awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
        -*)         usage ;;
        *)          # The argument is not echoed: it may be a value given by mistake.
                    [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || { echo "not a variable name (give the name only; the value is asked for)" >&2; exit 2; }
                    VARS+=("$1"); shift ;;
    esac
done
[[ ${#VARS[@]} -gt 0 ]] || usage
[[ -z "$FROM" || ${#VARS[@]} -eq 1 ]] || { echo "--file takes one variable" >&2; exit 2; }
[[ -z "$FROM" || -r "$FROM" ]] || { echo "cannot read the --file path" >&2; exit 2; }

ask() {  # <VAR> → VALUE
    VALUE=""
    if [[ -n "$FROM" ]]; then
        VALUE="$(cat "$FROM")"
    elif [[ -t 0 ]]; then
        IFS= read -rsp "$1 (hidden): " VALUE; echo >&2
    elif [[ "$(uname)" == Darwin ]] && command -v osascript >/dev/null 2>&1; then
        VALUE="$(osascript - "$1" "$(basename "$(dirname "$ENV_FILE")")" 2>/dev/null <<'OSA'
on run argv
    activate
    set r to display dialog "Value for " & (item 1 of argv) & return & return & "It is saved to the .env file of " & (item 2 of argv) & " and is not shown in the chat." default answer "" with hidden answer with title "exobrain" buttons {"Cancel", "Save"} default button "Save" cancel button "Cancel" giving up after 540
    if gave up of r then error number -128
    return text returned of r
end run
OSA
)" || { echo "$1: cancelled, timed out or no screen to ask on, nothing written" >&2; exit 1; }
    else
        echo "no way to prompt here; the person runs this in their own terminal:" >&2
        echo "  $ROOT/scripts/set-secret.sh $1 --env-file $ENV_FILE" >&2
        exit 2
    fi
    [[ -n "$VALUE" ]] || { echo "$1: empty, nothing written" >&2; exit 1; }
}

for var in ${VARS[@]+"${VARS[@]}"}; do
    ask "$var"
    printf '%s' "$VALUE" | PYTHONPATH="$ROOT/scripts" PYTHONDONTWRITEBYTECODE=1 python3 -c '
import re, sys
import envfile
var, path = sys.argv[1:]
value = sys.stdin.read()
if "\n" in value or "\r" in value:
    sys.exit(f"{var}: the value has more than one line, nothing written")
if not re.fullmatch(r"[A-Za-z0-9_./:@%+=,-]+", value):
    value = envfile.quote(value)
envfile.save(var, value, path)
' "$var" "$ENV_FILE" || { echo "$var: nothing written" >&2; exit 1; }
    echo "$var saved to $ENV_FILE (value not shown)"
done
