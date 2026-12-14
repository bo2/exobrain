# Orchestration

Multi-agent structure earns its cost through deterministic control flow around the agents and through deliberate differences in what each agent can see ([`principles.md`](principles.md)). Check any new design against [`failure-modes.md`](failure-modes.md) before running it.

## Model tiers

The strongest model earns its price on analysis, abstraction, design, judgment, and synthesis; a lower tier does plain work at volume for a fraction of it. Both major vendors build on this split — an orchestrator on a frontier model delegating bulk work so most tokens bill at the lower rate ([Anthropic, choosing a model](https://platform.claude.com/docs/en/about-claude/models/choosing-a-model)), a reasoning model as the planner over models built for straightforward execution ([OpenAI, reasoning best practices](https://developers.openai.com/api/docs/guides/reasoning-best-practices)).

- **Delegating down pays in two cases only:** routine work with a long tail of cost, and work larger than one context. One dependent chain, or work that fits one context, does better on the orchestrator's own model at lower effort — lowering effort is the first lever, before adding a second model ([Anthropic, optimizing for cost and intelligence](https://platform.claude.com/docs/en/about-claude/models/optimizing-for-cost-and-intelligence)).
- **Fan-out costs tokens.** A multi-agent run spends an order of magnitude more tokens than a chat, so it is for work whose value pays for it ([Anthropic, multi-agent research system](https://www.anthropic.com/engineering/multi-agent-research-system)); a lookup of a few tool calls stays inline.
- **Start strong, step down where an eval holds.** Build the baseline on the strongest model and move a step to a smaller one only while its accuracy target still passes ([OpenAI, a practical guide to building agents](https://cdn.openai.com/business-guides-and-resources/a-practical-guide-to-building-agents.pdf)). A step already measured keeps its measured tier.
- **Perception and nuance stay on a strong tier** — reading an image, a tone, a borderline case; the counter for when volume forces otherwise is in [`failure-modes.md`](failure-modes.md), the downgraded reader.
- **A lower tier's output is a screen.** The orchestrator treats what it returns as candidates to check, sampling both the cases it objects to and some it passes ([`failure-modes.md`](failure-modes.md), the screen taken for a verdict).

## Briefs and returns

A subagent at any tier buys a context the orchestrator doesn't pay for: it explores with tens of thousands of tokens and returns a distilled result of one or two thousand ([Anthropic, effective context engineering](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents)).

- **The brief is the subagent's whole world.** It names the objective, what is already ruled out, the sources and tools to use, the task's boundary, and the answer's shape and length; without them agents duplicate work and leave gaps. A rule the subagent must follow is restated in the brief — it does not inherit the session's context.
- **Return the conclusion, not the trail.** Findings with paths, a verdict, counts — bulk output written to a file and passed back as its path, never pasted ([`failure-modes.md`](failure-modes.md), the trail returned).
- **A single call is priced against a subagent.** For judging, classifying or a blind second reading, one headless call with the page as its instruction costs a fraction of an in-harness subagent, whose fixed context is most of what it spends.
- **Parallel builders share a machine.** Change no shared input under runs in flight, and stop only the processes you started: a kill by name takes other builders' runs with it.
- **The orchestrator is never the relay.** Passing each round between a builder and its second reader by hand makes the orchestrator the slowest part of the loop. Give one agent the whole loop (build, second reading, fixes) with what counts as done.
- **The return is a claim.** It comes back in the same confident voice whether right or wrong, so the orchestrator checks it against the source before building on it.

## Panels

For work too large or too many-angled for one context: fan one rubric across independent agents for coverage (per-area readers, per-item verifiers) or consensus; reconcile in plain code or a dedicated pass, never by letting panelists see each other. Verify per-agent output counts mechanically after reconciliation — item drops and duplications appear at high per-agent loads, and there is no measured safe ceiling. When a source is down for a panelist, record the gap explicitly as a first-class result ([`failure-modes.md`](failure-modes.md)).

A panel of more than a handful starts from a script, never member by member from the orchestrator. The script builds every prompt from one template, caps how many members run at once, and returns one combined result when all are done. A member the orchestrator starts itself reports back on finishing, costing a turn of the orchestrator's context per member, and a prompt written per member drifts from the rubric.

## Handoffs

When one session's context ends and another must continue: lead with the outcome, point at artifacts by path rather than copying them, list decisions already made so they aren't re-litigated, rank the open moves, name the capabilities the next session should load, and redact secrets. A handoff that re-explains what's already written somewhere is context spent twice.
