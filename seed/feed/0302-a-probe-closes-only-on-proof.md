---
id: 0302
title: Close a security finding only on proof
date: 2026-12-28
tags: [security]
touches_invariant: false
files: [knowledge/exobrain/security.md]
---

## Problem

Reviews are rare, so a finding that was fixed stays open and a new exposure goes unrecorded. A scheduled check
can fill the gap, and does harm when it closes findings it failed to see, or stamps the review date for
surfaces it never looked at.

## Pattern

`security.md` § Reviewing says what a scheduled check may do: record what no finding covers, close a finding
only when it sees the opposite, and never stamp `reviewed`.

## Adapt notes

What such a check reads is the instance's own: it depends on its tools and hosts. The seed ships no check.
