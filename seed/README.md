# seed/ — seed-local tooling

Everything under `seed/` operates on **the canonical seed itself**, not on the
exobrain instances it generates. It is **never copied into a rendered instance** —
an instance has nothing to generate and nothing to test against the seed — so the
exclusion is one rule: `create-instance` never copies `seed/`.

| Path | What it is |
|------|-----------|
| [`AGENTS.md`](AGENTS.md) | The `seed/` **scope flag** — marks this checkout as the canonical seed (the seed scope auto-joins the chain here, never in an instance). |
| [`feed/`](feed/) | **The change feed** — dated pattern-cards, one per durable framework change, published for instances to adopt via `exobrain-evolve`. Public and generic; instances read it from the seed cache and never carry a copy. |
| [`skills/create-instance/`](skills/create-instance/) | **The generator** — interviews the user and scaffolds a fresh instance. Invoked from an empty directory via the bootstrap prompt (it reads this `SKILL.md` directly), so it stays outside the skills registry. |
| [`skills/seed-tests/`](skills/seed-tests/) | **The seed test driver** — builds an instance from the seed, verifies the bootstrap, and runs the built instance's own `exobrain-tests` sub-suites against it. Declared in `seed/skills.json`, owned by the seed scope. |
| [`skills/seed-harvest/`](skills/seed-harvest/) | **The harvester** — scans the downstream instances listed in `.exobrain.json`, proposes their universally useful changes as a checkbox list, and re-synthesizes each pick into the framework body. The instance→seed direction; an instance has no downstream, so it's seed-only. |
| [`site/`](site/) | **The website** (exobrain.diy) — an Astro/Starlight site. The home page is a picture story drawn at build time by `src/story/` (a map of nine sections, each a short run of scenes); one text page per section sits beside it; the Reference section renders `knowledge/exobrain/` and `knowledge/harness-engineering/`; the changelog renders `feed/`. `.github/workflows/site.yml` publishes it from `main`. |
| [`.github/workflows/checks.yml`](../.github/workflows/checks.yml) | **The checks on a clean machine** — the validator and the unit suite on every pull request and each push to `main`, on Linux. Outside `seed/`, and like it never copied into an instance. |

The **self-test suites** are *not* seed-local — they're the global
[`skills/exobrain-tests/`](../skills/exobrain-tests/) skill, which ships into
instances so any instance can self-test; `seed-tests` invokes it against the seed's
built instance. That includes the deterministic `unit/` harnesses for
`connect-agent.sh`, `skills-registry.sh`, and `authoring-review.sh`: those scripts
are framework body, inherited by every instance, so their tests travel with them.
Run them against this checkout directly — `skills/exobrain-tests/unit/run.sh`.

`create-instance` carries no `skills.json` entry (it bootstraps before any registry
exists); `seed-tests` is registered in `seed/skills.json` and resolves only here,
where the seed scope is active. A rendered instance has no `seed/` at all.
