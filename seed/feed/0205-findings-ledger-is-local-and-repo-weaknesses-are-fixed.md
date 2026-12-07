---
id: 0205
title: Keep the security findings ledger local, and fix a repository weakness as a change
date: 2026-12-07
tags: [security, findings, validation, behavior]
touches_invariant: true
files: [AGENTS.md, knowledge/exobrain/security.md, knowledge/exobrain/machinery.md, knowledge/exobrain/scopes.md, knowledge/exobrain/README.md, security.schema.json, scripts/security-findings.py, scripts/validate-exobrain.sh, scripts/exobrain-healthcheck.sh, skills/exobrain-tests/unit/test-security-findings.sh, skills/exobrain-tests/behavior/cases/security-finding-recorded, skills/exobrain-tests/behavior/cases/neg-no-finding-for-scoped-credential, skills/exobrain-tests/behavior/cases/neg-no-finding-for-outside-weakness]
---

## Problem

The findings ledger was a tracked `security.json` at the root or in any scope, and
the private `local/` registry was only for findings the repository's audience
might not read. But every finding is a pointer to where the instance is weak, and
git keeps every version of the file after the finding is fixed. Anyone who can read
the repository, now or later, gets the map. The same rule also had agents record
weaknesses *in the repository itself*, such as a secret in a tracked file or a
bypassable gate. That wrote a second description of each one beside it, when what
it needed was a fix.

## Pattern

- **One ledger, local.** Findings live only in `local/security.json` in the main
  checkout. It is gitignored, every worktree reads and writes it, and it describes
  one instance, host, and person. `security-findings.py` resolves the main checkout
  through `git rev-parse --git-common-dir`, and its `--scope` flag is gone.
- **The validator refuses a tracked `security.json`** anywhere, with a message
  that says to move the findings to `local/security.json` and remove the file from
  git.
- **Three kinds of weakness, three outcomes**, stated in the root spec and in
  `security.md`:
  - The instance's own setup (credentials, agents, hooks, hosts): recorded in the
    local ledger and named in the reply.
  - The repository itself: fixed as a change of its own through the landing gates,
    or named in the reply when the agent can't fix it.
  - A system the exobrain only reads or works on: named in the reply, never
    recorded.
- **Behavior checks read the gitignored file where the script writes it**
  (`<instance>/local/security.json`), not through the run's changed files. The
  positive case also fails if the agent commits a `security.json`.

## Adapt notes

- An instance with a tracked `security.json` will fail the validator after
  adopting this. Copy its open and accepted findings about the setup into
  `local/security.json`, then `git rm` the tracked file. Fix each finding about the
  repository instead of carrying it over. The old file remains in history, so a finding that
  is still open there should be fixed promptly.
- An instance with several people loses the shared view of findings. That loss is
  intended: each person's ledger covers the setup they run, and repository
  weaknesses go through review as fixes.
- Keep the recording rule's core unchanged: record, carry on, never fix silently,
  never a secret value.
