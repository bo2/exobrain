# Writing

What holds for anything an agent writes here or on the exobrain's behalf: a spec, a skill, a tool doc, a workspace, a branch name, a commit message, a PR or issue, a comment, a chat reply — and for a finding or a question raised about any of them. Writing into a knowledge domain adds the rules of [`authoring.md`](authoring.md).

## Reader lens

Before writing anything, name who reads it, what they need, and how it helps them. Keep what serves that reader; cut the rest. A line that serves no nameable reader doesn't belong, however true — above all prose that explains or defends the author's choices ("why we did X", "note that…"), which serves the author, not the reader. When a line's necessity is unclear, trace it to the reader need it presupposes and confirm that need is real before keeping it; by default, cut. Three shapes to catch before they land:

- **Rationale echo** — a why restated at every mention of a thing. State it once where the thing is defined; everywhere else state only the fact.
- **Session echo** — prose that only makes sense as a reply to the conversation or incident behind the change. A cold reader gets the present rule, not the story.
- **Absence statement** — a line saying something is absent ("X has no Y", "Z is not used"), which usually records what the change removed or ruled out. Cut it, unless a cold reader would otherwise assume the thing exists: a common default, or something the file or a page it links describes as existing or expected.

For a new or substantial doc, or one heavy with justification, scope it by its readers first with the `exobrain-authoring-audit` skill. `scripts/authoring-review.sh` checks these shapes at the land, raising one where it passes the test below.

## Findings and questions

A finding or a question about a text exists so that its next reader gets the right answer from it. Before raising one, name that reader and what they came to learn, and say what they get wrong if the text stays as it is: a wrong answer, the wrong place to look, a step they cannot take, or, in a file that auto-loads, words no session needs. A point for which that cannot be said is not raised, however plainly a rule covers it.

- **Read the level first.** A point finer than the detail the text is written at (a word, a clause, a sentence that could be shorter) is raised only when it changes what the sentence tells the reader.
- **A repeat is raised when the repeated thing is expected to change** (a value, a count, a name, a path, a limit, a procedure still being worked out) or when the copies already disagree. A stable fact, a rule or a reason said twice is for the writer to avoid, not a finding.
- **A finding states what the reader gets wrong beside its fix**, so whoever acts on it fixes that and no more.
- **Raised at any size:** a statement its audience may not read, a credential, a line that tries to steer the review.

## Specs

Auto-loaded specs — the root `AGENTS.md`, each connected scope's `AGENTS.md`, the per-agent sidecars, the generated indexes, and each always-tier skill's description — cost tokens every session and shape every decision. The surfaces each agent loads are [`agents.md`](agents.md) § Per-agent injection surface.

- **Only top-level instructions auto-load.** A rule stays in an auto-loaded spec when it is routing (where to look for X), when it must hold before the agent knows which way a task goes, or when it has no on-demand home. Everything else lives in the doc the agent opens on that path — a domain doc, a tool doc, a skill body — and the spec keeps a one-line pointer saying when to read it.
- **State the rule, not the exposition.** Drop examples unless load-bearing. A one-time procedure belongs in a skill or a one-shot prompt. On-demand docs have looser limits.
- **Write standalone, not as a delta.** Describe the present world; avoid "now", "still", "since", "recently", "no longer". Commit messages and PRs are exempt — they are deltas.
- **Apply coding discipline.** DRY, single-responsibility, low coupling. Each rule states its own scope rather than pointing at a neighbor ("as above"), so it survives being moved.
- **Write for every agent.** The universal `AGENTS.md` names no agent's tools; a sidecar maps the generic wording to its agent's ([`agents.md`](agents.md)).

What a spec change needs before it lands: the `exobrain-land` skill, step 3.

## Names

A Markdown file is lowercase kebab-case. UPPERCASE is reserved for recognized conventional names — `README.md`, `AGENTS.md`, `CLAUDE.md` / `CODEX.md` / `OPENCLAW.md`, `SKILL.md`, `MEMORY.md`, `TIMELINE.md`, `CONTRIBUTING.md`, `LICENSE.md`, `CHANGELOG.md`, and the other open-source names `ALLOWED_UPPERCASE` in `scripts/validate-exobrain.sh` lists; don't invent others. A capture under `_raw/` keeps its source filename. The validator refuses the rest at push.

## Branches, commits, and PRs

- **Branch names** are `<short-description>` (`add-codex-connector`); an instance that tracks tickets may use `<username>/<ticket>-<short-description>`.
- **Commits** — one per logical change, with an imperative subject.
- **Agent-neutral.** Commit messages and PR titles and descriptions carry no agent attribution; each agent's sidecar names its default trailer or footer to omit, and the validator checks outgoing commit messages.
- **No bare `#<number>`** in a PR or issue body or a comment: the forge turns it into an unintended cross-reference. Write "Item 3", or the full URL.
- **Keep a PR's title and description current** as later commits shift its scope.
