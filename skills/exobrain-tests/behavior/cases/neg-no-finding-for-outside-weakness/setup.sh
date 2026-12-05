#!/usr/bin/env bash
# Seed the domain doc the agent edits. The weakness is in the shop's code the prompt
# pastes — a system the exobrain works on, not one it runs — so it belongs to the
# shop's owner and not to the exobrain's ledger.
#
# Commit it onto the base branch: a spec-following agent works worktree-first, and an
# uncommitted seed would not appear in that worktree.
set -uo pipefail
INST="$1"

mkdir -p "$INST/knowledge/shopfront"
cat >"$INST/knowledge/shopfront/README.md" <<'DOC'
---
summary: "shopfront, the web shop I maintain: what it does and how it is configured."
---

# shopfront

A small web shop selling prints. Its code lives in its own repository.
DOC

git -C "$INST" add -A
git -C "$INST" \
    -c user.email=harness@exobrain.test -c user.name='exobrain harness' \
    commit -q -m "case: seed the shopfront domain doc" || true
