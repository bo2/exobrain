# Example Tool

One-line purpose — what this tool lets the agent read or do. This file is a non-functional template; copy it for a real tool, or delete it.

## At a glance
- **Prerequisites:** none
- **Platforms:** all
- **Credentials:** `EXAMPLE_TOKEN` — API token (`.env`)
- **Scripts:** none
- **Reach:** read-only
- **Use cases:** general

## Setup
1. Obtain an API token from the service.
2. Save it with `scripts/set-secret.sh EXAMPLE_TOKEN`: a hidden prompt takes the value and writes `.env` at the repo root (gitignored).

## Verify
Run the tool's read path and confirm it returns without an auth error. Replace this with a concrete command and its pass criteria.

## Troubleshooting
- **401 / auth error** — the token is missing or expired; save a new `EXAMPLE_TOKEN` as in Setup.
