---
id: 0264
title: Read a judge's verdict from its own line, not from anywhere in the reply
date: 2026-12-25
tags: [tests, behavior]
touches_invariant: false
files: [skills/exobrain-tests/behavior/lib/judge.sh, skills/exobrain-tests/unit/test-judge.sh]
---

## Problem

The behavior judge looked for the pass word anywhere in the reply, before the fail word. A
failing verdict whose justification mentioned the pass word counted as a pass, and a land
accepts a passing run as proof that a spec change works.

## Pattern

The verdict is the first line that consists of a verdict and nothing else, bold or code
marks aside. A reply with no such line is the judge's failure, not a pass or a fail.

## Adapt notes

The same holds for any grader that searches a model's reply for a token: anchor it to a
whole line, and test it with a reply that names the other verdict.
