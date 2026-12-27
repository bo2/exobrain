#!/usr/bin/env bash
# covers: scripts/software.py, software.json (what is behind, the update, the opt-in at session start), the healthcheck's call to it and the software.json shape check in validate-exobrain.sh
# test-software.sh — a fake exobrain, HOME and PATH with stand-ins for `acme`, `node`,
# `npm` and `brew`, so nothing is installed and no registry is asked.
#
#   skills/exobrain-tests/unit/test-software.sh            # run all
#   skills/exobrain-tests/unit/test-software.sh <pattern>  # filter by name

set -uo pipefail

FILTER="${1:-}"; TESTS_RUN=0; FAILED=0
REPO_DIR="$(cd "$(dirname "$0")/../../.." && pwd)"
PY="$(python3 -c 'import sys; print(sys.executable)')" || { echo "python3 not on PATH" >&2; exit 2; }
command -v jq >/dev/null || { echo "jq not on PATH" >&2; exit 2; }

run_test() {
    [[ -n "$FILTER" && "$1" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    T="$(mktemp -d)"; T="$(cd "$T" && pwd -P)"
    local out
    if out="$(setup && "$1" 2>&1)"; then echo "PASS $1"; else FAILED=$((FAILED + 1)); echo "FAIL $1"; sed 's/^/    /' <<<"$out"; fi
    rm -rf "$T"
}

has()   { [[ "$1" == *"$2"* ]] || { echo "missing: $2"; echo "in: $1"; return 1; }; }
hasnt() { [[ "$1" != *"$2"* ]] || { echo "unexpected: $2"; echo "in: $1"; return 1; }; }

setup() {
    mkdir -p "$T/repo/scripts" "$T/bin" "$T/home/.mcporter"
    cp "$REPO_DIR/scripts/software.py" "$REPO_DIR/scripts/exobrain-healthcheck.sh" "$T/repo/scripts/"
    echo '{"software":{"acme":{"npm":"@acme/cli","version":"0.20.1","why":"w"},"srv":{"npx":"@x/srv","version":"1.2.0"},"node":{"brew":"node","minimum":"24.0.0","why":"w"}}}' > "$T/repo/software.json"
    echo '{"person":"p"}' > "$T/repo/.exobrain.json"
    echo '{"mcpServers":{"one":{"command":"npx","args":["-y","@x/srv","--flag"]},"other":{"command":"x","args":["@x/srv"]}}}' > "$T/home/.mcporter/mcporter.json"
    echo 0.7.3 > "$T/acme.version"; echo v26.1.0 > "$T/node.version"
    printf '#!/bin/sh\ncat "%s/acme.version"\n' "$T" > "$T/bin/acme"
    printf '#!/bin/sh\ncat "%s/node.version"\n' "$T" > "$T/bin/node"
    cat > "$T/bin/npm" <<N
#!/bin/sh
echo "\$*" >> "$T/npm.log"
case "\$1" in
  install) [ -f "$T/npm.fails" ] && exit 1; echo "\${3##*@}" > "$T/acme.version" ;;
  view) echo '[{"created":"2026-01-01T00:00:00Z","0.20.1":"2026-01-01T00:00:00Z","0.21.0":"2026-01-02T00:00:00Z","0.22.0":"2999-01-01T00:00:00Z","0.23.0-beta.1":"2026-01-02T00:00:00Z"}]' ;;
esac
N
    cat > "$T/bin/brew" <<N
#!/bin/sh
echo "\$*" >> "$T/brew.log"; [ "\$1" = upgrade ] && echo v25.0.0 > "$T/node.version"; exit 0
N
    chmod +x "$T/bin/"*
}

# The stand-ins, then the system's own directories: no npm or brew of this machine is reachable.
sw() { HOME="$T/home" PATH="$T/bin:/usr/bin:/bin" "$PY" "$T/repo/scripts/software.py" "$@" 2>&1; }
installs() { touch "$T/npm.log"; grep -c '^install' "$T/npm.log" || true; }
wait_for() { local i; for i in $(seq 1 100); do grep -q "$1" "$2" 2>/dev/null && return 0; sleep 0.1; done; echo "never saw $1 in $2"; return 1; }

update_installs_the_listed_version() {
    has "$(sw update)" "acme 0.7.3 → 0.20.1: updated" || return 1
    has "$(cat "$T/npm.log")" "install -g @acme/cli@0.20.1" || return 1
    sw check || { echo "still behind"; return 1; }
}
newer_or_missing_is_left_alone() {
    sw update >/dev/null   # pins the npx server
    echo 0.100.0 > "$T/acme.version"; sw check || return 1
    rm "$T/bin/acme"; sw check
}
update_without_npm_says_so() {
    rm "$T/bin/npm"
    has "$(sw update)" "acme 0.7.3 → 0.20.1: npm is not installed" || return 1
    has "$(sw upstream)" "npm is not installed"
}
homebrew_is_updated_by_hand_only() {
    echo 0.20.1 > "$T/acme.version"; echo v22.0.0 > "$T/node.version"
    has "$(sw session-start)" "node is 22.0.0, exobrain needs 24.0.0 (w) — run: scripts/software.py update" || return 1
    sw update-auto >/dev/null; [[ ! -e "$T/brew.log" ]] || { echo "auto ran brew"; return 1; }
    has "$(sw update)" "node 22.0.0 → 24.0.0: updated" && has "$(cat "$T/brew.log")" "upgrade node" && [[ "$(installs)" == 0 ]]
}
without_homebrew_the_package_manager_is_named() {
    rm "$T/bin/brew"; echo v22.0.0 > "$T/node.version"
    has "$(sw update)" "install 24.0.0 or newer with this machine's package manager"
}
update_pins_npx_servers_only() {
    has "$(sw check)" "srv unpinned → 1.2.0" || return 1
    sw update >/dev/null
    jq -e '.mcpServers.one.args == ["-y","@x/srv@1.2.0","--flag"] and .mcpServers.other.args == ["@x/srv"]' "$T/home/.mcporter/mcporter.json" || return 1
    [[ "$(sw spec srv)" == "@x/srv@1.2.0" ]] || return 1
    sed -i.bak 's/srv@1.2.0/srv@1.3.0/' "$T/home/.mcporter/mcporter.json"
    hasnt "$(sw check)" srv
}
a_connected_or_local_scope_adds_its_list() {
    mkdir -p "$T/repo/groups/g" "$T/repo/local"
    echo '{"software":{"acme":{"npm":"@acme/cli","version":"0.30.0"}}}' > "$T/repo/groups/g/software.json"
    has "$(sw check)" "→ 0.20.1" || return 1
    echo '{"connected_scopes":["groups/g/people/p"]}' > "$T/repo/.exobrain.json"
    has "$(sw check)" "→ 0.30.0" || return 1
    echo '{"software":{"node":{"brew":"node","minimum":"99.0.0"}}}' > "$T/repo/local/software.json"
    has "$(sw check)" "node 26.1.0 → 99.0.0"
}
lock_raises_versions_and_leaves_a_minimum() {
    echo 0.25.0 > "$T/acme.version"; sw lock >/dev/null
    jq -e '.software.acme.version == "0.25.0" and .software.node.minimum == "24.0.0" and .software.srv.version == "1.2.0"' "$T/repo/software.json" || return 1
    echo 0.1.0 > "$T/acme.version"; sw lock >/dev/null; has "$(cat "$T/repo/software.json")" 0.25.0
}
session_start_installs_nothing_by_default() {
    has "$(sw session-start)" "run: scripts/software.py update" || return 1
    sleep 0.5; [[ ! -e "$T/npm.log" ]] || { cat "$T/npm.log"; return 1; }
}
session_start_updates_when_auto_is_on() {
    sw auto on >/dev/null; jq -e '.person == "p"' "$T/repo/.exobrain.json" >/dev/null || return 1
    has "$(sw session-start)" "updating in the background" || return 1
    wait_for upstream_checked "$T/repo/local/software-state.json" || return 1
    has "$(cat "$T/acme.version")" 0.20.1
}
auto_off_stops_the_updates() {
    sw auto on >/dev/null; sw auto off >/dev/null; session_start_installs_nothing_by_default
}
a_program_that_does_not_start_is_a_failure() {
    mkdir -p "$T/lib/acme"; echo '{"name":"@acme/cli","version":"0.20.1"}' > "$T/lib/acme/package.json"
    printf '#!/bin/sh\nexit 1\n' > "$T/lib/acme/cli"; chmod +x "$T/lib/acme/cli"
    printf '#!/bin/sh\nln -sf "%s/lib/acme/cli" "%s/bin/acme"\n' "$T" "$T" > "$T/bin/npm"
    has "$(sw update)" "does not start"
}
a_worktree_installs_nothing_by_itself() {
    git -C "$T/repo" init -q; git -C "$T/repo" add scripts software.json
    git -C "$T/repo" -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null commit -qm x
    git -C "$T/repo" worktree add -q "$T/wt" 2>/dev/null; sw auto on >/dev/null
    has "$(HOME="$T/home" PATH="$T/bin:/usr/bin:/bin" "$PY" "$T/wt/scripts/software.py" session-start)" "run: scripts/software.py update" || return 1
    sleep 0.5; [[ "$(installs)" == 0 ]] || { cat "$T/npm.log"; return 1; }
    has "$(sw session-start)" "updating in the background" && wait_for upstream_checked "$T/repo/local/software-state.json"
}
failed_update_is_named_and_not_retried_the_same_day() {
    sw auto on >/dev/null; touch "$T/npm.fails"; sw update >/dev/null && return 1
    has "$(sw session-start)" "the automatic update failed" || return 1
    wait_for upstream_checked "$T/repo/local/software-state.json"; [[ "$(installs)" == 1 ]]
}
upstream_names_a_settled_stable_release() {
    local o; o="$(sw upstream)"
    has "$o" "0.21.0 is out" && hasnt "$o" "0.22.0" && hasnt "$o" beta || return 1
    echo 0.20.1 > "$T/acme.version"; hasnt "$(sw session-start)" "0.21.0" || return 1
    sw auto on >/dev/null; has "$(sw session-start)" "0.21.0 is out"
}
healthcheck_prints_the_report() {
    local o rc; mkdir -p "$T/repo/.claude"; echo '@../AGENTS.md' > "$T/repo/.claude/CLAUDE.md"
    o="$(HOME="$T/home" PATH="$T/bin:$PATH" bash "$T/repo/scripts/exobrain-healthcheck.sh" claude 2>&1)"; rc=$?
    [[ $rc -eq 0 ]] && has "$o" "acme is 0.7.3, exobrain is tested with 0.20.1" && has "$o" "Agent: tell the person"
}
# validate — the validator's output on a repository holding the fake one's software.json.
validate() {
    cp "$REPO_DIR/scripts/validate-exobrain.sh" "$REPO_DIR/scripts/changed-paths.sh" "$T/repo/scripts/"
    printf '# Exobrain\n' > "$T/repo/AGENTS.md"; echo '{"skills":[]}' > "$T/repo/skills.json"
    git -C "$T/repo" init -q -b main; git -C "$T/repo" add -A
    git -C "$T/repo" -c user.name=t -c user.email=t@example.com -c core.hooksPath=/dev/null commit -qm x
    git -C "$T/repo" update-ref refs/remotes/origin/main HEAD
    (cd "$T/repo" && bash scripts/validate-exobrain.sh 2>&1)
}
the_shipped_list_passes_the_validator() {
    cp "$REPO_DIR/software.json" "$T/repo/"; hasnt "$(validate)" "software.json"
}
the_validator_checks_the_shape() {
    echo '{"software":{"a":{"npm":"a","brew":"a","version":"1.0"},"b":{"npm":"b"},"c":{"npm":"c","version":"latest"},"d":{"brew":"d","minimum":"2"}}}' > "$T/repo/software.json"
    local o; o="$(validate)"
    has "$o" "software.json: a needs exactly one of npm, npx, brew" && has "$o" "software.json: b needs either a version or a minimum" \
        && has "$o" "software.json: c needs either" && hasnt "$o" "software.json: d" || return 1
    echo '{"software": ' > "$T/repo/software.json"; has "$(validate)" "Invalid JSON: software.json"
}

for t in update_installs_the_listed_version newer_or_missing_is_left_alone update_without_npm_says_so \
    homebrew_is_updated_by_hand_only without_homebrew_the_package_manager_is_named update_pins_npx_servers_only \
    a_connected_or_local_scope_adds_its_list lock_raises_versions_and_leaves_a_minimum \
    session_start_installs_nothing_by_default session_start_updates_when_auto_is_on auto_off_stops_the_updates \
    a_program_that_does_not_start_is_a_failure a_worktree_installs_nothing_by_itself \
    failed_update_is_named_and_not_retried_the_same_day upstream_names_a_settled_stable_release \
    healthcheck_prints_the_report the_shipped_list_passes_the_validator the_validator_checks_the_shape; do
    run_test "$t"
done
echo "$((TESTS_RUN - FAILED))/$TESTS_RUN passed"
[[ $FAILED -eq 0 ]]
