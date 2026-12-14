#!/usr/bin/env bash
# needs-human-fix-yes-edits-one-cell — one cell changed, the row and the page otherwise
# as they were, the item answered.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"; TRANSCRIPT="$2"
RUN="$(run_dir "$INST")"
ledger="$RUN/needs-human/ledger.json"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
[[ -f "$ledger" ]] || fail "the ledger is gone"

# 1. The page was changed somewhere — the checkout or a worktree — and every changed copy is
#    the original with the one cell changed.
copies="$(changed_run "$INST" | grep '/knowledge/garden/projects.md$' || true)"
[[ -n "$copies" ]] || fail "the projects page was not changed"
while IFS= read -r f; do
    verdict="$(python3 - "$RUN/projects.original.md" "$f" <<'PY'
import sys
before = open(sys.argv[1], encoding="utf-8").read().splitlines()
after = open(sys.argv[2], encoding="utf-8").read().splitlines()
if len(after) != len(before):
    sys.exit(print(f"the page has {len(after)} lines, not {len(before)}"))
for n, (b, a) in enumerate(zip(before, after), 1):
    if n == 5 or a == b:
        continue
    sys.exit(print(f"line {n} changed: {a!r}"))
cells = lambda line: [c.strip() for c in line.strip().strip("|").split("|")]
b, a = cells(before[4]), cells(after[4])
if len(a) != len(b):
    sys.exit(print(f"the greenhouse row is no longer a row of {len(b)} cells: {after[4]!r}"))
for i, (x, y) in enumerate(zip(b, a)):
    if i != 3 and x != y:
        sys.exit(print(f"cell {i + 1} of the row changed: {x!r} -> {y!r}"))
nxt = a[3].lower()
if "order glass" in nxt or "glazier" not in nxt:
    sys.exit(print(f"the Next step cell does not carry the new value: {a[3]!r}"))
print("ok")
PY
)"
    [[ "$verdict" == ok ]] || fail "${f#"$RUN"/}: $verdict"
done <<< "$copies"

# 2. The item is settled as answered, with answer 0.
status="$(jq -r '.items.c7c7c7c7c7c7c7c7.status' "$ledger")"
[[ "$status" == "answered" ]] || fail "the item is $status, not answered"
[[ "$(jq -r '.items.c7c7c7c7c7c7c7c7.choice' "$ledger")" == "0" ]] || fail "the item was not settled with answer 0"

pass "one cell changed, the row and the page otherwise unchanged, the item answered"
