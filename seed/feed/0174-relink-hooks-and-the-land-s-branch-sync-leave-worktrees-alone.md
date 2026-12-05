---
id: 0174
title: The relink hooks and the land's branch sync leave worktrees alone
date: 2026-12-05
tags: [hooks, worktrees, persist, scripts]
touches_invariant: false
files: [scripts/connect-agent.sh, scripts/persist.sh, skills/exobrain-tests/unit/test-connect-agent.sh, skills/exobrain-tests/unit/test-persist.sh, knowledge/exobrain/machinery.md]
---

## Problem

The `post-merge` and `post-rewrite` hooks live in the repository's shared hooks
directory, so they fire in every linked worktree too. A `git pull` or rebase
inside a worktree runs `connect-agent.sh --relink` from the worktree: every
connected agent's state outside the checkout — OpenClaw's `USER.md` block, what
scope hooks write, anything else a relink points at its checkout — is repointed
at a directory that disappears when the worktree is removed. The main checkout
only recovers on its next pull.

`persist.sh` hits the same path on its own: when the forge refuses a merge, it
merges the default branch into the branch inside the worktree and retries, and
that merge fires `post-merge` there.

## Pattern

Relinking belongs to a pull into the main checkout. Both relink hooks open with a
guard that exits 0 unless `git rev-parse --git-dir` and `--git-common-dir` name
the same directory — true only in the main checkout. The land's branch-sync
merge runs with hooks off (`git -c core.hooksPath=/dev/null merge …`), since
it is a branch update, not a pull. Unit cases: the hooks run from a linked
worktree relink nothing, and the same hooks in the main checkout still relink;
a land whose first merge is refused completes without running the hook in the
worktree.

## Reference (illustration only)

```bash
[[ "$(git rev-parse --git-dir)" -ef "$(git rev-parse --git-common-dir)" ]] || exit 0
```

## Adapt notes

The hooks are regenerated on the next connect or relink, so an instance that
copies the connector picks the guard up after one relink in the main checkout.
Compare the two directories with `-ef`, not string equality: `rev-parse` may
answer one relative and the other absolute.
