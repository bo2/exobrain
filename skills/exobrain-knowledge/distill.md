# Domain — distill mode

Turn a corpus of already-collected knowledge (workspace notes, docs, transcripts, posts) into a domain whose content the human and the agent understand identically. The corpus seeds a draft; an adversarial interview resolves every gap and contradiction; a read-back and quiz prove alignment before anything ships.

Positioning: [`create`](create.md) builds from a broad source sweep and a code walk; distill builds from an existing corpus plus the human's head. Use it when the knowledge is already collected (typically a workspace) and the remaining risk is **misunderstanding, not missing sources**.

Arguments: `<workspace>` (source path) and optionally `<domain-name> <type>` (without it, detect the target in Phase 1 and propose it). The corpus is the primary source, not the only one — when a register item is answerable from code or connected tools, explore there before spending a human question.

The [shared foundation](SKILL.md) applies. The interview runs the discipline in [`knowledge/exobrain/grill.md`](../../knowledge/exobrain/grill.md) — this file adds only the distill-specific flow.

## Phase 1 — Ingest and target

Read the source workspace fully (`README.md`, workstreams, artifacts, `_raw/`). Map it against the existing `knowledge/` landscape: if a suitable domain exists, extend it in place (respecting its file structure); otherwise scaffold a new one — don't create a parallel home for knowledge that already has one. Confirm the target (extend vs. create, name, type, boundaries) with the user before touching files.

## Phase 2 — Draft and register

Scaffold (the file shapes `create` produces) or open the existing files, and write a **complete draft** from the corpus, applying [`authoring.md`](../../knowledge/exobrain/authoring.md). While drafting, build the **register** — a session working file (under `tmp/`, not committed) with one entry per unresolved item: **gap** (corpus silent on something the domain needs), **contradiction** (two sources disagree), **low-confidence** (claim rests on thin evidence or agent inference). Each entry records the claim, its type, the evidence on each side, and a proposed resolution. Never smooth over a conflict silently — that converts a known unknown into a silent error.

## Phase 3 — Triage

Classify every register item (the `grill.md` triage): **immaterial** → drop; **discoverable** → explore, cite, close; **conventional / low-risk** → decide, batch into a numbered veto list; **human judgment** → queue for the grill.

## Phase 4 — Grill

Run the interview per [`grill.md`](../../knowledge/exobrain/grill.md): present the decision list, then work the judgment queue one question at a time, updating the domain files inline as each item resolves (don't batch edits to the end). Hold the challenge discipline — a contested claim enters attributed, never as plain fact.

## Phase 5 — Verify

Run the two `grill.md` gates — read-back and spot-check quiz — probing the claims that were challenged or contested in Phase 4. Corrections loop back into the domain files (and the register, if they expose new gaps). Done only when the user signs off.

## Phase 6 — Deliver

A contradiction the interview left open is settled by [`authoring.md`](../../knowledge/exobrain/authoring.md) § Gaps and conflicts, with its entry in `_meta/settled.md`; other register leftovers stay in the source workspace, and nothing is parked in the domain. The source workspace stays otherwise untouched as the historical record; note the promotion in its `README.md` and append its `TIMELINE.md` row if it has `timeline: true`. Land (shared foundation).
