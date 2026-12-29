# Domain — update mode

Autonomous periodic refresh of an existing domain from its `sources.json`. **Runs without a human present** — on a schedule or fired ad hoc. It never asks mid-run. It adds what is new, corrects the claims whose sources changed, merges what is simple and sure, and leaves the rest in an open PR for a person to confirm. It ends with a brief in plain words. For an interactive session over one input, use [`curate`](curate.md).

The goal is a **knowledge base**, not a sprint changelog. Every update must pass the **horizon test**: "Will this still matter in 3 months?" If not, it belongs in `_raw/` only.

Argument: `<domain>` (folder name), or `all` to sweep each domain sequentially.

The [shared foundation](SKILL.md) applies. This file adds the sweep-specific phases. **Headless caveat:** some tools authenticate via browser OAuth; on a cron run a tool's session may be unavailable — treat that as a tool error (log it, continue with the remaining sources, name the gap in the PR).

## Phase 1 — Setup

Determine the last-update date (the README's `Sources read up to:` date, else the domain's last substantive commit: `git log -1 --format=%cs -- knowledge/<domain>/`). Read `sources.json`. Search window: **from** last-update minus 3 days (overlap to catch in-flight items) **to** today.

## Phase 2 — Collection

Search every source in `sources.json` — each source names a tool registered in [`tools/`](../../tools/). Paginate — don't accept truncated results. Record all findings in `_raw/update-YYYY-MM-DD.md` (a news feed; filtering is Phase 3). Note the **status** of each item: merged PRs are facts, open PRs are in-progress, draft PRs are exploratory; a resolved issue is shipped, a cancelled one means a plan changed.

**GitHub** — for each repo in a `github` source, using its `cli` (default `gh`):
```bash
<cli> pr list -R <org>/<repo> --state merged --search "merged:>=<from-date>" --limit 100 --json number,title,author,mergedAt,url
<cli> pr list -R <org>/<repo> --state open --json number,title,author,createdAt,url,isDraft
```
Fully-owned repos (`paths: ["."]`) — all PRs are relevant. Shared repos (specific paths) — can't filter PRs by path directly; search by keyword and by team-member author, then verify with `<cli> pr diff <n> -R <org>/<repo> --name-only` and keep only PRs touching owned paths. If a repo returns the 100-limit, paginate by narrowing the date range.

**Other tools** (chat, issue tracker, blog/notes, calendar, email, …) — use each tool's read/search interface as documented in its `tools/<name>.md` doc, scoped to the source's query fields (channels, project, sites, keywords) and the search window. Paginate; deduplicate across keyword searches; follow substantive threads; skip noise — automated notifications, acknowledgements, routine standups. Posts and threads often carry strategic decisions — high-signal for the product/intent files.

## Phase 3 — Editorial filtering

The most important phase. Apply the **horizon test** and significance filter to every finding (worked examples in [`knowledge/exobrain/authoring.md`](../../knowledge/exobrain/authoring.md)):

| Level | Criteria | Goes to |
|-------|----------|---------|
| **Strategic** | Changes direction, model, position, or who it serves | Profile files |
| **Structural** | Changes architecture, creates persistent risks, shifts how subsystems connect | Profile files |
| **Operational** | Single task, bug fix, routine maintenance, one-off incident | `_raw/` only |

Produce a structured changeset (working doc, not committed) labelling each finding INCLUDE (file + reason + source) / SKIP (reason) / MAYBE (→ the run's workspace, for human review). **Cluster** related findings into one synthesized update (6 PRs about one migration → one status statement; not six entries).

## Phase 4 — Profile updates

Route each INCLUDE to the file the README's index assigns, in that section's editorial voice. Apply all of [`authoring.md`](../../knowledge/exobrain/authoring.md). Sweep-specific rules (the no-human posture):

1. **Existing text changes only through Phase 5.** Anything else that looks obsolete is listed in the run's workspace.
2. **Never ask mid-run.** A finding needing judgment goes to the run's workspace, with the evidence and why it was filtered.
3. **Match the existing file's style.** Read before writing; continue its patterns.

## Phase 5 — Recheck what the changed sources support

A source that changed can make a claim already on the pages false, so this runs over **every** finding, the ones skipped as operational included: a routine PR can end what a page states.

1. **Find the claims.** For each source that changed in the window (a merged PR's files, a revised page, a later decision or measurement), search the domain for the claims that cite it, by its link, path or name, and through `_meta/sources.md`. `scripts/code-refs.py --domain <domain>` lists cited code that is gone. A claim that names no source is outside this step.
2. **Read the source yourself** as it stands, and set each claim against its words.
3. **Settle each one.** It holds: leave it. The source says otherwise: write the current state in its place, with the new citation. Two sources or two pages disagree: settle it by [`authoring.md`](../../knowledge/exobrain/authoring.md) § Gaps and conflicts, with the entry in `_meta/settled.md`; Phase 6 decides whether that merges or waits. Its subject is gone: remove it, and list it in the run's workspace with what would bring it back. The source could not be read, or does not say: leave it and list it.
4. **Follow it through.** Search the domain for every other line that repeats the claim or draws on it, and settle those in the same change.

## Phase 6 — Decide what merges

Sort every change to the pages, new lines included:

- **Simple and sure: merge it like any other change.** The source states the new fact outright, you read it there, it changes a fact and nothing the domain concludes or advises, and nothing else disputes it.
- **Complex or unexpected: a person confirms it first.** Any one of these is enough: it changes a conclusion, a recommendation or a decision someone made; it takes interpretation; the sources disagree and neither the evidence nor what is in effect settles it; it reverses what the domain has long said, or far more changed than the window explains; you are not sure.

Land the first kind through `exobrain-land`. Put each of the second kind, with its final wording and any ledger entry written, on a branch of its own off the updated default branch: commit it, push it, open a PR titled `Confirm: <the question>`, then remove its worktree, since the land sweep merges a clean worktree left alone. Until the answer, the pages keep their current text. A later run that meets the same question updates that PR rather than opening another, and its brief asks again. On a yes, check the branch out in a worktree and land it. On a no, close the PR and record the answer: in `_meta/settled.md` when it settles a conflict, else where the claim's source is listed.

## Phase 7 — Record and brief

Write the run's workspace (`workspaces/YYYY/MM/DD-domain-update-<domain>/`, its `README.md` as the workspace guide asks): what is possibly obsolete, what needs a person's judgment and which sources could not be read, each with its evidence. Set the README's `Sources read up to:` to today, adding the line under the title when the README has none. This goes with the changes that merge. The PR body adds counts: findings collected, included, filtered to `_raw/`, claims rechecked, conflicts settled, flagged for review.

End with the **brief**: the run's final message, and the TL;DR of each PR in shorter form. Its reader has not seen the domain lately and reads it in under a minute:

- **What changed**: a sentence for each change that matters, saying what the domain said, what it says now and what showed it. Small ones share a sentence.
- **Needs your yes**: for each waiting change, what the domain says, what the source shows, what follows if it is right, how sure you are and why, and the PR's link. Close with the question.

Everyday words, no file lists, counts or gate results. A run that changed nothing says so in one line.

## `sources.json` schema

A list of sources, each naming a `tool` registered in [`tools/`](../../tools/); the remaining fields are that tool's query interface (the fields its read/search call takes — keywords, channels, project, sites, paths). `github` is built in below; other tools follow their own doc.

```json
{
  "sources": [
    { "tool": "github", "repos": [ { "cli": "gh", "org": "OrgName", "repo": "repo-name", "paths": ["."] } ] },
    { "tool": "<chat>",         "channels": ["channel-name"], "keywords": ["search term"] },
    { "tool": "<issue-tracker>", "project": "PROJECT_KEY",     "keywords": ["search term"] },
    { "tool": "<blog-or-notes>", "sites": ["site.example.com"], "keywords": ["search term"] }
  ]
}
```
For a `github` source, `paths: ["."]` = fully owned (all PRs relevant); specific paths = shared repo (filter PRs to those touching owned paths).

## Edge cases

- **First run after a long gap** (window > 30 days) — note it in the PR; consider breaking collection into smaller date chunks.
- **No findings** — note it in the raw file; absence of activity is itself a signal.
- **Tool errors** — log and continue; don't abort the run.
