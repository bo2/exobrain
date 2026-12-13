---
id: 0225
title: A workspace left active after 90 days without work is marked auto-closed
date: 2026-12-13
tags: [workspaces, audit, validation]
touches_invariant: false
files: [skills/exobrain-audit/scripts/auto-close-workspaces.py, skills/exobrain-audit/tests/unit/test-auto-close-workspaces.sh, workspaces/README.md, scripts/validate-exobrain.sh, skills/exobrain-tests/unit/test-workspace-checks.sh]
---

## Problem

Most workspaces end without anyone setting `resolved`: the work stops and the status
stays `active`. After a year the status says nothing — a reader cannot tell live work
from abandoned work, and an audit that lists "active" workspaces lists nearly all of
them.

## Pattern

- **A fifth status, `auto-closed`**, between `resolved` and `archived`: still marked
  `active` after 90 days with no work committed. It says the work stopped, not that
  it concluded. The audit sets it, never the owner; the owner sets `resolved` once
  the conclusions are written, or `active` on resuming. The validator accepts it.
- **`auto-close-workspaces.py`** lists each such workspace, oldest first, and with
  `--write` changes the status line of its `README.md` and nothing else; landing the
  edit is the caller's.
- **A sweep is not work.** The last work on a workspace is its newest commit that
  touched fewer than five workspaces (`--sweep`); a cleanup across the tree, the
  audit's own included, dates none of them. A workspace only sweeps ever touched is
  dated by its oldest commit.
- **Left alone:** `paused` (the owner's word that the work is on hold), every other
  status, and a workspace with no README or no frontmatter — counted in the last
  line of the output.

## Adapt notes

Needs the audit skill of card 0224, which runs the script as its first fix. `--days`
moves the threshold; `--owner <id>` keeps one owner's workspaces, so an instance with
several people lands each owner's as its own change. Add the status to whatever else
enumerates workspace statuses.
