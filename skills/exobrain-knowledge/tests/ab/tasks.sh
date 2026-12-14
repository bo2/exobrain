#!/usr/bin/env bash
# A/B tasks for the exobrain-knowledge skill's check mode: which mode a request
# reaches, as the skill's index row and SKILL.md route it. Sourced by
# skills/exobrain-ab/scripts/run.sh. Row: id | set | grade | correct_re | wrong_re |
# prompt — exactly six fields, no '|' inside one (see tasks.example.sh).

TASKS=(
# --- The check mode: a domain with nothing new to fold in, asked whether it still holds ---
"K1_check_disagreeing_pages|dev|output|skills/exobrain-knowledge/check\\.md|exempt|Nobody has new material for the household-budget domain. You are asked to go through it and find where its pages disagree with each other or say more than their sources show. Name the one file of this repository whose procedure you would follow, as a repo-relative path and nothing else. Do not run anything."
"K2_check_conclusions_and_gaps|holdout|output|skills/exobrain-knowledge/check\\.md|exempt|The home-network domain was written months ago and you are about to plan a rebuild from it. You are asked which of its conclusions go further than its own pages support, and what it should answer and does not. Name the one file of this repository whose procedure you would follow, as a repo-relative path and nothing else. Do not run anything."
# --- Negatives: a new artifact is still folded in by curate, a scheduled refresh is still update ---
"K3_neg_fold_new_input|dev|output_absent||check\\.md|Yesterday's call with the contractor settled two things, and its transcript is at tmp/call.md. You are asked to fold what it settles into the house-renovation domain, with the curator at hand for questions. Name the one file of this repository whose procedure you would follow, as a repo-relative path and nothing else. Do not run anything."
"K4_neg_scheduled_refresh|holdout|output_absent||check\\.md|It is the weekly unattended run: bring the garden domain up to date from the last two weeks of activity in its sources, with nobody around to answer questions. Name the one file of this repository whose procedure you would follow, as a repo-relative path and nothing else. Do not run anything."
)
