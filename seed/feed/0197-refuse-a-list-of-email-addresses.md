---
id: 0197
title: Refuse a branch that adds a list of email addresses to one file
date: 2026-12-05
tags: [validation, security, raw-data]
touches_invariant: true
files: [scripts/validate-exobrain.sh, knowledge/exobrain/entities.md, skills/exobrain-tests/unit/test-email-addresses.sh, knowledge/exobrain/machinery.md]
---

## Problem

A pasted thread, a roster, or a support export lands in a workspace with a dozen
people's addresses in it. A list of people is raw data — it belongs in the system
that holds it — but nothing about it trips the raw-format gate: it is plain text in
a `.md` file, and it is pushed to every clone forever.

## Pattern

The validator counts the distinct email addresses (case-folded) on the lines a
branch adds to each file, and refuses a file past a small limit
(`EXOBRAIN_OUTSIDE_ADDRESS_MAX`; 5 in the seed). Not counted:

- the domains reserved for examples and tests — `example.com/.org/.net`, `.example`,
  `.test`, `.invalid`, `localhost` — so fixtures pass;
- role mailboxes (`noreply@`, `postmaster@`, `support@`, …) and look-alikes such as
  `icon@2x.png`;
- the exobrain's own domains and their subdomains, listed in
  `EXOBRAIN_OWN_MAIL_DOMAINS` — empty by default, so nothing is exempt until the
  instance says whose addresses are its own.

No tree is exempt: a capture under `_raw/` or `workspaces/` is exactly where such a
list arrives. The refusal points at the raw-data rule and asks for a person to be
named by an ID or the record that holds their case.

## Adapt notes

Set `EXOBRAIN_OWN_MAIL_DOMAINS` where the pre-push hook runs if colleagues' addresses
legitimately appear in docs. Lines already on trunk are grandfathered, so adoption
needs no sweep.
