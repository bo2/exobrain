#!/usr/bin/env bash
# covers: skills/exobrain-evolve/scripts/new-cards.py (which feed cards a ledger has not settled, and a ledger it cannot read stopping it)
# test-new-cards.sh — an invented feed and ledger in a temp dir; optional name filter as $1.
set -uo pipefail
SCRIPT="$(cd "$(dirname "$0")/../../scripts" && pwd)/new-cards.py"
FILTER="${1:-}"; RUN=0; FAILED=0

run_test() {
    [[ -n "$FILTER" && "$1" != *"$FILTER"* ]] && return 0
    RUN=$((RUN + 1)); local out; D="$(mktemp -d)"; mkdir "$D/feed"
    if out="$("$2" 2>&1)"; then echo "PASS $1"; else FAILED=$((FAILED + 1)); echo "FAIL $1"; sed 's/^/    /' <<<"$out"; fi
    rm -rf "$D"
}
card() {   # <id> <title> [extra frontmatter line]
    printf -- '---\nid: %s\ntitle: %s\ndate: 2026-01-02\n%s\n---\n\n## Problem\nid: 9999\n' "$1" "$2" "${3:-tags: [x]}" > "$D/feed/$1-card.md"
}
list() { python3 "$SCRIPT" "$D/feed" "$D/ledger.md"; }
has()  { [[ "$1" == *"$2"* ]] || { echo "missing: $2"; echo "in: $1"; return 1; }; }
hasnt() { [[ "$1" != *"$2"* ]] || { echo "unexpected: $2"; echo "in: $1"; return 1; }; }

test_lists_only_the_unsettled() {
    card 0001 "First"; card 0002 "Second"; card 0003 "Third" "touches_invariant: true"; card 0004 "Fourth"; card 0010 "Tenth" "optional: true   # a preference"
    echo "# not a card" > "$D/feed/README.md"
    printf '# Adopted feed\n\nSince 0003 and 2026-01-01.\n\n| Card | Title | Date | Outcome |\n|---|---|---|---|\n| 0001 | First | 2026-01-02 | copied; see 0010 |\n| 2 (part) | Second | 2026-01-02 | **declined** |\n\n- **0004** (fourth): already carried here.\n- 0010-01 is no card id.\n' > "$D/ledger.md"
    local o; o="$(list)" || return 1
    has "$o" "5 cards in the feed, 3 settled here, 2 new" || return 1
    has "$o" "0003 · 2026-01-02 · invariant · Third · $D/feed/0003-card.md" || return 1
    has "$o" "0010 · 2026-01-02 · optional · Tenth" || return 1
    hasnt "$o" "First" && hasnt "$o" "Second" && hasnt "$o" "Fourth" || return 1
    [[ "$(sed -n 2p <<<"$o")" == 0003* ]] || { echo "oldest first"; return 1; }
}
test_none_new() {
    card 0001 "First"; printf '| 0001 | First |\n' > "$D/ledger.md"
    has "$(list)" "1 cards in the feed, 1 settled here, 0 new"
}
test_a_card_without_an_id_is_listed() {
    card 0001 "First"; printf 'no frontmatter\n' > "$D/feed/0002-odd.md"; printf '| 0001 | First |\n' > "$D/ledger.md"
    has "$(list)" "(no id) · (no date) · (no title) · $D/feed/0002-odd.md"
}
stops() { local o rc; o="$(list 2>&1)"; rc=$?; [[ $rc -eq 2 ]] || { echo "exit $rc, not 2"; return 1; }; has "$o" "$1"; }
test_unreadable_input_stops() {
    card 0001 "First"; stops "no ledger at" || return 1
    printf 'Everything up to 0001 is adopted.\n' > "$D/ledger.md"; stops "no row or list item of" || return 1
    printf '| 0001 | First |\n' > "$D/ledger.md"; rm "$D/feed/0001-card.md"; stops "no cards in"
}

run_test "lists only the cards no row settles, oldest first" test_lists_only_the_unsettled
run_test "none new"                                          test_none_new
run_test "a card without an id is listed, not dropped"       test_a_card_without_an_id_is_listed
run_test "a feed or ledger it cannot read stops it"          test_unreadable_input_stops
echo "$((RUN - FAILED))/$RUN passed"
(( FAILED == 0 ))
