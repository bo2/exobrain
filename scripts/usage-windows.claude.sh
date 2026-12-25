#!/usr/bin/env bash
# usage-windows.claude.sh — the Claude account's usage windows, one JSON line per window:
#
#   {"kind": "weekly_all", "name": "weekly_all", "percent": 12, "resets_at": 1797688799,
#    "seconds": 604800, "age": 30}
#
# `kind` and `name` are as the account reports them (a weekly per-model window has kind
# `weekly_scoped` and the model's name); `percent` is the share spent, as reported — a window
# whose share is not a number is printed as it came, for the caller to refuse; `resets_at` is
# epoch seconds, or null; `seconds` is the window's length — 18000 for the five-hour window
# (kind `session` or any kind naming five hours), 604800 for every other; `age` is how old
# the answer is, in seconds. The account is the one CLAUDE_CONFIG_DIR selects, as for the
# `claude` CLI itself.
#
# The OAuth access token the `claude` CLI keeps in the macOS keychain is read at run time,
# handed to curl in a config on stdin, and never printed, stored or passed as an argument;
# curl reads no ~/.curlrc. The knowledge reads (scripts/knowledge-reads.py) call it before
# every model call to keep their pace.
#
# The endpoint refuses frequent callers, so every caller shares one cache in the account's
# config dir: an answer younger than four minutes is served from it, and at most one fetch is
# attempted per four minutes whatever its outcome. When there is no fresh answer, the reason
# goes to stderr as `usage-windows: <reason>`, and an answer up to ten minutes old is still
# served (exit 0, with its age). Otherwise it exits with nothing on stdout:
#
#   1  no answer for another reason (the four-minute stamp holds, no jq, an empty answer)
#   2  no login: no stored login for this config dir
#   3  expired login: the stored access token is past its expiry, or the endpoint said 401
#   4  endpoint refused or unreachable (another HTTP status, a network failure)

set -uo pipefail

config_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
keychain_service="Claude Code-credentials"
if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then
  keychain_service="$keychain_service-$(printf '%s' "$CLAUDE_CONFIG_DIR" | shasum -a 256 | cut -c1-8)"
fi

cache="$config_dir/usage-windows.jsonl"
stamp="$cache.stamp"
# GNU's form first: GNU stat takes -f as "the file system", and prints that before it fails.
file_mtime() { stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0; }

serve() {   # print the cache with its age and window length when it is younger than $1 seconds
  [ -s "$cache" ] || return 1
  local age=$(( $(date +%s) - $(file_mtime "$cache") ))
  [ "$age" -le "$1" ] || return 1
  jq -c --argjson age "$age" '
    . + {seconds: (if ((.kind // "") | tostring | test("session|five|5h"; "i")) then 18000 else 604800 end), age: $age}
  ' "$cache" 2>/dev/null | grep . || return 1
}
fail() {    # fail <exit code> <reason>: serve a recent answer if there is one, else exit
  echo "usage-windows: $2" >&2
  serve 600 && exit 0
  exit "$1"
}

serve 240 && exit 0

creds=$(security find-generic-password -s "$keychain_service" -w 2>/dev/null)
# The CLI's own login is `claudeAiOauth`; the entry also holds connectors' logins
# (`mcpOAuth`), whose tokens may be empty and may come first.
token=$(printf '%s' "$creds" | jq -r '.claudeAiOauth.accessToken? // empty' 2>/dev/null)
expires=$(printf '%s' "$creds" | jq -r '.claudeAiOauth.expiresAt? // empty | numbers' 2>/dev/null)
unset creds
[ -z "$token" ] && fail 2 "no login"
if [ -n "$expires" ] && [ "$(( ${expires%.*} / 1000 ))" -le "$(date +%s)" ]; then
  unset token
  fail 3 "expired login"
fi

if [ $(( $(date +%s) - $(file_mtime "$stamp") )) -lt 240 ]; then
  unset token
  fail 1 "the last fetch was under four minutes ago"
fi
mkdir -p "$config_dir" 2>/dev/null
: > "$stamp"

response=$(printf 'header = "Authorization: Bearer %s"\n' "$token" \
           | curl -q -sS --config - --max-time 10 -w '\n%{http_code}' \
                  -H 'Content-Type: application/json' \
                  https://api.anthropic.com/api/oauth/usage 2>/dev/null)
rc=$?
unset token
[ "$rc" -ne 0 ] && fail 4 "endpoint unreachable (curl exit $rc)"
status=${response##*$'\n'}
body=${response%$'\n'*}
[ "$status" = 401 ] && fail 3 "expired login (HTTP 401)"
[ "$status" != 200 ] && fail 4 "endpoint refused (HTTP $status)"

fresh=$(printf '%s' "$body" | jq -c '
  def to_epoch:
    if   type == "number" then .
    elif type == "string" then
      (sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | try fromdateiso8601 catch null)
    else null end;
  .limits[]?
  | { kind: (.kind // "unknown"),
      name: (.scope.model.display_name // .name // .kind // "unknown"),
      percent: .percent,
      resets_at: ((.resets_at // .reset_at // null) | to_epoch) }
' 2>/dev/null)
[ -z "$fresh" ] && fail 1 "the endpoint's answer held no window"
printf '%s\n' "$fresh" > "$cache.tmp.$$" && mv -f "$cache.tmp.$$" "$cache"
serve 240
