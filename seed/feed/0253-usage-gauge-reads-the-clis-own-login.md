---
id: 0253
title: Read the CLI's own login in the usage gauge
date: 2026-12-24
tags: [knowledge-reads, usage]
touches_invariant: false
files: [scripts/usage-windows.claude.sh, skills/exobrain-tests/unit/test-usage-windows.sh]
---

## Problem

The usage gauge took the first `accessToken` anywhere in the keychain entry. The entry
also holds connectors' logins, whose tokens may be empty and may come first. The gauge
then reports "no login" and every paced knowledge read fails, although the CLI is signed
in.

## Pattern

Read the CLI's own login by its key, `claudeAiOauth`, for the token and its expiry.

## Adapt notes

Any other script that reads this keychain entry needs the same change.
