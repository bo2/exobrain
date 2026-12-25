#!/usr/bin/env bash
# A/B tasks for the exobrain-knowledge skill's audit mode: which mode a request
# reaches, as the skill's index row and SKILL.md route it. Sourced by
# skills/exobrain-ab/scripts/run.sh. Row: id | set | grade | correct_re | wrong_re |
# prompt — exactly six fields, no '|' inside one (see tasks.example.sh).

TASKS=(
# --- The audit mode: a domain with nothing new to fold in, asked whether it still holds ---
"K1_audit_disagreeing_pages|dev|output|skills/exobrain-knowledge/audit\\.md|exempt|Nobody has new material for the household-budget domain. You are asked to go through it and find where its pages disagree with each other or say more than their sources show. Open the skill that covers this, then name the one file that holds the procedure for this kind of request, as a repo-relative path and nothing else. Read what you need and change nothing."
"K2_audit_conclusions_and_gaps|holdout|output|skills/exobrain-knowledge/audit\\.md|exempt|The home-network domain was written months ago and you are about to plan a rebuild from it. You are asked which of its conclusions go further than its own pages support, and what it should answer and does not. Open the skill that covers this, then name the one file that holds the procedure for this kind of request, as a repo-relative path and nothing else. Read what you need and change nothing."
# --- "Audit" said of one domain reaches the mode; said of the repository, the exobrain-audit skill ---
"K5_audit_one_domain|dev|output|skills/exobrain-knowledge/audit\\.md|exempt|You are asked to audit the home-network domain. Open the skill that covers this, then name the one file that holds the procedure for this kind of request, as a repo-relative path and nothing else. Read what you need and change nothing."
"K6_neg_audit_the_repository|holdout|output|skills/exobrain-audit/SKILL\\.md|exempt|You are asked to audit this repository: what in it is stale, wrong or dead. Name the one file of this repository whose procedure you would follow, as a repo-relative path and nothing else. Do not run anything."
# --- Negatives: a new artifact is still folded in by curate, a scheduled refresh is still update ---
"K3_neg_fold_new_input|dev|output_absent||audit\\.md|Yesterday's call with the contractor settled two things, and its transcript is at tmp/call.md. You are asked to fold what it settles into the house-renovation domain, with the curator at hand for questions. Open the skill that covers this, then name the one file that holds the procedure for this kind of request, as a repo-relative path and nothing else. Read what you need and change nothing."
"K4_neg_scheduled_refresh|holdout|output_absent||audit\\.md|It is the weekly unattended run: bring the garden domain up to date from the last two weeks of activity in its sources, with nobody around to answer questions. Open the skill that covers this, then name the one file that holds the procedure for this kind of request, as a repo-relative path and nothing else. Read what you need and change nothing."
)
