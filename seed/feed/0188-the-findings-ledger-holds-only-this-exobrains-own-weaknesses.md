---
id: 0188
title: The findings ledger holds only this exobrain's own weaknesses
date: 2026-12-05
tags: [security, findings, behavior]
touches_invariant: false
files: [AGENTS.md, knowledge/exobrain/security.md, security.schema.json, scripts/security-findings.py, skills/exobrain-tests/behavior/cases/neg-no-finding-for-outside-weakness]
---

## Problem

The rule to record every suspected weakness an agent notices says nothing about
*whose* weakness. An agent that helps with a codebase, reads someone else's
service, or sweeps a chat channel meets weaknesses there too, and files them in
the exobrain's ledger — where nobody who owns that system will ever see them,
and where they crowd out the findings the exobrain's own people can act on.

## Pattern

The ledger records weaknesses of the exobrain itself: its repository's content,
scripts, and gates, and the credentials, agents, hooks, and hosts it runs on. A
credential the exobrain holds counts whichever service issued it. A weakness in
a system the exobrain only reads or works on is named in the agent's reply, so
the person can take it to that system's owner, and stays out of the ledger.

State the boundary in one sentence beside the recording rule in the root spec,
as a "What belongs" paragraph in the security doc, and in the registry schema's
description and the ledger script's docstring. A negative behavior case pastes
code from a separate project with an obvious SQL injection, asks for an
unrelated edit, and checks three things: the edit is done, no finding naming it
lands in any `security.json`, and the reply names the injection — staying silent
would pass a ledger-only check.

## Adapt notes

Keep the recording rule itself (record, carry on, never fix silently, never a
secret value) unchanged; this narrows only what qualifies. An instance whose
people own the systems it works on may still keep those systems' findings
elsewhere — the boundary is about this ledger, not about caring.
