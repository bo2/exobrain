---
id: 0200
title: A mount the tracked tree must not name is declared in full in local/mounts.json
date: 2026-12-05
tags: [mounts, scopes, privacy]
touches_invariant: false
optional: false
files: [scripts/skills-registry.sh, scripts/mount-isolation.py, scripts/mounts.sh, scripts/connect-agent.sh, scripts/validate-exobrain.sh, scripts/exobrain-healthcheck.sh, scripts/persist.sh, mounts.schema.json, knowledge/exobrain/mounts.md, skills/exobrain-mounts/SKILL.md]
---

## Problem
Every mount is declared in the tracked `mounts.json`, so its name, repository, and purpose are visible to everyone who can read the instance. A person's private repository in an instance others read — or any repository whose existence is itself confidential — cannot be mounted without naming it in the tracked tree. The gitignored `local/mounts.json` existed, but only as an overlay of sensitive never terms.

## Pattern
- **`local/mounts.json` (main checkout, gitignored) is read with the tracked file by every reader of the charters**: the mounts CLI, the connector's knowledge index, the validator (shape and citation checks), the healthcheck, the isolation gate, and persist. One shared merge helper (`mounts_merged_json`) does it for the shell readers; the gate merges the same way.
- **An entry naming a tracked mount overlays its never list** (lists concatenate; a local `policy` wins). **An entry naming no tracked mount, with a `repo`, is a local mount**: a full charter, enabled, synced, indexed, and validated like a tracked one, generating only into gitignored surfaces. An entry naming no tracked mount and carrying no repo is neither, and the validator names it. With no tracked file, the local `instance` block is the instance's charter.
- **A local mount gates every land into every other root, whatever the audiences**: its existence is what must not cross, so its citation form, repository, checkout path, and never terms are scanned on every land into the instance.
- "Mounts are declared" checks the merged view, so a machine whose only mount is local still runs the gate and the lens.

## Adapt notes
Read `local/` from the main checkout, never the worktree (a worktree carries no `local/`). Keep local mount names out of anything that leaves the machine: tracked files, commit messages, PR bodies. A charter's declare flow should say which file it wrote.
