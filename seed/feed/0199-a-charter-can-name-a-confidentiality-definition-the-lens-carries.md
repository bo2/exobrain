---
id: 0199
title: A charter can name a confidentiality definition that the audience lens carries in full
date: 2026-12-05
tags: [mounts, authoring-review, gates]
touches_invariant: false
optional: false
files: [mounts.schema.json, scripts/mount-isolation.py, scripts/authoring-review.sh, scripts/validate-exobrain.sh, scripts/mounts.sh, scripts/exobrain-healthcheck.sh, scripts/skills-registry.sh, knowledge/exobrain/mounts.md, skills/exobrain-mounts/SKILL.md]
---

## Problem
A charter's never list draws its boundary with a few topics and literal terms. The terms catch only a careless leak — a paraphrase, a summary, or an inference passes them — and a one-line topic is too thin for the review to judge a hard case by. Where the line between what may and may not leave a repository takes paragraphs and examples to draw, there was nowhere to write it that the gate's judgment layer would read.

## Pattern
- **`never.policy`**: a charter's never list may name a markdown file holding a plain-language definition of what must never leave that root — what it is, what it is not, with examples. The path is relative to the root's checkout (the mount's checkout; the main checkout for the instance block, where a `local/` path keeps it untracked), and it may not leave that checkout.
- **The lens carries it in full** for each root that gates the land, quoted as data to judge by, with the instruction that a paraphrase, summary, or inference revealing the material counts as much as a quotation. A definition the lens cannot read (mount not enabled here, file missing, path escaping) is named in the lens, and the review falls back to the topics.
- **Under a gated lens the review reads every changed text file** — `_raw/` captures and files outside the content trees included — since guarded material leaks through a script or a raw capture as readily as through a domain page.
- The deterministic never-terms gate is unchanged: it stays the literal net under the definition.
- `mounts.sh status` and the healthcheck report a named policy file the checkout lacks; the validator checks the path's shape.

## Adapt notes
Keep the definition out of every auto-loaded surface: it reaches only the review prompt. Bound its size (the seed truncates at 12,000 characters). A local overlay's `policy` replaces the tracked one.
