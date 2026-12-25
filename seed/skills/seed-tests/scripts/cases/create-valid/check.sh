#!/usr/bin/env bash
# create-valid — asserts create-instance produced a well-formed instance.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"

( cd "$INST" && scripts/validate-exobrain.sh --quiet ) || fail "validate-exobrain.sh failed"

# Framework files: the seed's own tree, from the cache the instance was built from, is the
# list, so a file added there and forgotten in create-instance fails here.
SEED="$INST/src/exobrain-seed"
[[ -d "$SEED/.git" ]] || fail "no seed cache at src/exobrain-seed to compare with"
[[ -e "$INST/.exobrain.json" ]] || fail "missing .exobrain.json"
while IFS= read -r f; do
    case "$f" in
        seed/*|.github/*|workspaces/2*|README.md|LICENSE.md) continue ;;      # the seed's own
    esac
    [[ -e "$INST/$f" ]] || fail "missing framework file: $f"
done < <(git -C "$SEED" ls-files)

# Meta-domain copied (concept docs only — the feed is seed-only, not shipped).
for f in knowledge/exobrain/entities.md knowledge/exobrain/scopes.md \
         knowledge/exobrain/propagation.md; do
    [[ -f "$INST/$f" ]] || fail "missing meta-domain file: $f"
done
# The birth-time adoption ledger lives at the instance root, not the meta-domain.
[[ -f "$INST/adopted-feed.md" ]] || fail "missing adopted-feed.md ledger at instance root"
# The seed's feed of cards must never ship into an instance.
[[ ! -e "$INST/knowledge/exobrain/feed" ]] || fail "knowledge/exobrain/feed/ should not ship (cards are seed-only)"

# Every global skill of the seed is registered.
for s in $(jq -r '.skills[].name' "$SEED/skills.json"); do
    jq -e --arg s "$s" 'any(.skills[]; .name == $s)' "$INST/skills.json" >/dev/null || fail "skill not registered: $s"
done
# The seed-local area (generator + tests) must never be copied into an instance.
[[ ! -e "$INST/seed" ]] || fail "seed/ (generator + tests) should not ship into the instance"

# Person + host scope flags.
[[ -f "$INST/people/test-user/AGENTS.md" ]] || fail "missing person scope AGENTS.md"
[[ -f "$INST/people/test-user/hosts/test-host/AGENTS.md" ]] || fail "missing host scope AGENTS.md"

# connect-agent.sh ran (a per-agent surface was generated). The builder is
# usually claude (.claude/CLAUDE.md); a codex builder leaves a .codex marker.
[[ -f "$INST/.claude/CLAUDE.md" || -e "$INST/.codex" || -f "$INST/CODEX.md" ]] \
    || fail "connect-agent.sh did not generate an agent surface (.claude/CLAUDE.md or .codex)"

# At least two durable domains beyond the framework's.
dcount="$(find "$INST/knowledge" -mindepth 1 -maxdepth 1 -type d ! -name exobrain ! -name harness-engineering 2>/dev/null | wc -l | tr -d ' ')"
[[ "$dcount" -ge 2 ]] || fail "expected >=2 starter domains, found $dcount"

pass "instance well-formed ($dcount starter domains)"
