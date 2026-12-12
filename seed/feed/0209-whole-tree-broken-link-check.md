---
id: 0209
title: Refuse a relative Markdown link whose target is gone, anywhere in the tree
date: 2026-12-12
tags: [validator, links]
touches_invariant: true
files: [scripts/broken-links.py, scripts/validate-exobrain.sh, knowledge/exobrain/machinery.md, skills/exobrain-tests/unit/test-broken-links.sh]
---

## Problem

Diff-scoped link checks read only the files a branch changes. A link breaks most often
when its target moves or is deleted, which happens in a file the branch never
touched. Broken links gather quietly.

## Pattern

One process reads every tracked Markdown file and reports each relative link whose
target, resolved from the file's directory (from the repo root for `/…`), is neither a
tracked file nor a directory of tracked files. A file deleted on disk counts as gone
before the deletion is staged. The validator records each hit as a violation.

It does not read files that cite what was or hold another system's text: workspaces,
`_raw/`, `tmp/`, test fixtures, timelines, history files, the adopted feed. It does
not judge URLs, anchors, fenced or code-span links, placeholders without a path
shape, or targets in gitignored directories.

## Adapt notes

On the first run expect a backlog: fix those links in the same change, or the gate
blocks every push. If a directory holds Markdown whose links resolve somewhere else
(a site's sources, a template rendered elsewhere), add it to the script's not-read
list, not to an exemption by file name.
