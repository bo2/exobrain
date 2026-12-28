---
id: 0297
title: Name a check that did not run
date: 2026-12-28
tags: [validation, gates, audit]
touches_invariant: false
files: [scripts/validate-exobrain.sh, scripts/authoring-review.sh, skills/exobrain-audit/scripts/backlog.py]
---

## Problem

The validator reported a clean tree when python3 was missing, when one of its helper scripts crashed, and
when a scope's own hook had lost its executable bit. The audit's list of tests that cover a missing path
left out the test suite's own cases. The authoring review had no time limit on a stock macOS.

## Pattern

- The validator reports a missing python3, a crashed helper and a hook that is not executable as
  violations.
- The audit reads the suite's cases and harnesses too.
- Without `timeout` or `gtimeout`, `perl` bounds the review.

## Adapt notes

A checkout without a working python3 no longer validates. Run `chmod +x` on a scope hook that is reported.
