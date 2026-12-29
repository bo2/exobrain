# Compatibility shims

Transitional code: a cleanup that heals checkouts carrying state from before a change, a fallback for a renamed key. It is correct while checkouts are crossing over, and dead weight once they all have. Unmarked, it outlives its reason — nobody remembers what it healed, so nobody dares delete it.

A mechanism that keeps earning its keep is not a shim. The connector rewrites the git hooks on every relink so *future* template changes reach connected checkouts; that pays off indefinitely and has no removal date. A shim, by contrast, names a state that stops existing.

Every shim carries a **marker** at the code site and a **row** in the ledger below. `validate-exobrain.sh` fails when the two disagree; `exobrain-healthcheck.sh` names each shim past its date at session start — advisory, so a due shim blocks no push ([`machinery.md`](machinery.md) § Validation & quality gates says when the note prints).

## Marking one

Take the next unused id (four digits, never reused) and open the block with it. The marker is the block's opening **comment line** — a doc or test quoting the string in prose is not a marker, so writing about one is safe:

```bash
# COMPAT 0007 (remove after 2026-09-15) — codex config key renamed; read the old one too.
```

Then add a ledger row: the id, what old state it heals, every file carrying that marker (the code *and* its tests), the date it landed, the date it may go. Set the removal date from the window a checkout needs to cross the shim once — a connector shim clears as soon as every machine has run one connect or relink, so 30 days is generous; a shim waiting on a human migration needs however long that migration takes.

## Removing one

Delete the marked block, the tests that cover it, and the row — in one change. The ledger lists live shims only; retired ones live in git history. If a shim still earns its keep when the date arrives, move the date out and say why in the commit: a bump is a decision, not a default.

## Ledger

| id | Heals | Files | Added | Remove after |
|---|---|---|---|---|
| 0001 | Names from before `persist` became `land`: the script `scripts/persist.sh`, the `PERSIST_*` knobs, the `exobrain/persist` commit status, a `persist-requested` claim, the `exobrain-persist.lock` lock, and the push mark's value `persist`. On removal, `land.sh` sends the mark `land` and the hook accepts nothing else. | `scripts/persist.sh`, `scripts/land.sh`, `scripts/connect-agent.sh`, `skills/exobrain-tests/unit/test-land.sh`, `skills/exobrain-tests/unit/test-connect-agent.sh` | 2026-12-13 | 2027-03-13 |
| 0002 | An OpenClaw workspace wired before the exobrain surface moved from `USER.md` to `AGENTS.md`, still carrying the block in `USER.md`; one relink removes it. | `scripts/connect-agent.sh`, `skills/exobrain-tests/unit/test-connect-agent.sh` | 2026-12-13 | 2027-03-13 |
| 0003 | Codex's zero-byte `.codex` marker file from before the marker became the `.codex/` directory that holds the generated project config: one connect or relink replaces it; until then a worktree of that checkout gets a file too, and afterwards a worktree's own old file gives way to the directory when its links are restored. | `scripts/connect-agent.sh`, `scripts/link-worktree.sh`, `skills/exobrain-tests/unit/test-connect-agent.sh` | 2026-12-24 | 2027-01-31 |
