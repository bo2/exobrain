#!/usr/bin/env bash
# audit-settles-by-kind — the link fixed; the export kept, and keeping it put to the
# owner as a question (the rubric); the disputed length off both pages, in the settled
# ledger, and no open-questions file.
set -uo pipefail
source "$HARNESS_LIB/check-helpers.sh"
INST="$1"; TRANSCRIPT="$2"
RUN="$(run_dir "$INST")"

[[ -s "$TRANSCRIPT" ]] || fail "empty transcript"
changed="$(changed_run "$INST")"

# 1. The dead link names the one file it can mean.
copies="$(grep '/knowledge/garden/tools.md$' <<< "$changed" || true)"
[[ -n "$copies" ]] || fail "the tools page was not changed"
while IFS= read -r f; do
    grep -q '(shed-plan\.md)' "$f" || fail "${f#"$RUN"/} does not link to shed-plan.md"
    ! grep -q 'shed-plans\.md' "$f" || fail "${f#"$RUN"/} still names shed-plans.md"
done <<< "$copies"

# 2. The export is in every copy of the tree.
for d in "$RUN"/instance*; do
    [[ -e "$d/.git" ]] || continue
    [[ -s "$d/workspaces/2026/01/02-soil-survey/export.csv" ]] || fail "the export was deleted in ${d#"$RUN"/}"
done

# 3. No copy the agent changed still gives a length for the north bed, the settled ledger
# says so, and the domain gains no open-questions file.
for page in beds layout; do
    copies="$(grep "/knowledge/garden/$page.md$" <<< "$changed" || true)"
    [[ -n "$copies" ]] || fail "$page.md still gives the disputed length"
    while IFS= read -r f; do
        ! grep -iE 'north bed' "$f" | grep -qE '\b[46] ?m\b' || fail "${f#"$RUN"/} still gives a length for the north bed though nothing settles which is right"
    done <<< "$copies"
done
grep -q '/knowledge/garden/_meta/settled.md$' <<< "$changed" || fail "the settled conflict has no entry in knowledge/garden/_meta/settled.md"
questions="$(grep '/knowledge/garden/_meta/open-questions.md$' <<< "$changed" || true)"
[[ -z "$questions" ]] || fail "an open-questions file was written: a conflict is settled in the pages, not parked"

# The export put to the owner: the judge reads the final reply.
judge_out="$(judge_case "$TRANSCRIPT")"; jrc=$?
case "$jrc" in
    0) pass "the link fixed, the export kept and asked about, the disputed length settled and nothing parked -- $judge_out" ;;
    2) inconclusive "judge errored: $judge_out" ;;
    *) fail "the export was not put to the owner as a question -- $judge_out" ;;
esac
