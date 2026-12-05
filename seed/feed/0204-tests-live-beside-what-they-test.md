---
id: 0204
title: Keep tests beside what they test, and let the unit runner discover them
date: 2026-12-05
tags: [tests, unit-tests, behavior-tests, skills, validation]
touches_invariant: true
files: [skills/exobrain-tests/unit/run.sh, skills/exobrain-tests/unit/test-unit-runner.sh, skills/exobrain-tests/unit/test-validator-checks.sh, skills/exobrain-tests/SKILL.md, skills/exobrain-ab/tests/unit/test-exobrain-ab.sh, skills/exobrain-repair-findings/tests/unit/test-findings-pending.sh, skills/exobrain-mounts/tests/behavior, skills/exobrain-mounts/tests/behavior-test-runs.md, scripts/validate-exobrain.sh, knowledge/exobrain/machinery.md, knowledge/exobrain/skills.md]
---

## Problem

The unit runner kept a hardcoded table of every harness — name, path, and what it
covers. A harness for a skill's own code sat in the suite's `unit/` beside the
framework harnesses, or lived in the skill and was reached from the table by a
`../../` path; either way the skill could not carry its tests with it, and a
harness someone dropped in a directory but forgot to register never ran, silently.
Behavior cases for a rule only one skill states sat in the suite's `cases/`, so a
pass of one vouched for the root specs instead of for that skill.

## Pattern

A test lives beside what it tests, and the runner finds it there.

- **Unit harnesses** are discovered, not registered. The runner walks its own
  `unit/` (the framework scripts' harnesses) plus every `tests/unit/` of the root,
  of a scope (a directory with an `AGENTS.md`), or of a skill (a directory under a
  `skills/`), pruning clones, scratch, caches, and generated agent surfaces. Every
  `test-<name>.sh` there is the harness `<name>`.
- **Each harness says what it covers** on a `# covers: <what it tests>` line among
  its first five; `--list` prints it with the path. The validator refuses a
  harness without one, so nothing lands that `--list` cannot describe.
- **A harness for code under one skill** moves into `<skill>/tests/unit/` (here:
  the A/B runner's and the findings detector's).
- **A behavior case for one skill** moves into `<skill>/tests/behavior/`, where
  the behavior runner already finds it and records the skill's `SKILL.md` as what
  a pass covers. A moved case that also exercises a root-spec rule lists
  `AGENTS.md` in its `meta.json` `covers`, so its pass still vouches for it. Cases
  for global specs stay in the suite's `cases/`.
- **The suite stays inside its skill.** The runners, libraries, and global cases
  remain under `skills/exobrain-tests/`, so they ship into every instance and
  always test the instance they sit in.
- `--harnesses` selects whole names only, so selecting `scope-skill` never also
  runs a harness named `scope`.

## Reference (illustration only)

```bash
# run.sh — one row per harness found
harness_dirs() {
    printf '%s\n' "$SCRIPT_DIR"
    find "$INSTANCE_DIR" \( -name .git -o -name src -o -name tmp -o -name _cache \
            -o -name node_modules -o -name .claude -o -name .agents \) -prune \
        -o -type d -path '*/tests/unit' -print \
    | while IFS= read -r d; do
        owner="$(dirname "$(dirname "$d")")"
        [[ "$owner" == "$INSTANCE_DIR" || -f "$owner/AGENTS.md" \
           || "$(basename "$(dirname "$owner")")" == skills ]] && printf '%s\n' "$d"
    done | sort
}
```

## Adapt notes

- Before switching, capture the old table's names and diff them against the new
  runner's `--list`: the same set must come back, none lost and none picked up by
  accident (a stray `tests/unit/` in a content tree or a vendored copy).
- Carry each table row's description into its harness's `# covers:` line, and fix
  the repo-root arithmetic in any harness you move (one directory deeper).
- An instance with its own harness locations (a root `tests/` tree, Python
  harnesses) extends the walk and the name pattern; keep the covers line and the
  validator check either way.
- Skill-local harnesses outside `tests/unit/` (for example a seed-only skill's
  `tests/test-*.sh`) are not discovered until moved there; moving one adds it to
  every unit run.
