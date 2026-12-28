---
id: 0293
title: Read a changed page whatever its name
date: 2026-12-28
tags: [land, knowledge, gates]
touches_invariant: false
files: [scripts/domain-conflicts.py, scripts/knowledge-reads.py, skills/exobrain-tests/unit/test-domain-conflicts.sh]
---

## Problem

The conflict read a land makes over changed knowledge pages listed them in git's quoted form. A page with a
letter outside ASCII in its name was not seen, and the land recorded that no page had changed.

## Pattern

- The list of changed pages is read NUL-separated, and the line numbers with quoting off.
- A name with a space, which git ends in a tab, is read too.
- A list git could not give is a read that did not start, so the land stops.

## Adapt notes

Pages with such names that landed before were not read against the rest. The `audit` mode of the knowledge skill covers them.
