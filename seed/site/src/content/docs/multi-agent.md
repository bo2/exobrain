---
title: Multi-agent
description: One repo every agent reads, in plain files you own, with no fork to keep in sync. Why adopting an exobrain creates no dependency.
---

What a bare agent learns stays in that agent's own folder on one machine. Try another agent and you start over. An exobrain is plain markdown in a git repository you own, so every agent you use reads the same thing.

## Any agent

Shared context lives in `AGENTS.md`. What applies to one agent goes in a sidecar beside it. Claude Code, Codex and OpenClaw have connectors, and anything that reads files and runs commands can use the repository. Running two agents against the same exobrain is a supported case.

## Not a fork

You do not fork this project, and you never merge from it. An agent reads the concept and builds **your** repository, with your names and your structure. It has no git remote back here.

That is the design. The template model, where you fork a starter and merge from it now and then, breaks when instances diverge, and divergence is the expected case: you renamed things, rewrote a script, dropped what you do not use.

## Adopt, do not merge

Improvements travel as patterns, not as code.

- **Each change ships as a dated note** describing a problem and a pattern. They are the [changelog](/changelog/).
- **Your agent reads the notes** and applies the ones you want: it copies files you have not changed, and rewrites the rest to fit your repository.
- **It records what you have taken,** so the next update resumes from there.

You can decline any change, and a declined one stays out of later updates. Files that are yours are never overwritten.

## No dependency

- **Nothing reports back.** No account, no service, no API key, no telemetry, no licence check. The only network use is git and the tools you choose to connect.
- **If this project stopped today,** your exobrain would work exactly as it does now. The scripts were copied into your repository at setup and are yours to edit.
- **There is nothing to export.** The files are already the artifact.

MIT licensed.

## Contributing back

A pattern can come back the same way, described generically and stripped of where it came from: no organisation names, hostnames, private repository names or usernames. A change that cannot be described without naming its origin was never shareable.

## Go deeper

[Propagation](/reference/exobrain/propagation/) in the reference.
