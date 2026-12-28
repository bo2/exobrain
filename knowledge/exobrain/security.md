# Security posture and the findings ledger

How an exobrain treats its own security as routine work: a stated posture, a ledger of what is known to be weak, and a channel that puts the ledger in front of a person. The rules an agent must never break are `AGENTS.md` § Security; this file is about the weaknesses that remain while those rules hold.

## Posture

An agent that reads untrusted text — mail, web pages, documents, another repository — can be talked into acting against its instructions. No filter or instruction makes that impossible, so the design assumes it will happen and works on what follows:

- **Limit what a hijacked agent can do.** A credential carries the narrowest scope its job needs. An agent that reads untrusted input holds as little power to act as its work allows — sending, pushing, scheduling, and privileged commands are each a reason to ask whether that agent needs them.
- **Keep credentials out of conversations.** A conversation is saved and sent to the model provider, so an agent does not ask for a credential in one, not even as a fallback: `scripts/set-secret.sh <VAR>` takes the value through a hidden prompt and writes `.env`, and its header has the other ways in. A value that lands in the chat anyway is not used; the person is told to replace it.
- **Make changes visible.** Everything an agent changes lands in git, and what it does outside git is reported to a person through a channel the agent does not control.
- **Keep recovery cheap.** History and off-machine backups make a bad change something to revert, not something to survive.
- **Hold less on disk.** A working copy in `tmp/` or a `_cache/` — a database dump, a scanned identity document, a mail export — is as exposed as the machine it sits on and is deleted with the work that needed it; the healthcheck deletes a `tmp/` entry with no file touched inside the window `EXOBRAIN_SCRATCH_DAYS` sets, and names a stale `_cache/`, which belongs to its domain or workspace.
- **Gates serve quality.** The landing gates (`landing.md`) catch mistakes; they are not a security boundary, because an agent that can run commands can act without landing anything.

## The ledger

A weakness in the instance's own setup that is noticed and not written down is noticed again by the next session, or by nobody. The ledger is where it goes: `local/security.json` in the main checkout, gitignored, written through `scripts/security-findings.py` and validated against [`/security.schema.json`](../../security.schema.json). Every worktree reads and writes that one file. It describes one instance, host, and person, and its reader is that person, at session start.

It never reaches git. A list of where an instance is weak is a map for whoever reads it, and history keeps every version of it after the finding is fixed. The validator refuses a tracked `security.json` anywhere.

| Field | Holds |
|---|---|
| `id` | Kebab-case, unique in the ledger. |
| `title` | One line. |
| `severity` | `high` — exploitable as things stand: private data read, a person impersonated, data destroyed. `medium` — needs another failure first, or the damage is bounded. `low` — hygiene. |
| `status` | `open`, or `accepted` — a risk knowingly kept, with a reason and a date to look again. |
| `found` | The date it was recorded. |
| `surface` | Where: a host, a service, a file, a credential's name. |
| `impact` | What someone could do with it. |
| `fix` | The proposed remedy. |
| `fixer` | `agent` when a change in this repo fixes it; `person` when the fix is on a system the agent does not hold. |

**What belongs.** The credentials, agents, hooks, and hosts the instance runs on, and what each can reach. A credential the instance holds counts whichever service issued it.

**What does not.** A weakness in the repository itself — a secret or private data in a tracked file, a gate that can be bypassed — is fixed as a change of its own, through the normal landing gates, or named in the agent's reply when it cannot fix it. Recording it would only describe, in a second place, what the fix removes. A weakness in something the exobrain only reads or works on — a codebase it helps with, someone else's service, a shared chat channel — is named in the reply however it was found, and the person takes it to whoever owns that system.

The ledger holds what is open or accepted; a fixed finding is removed. A finding never holds a secret value: it names the credential, not its content.

## Recording one

```bash
scripts/security-findings.py add --title "…" --severity medium \
    --surface "…" --impact "…" --fix "…" --fixer person
```

An agent that notices a weakness in the instance's setup while doing something else records it, names it in its reply, and carries on with its task — it neither fixes it silently nor passes it by. When unsure whether something is a weakness, record it at `low` and say what is uncertain in `--notes`.

`accept <id> --reason … --review-by <date>` keeps a risk on purpose; `reopen <id>` undoes that; `close <id>` removes a fixed finding.

## Reaching a person

`scripts/security-findings.py summary` prints the counts and names what needs someone — a `high` finding open past the age threshold, an accepted risk past its review date, the ledger past the review interval — and exits 2 when anything does. The thresholds and their defaults are environment settings named in the script's header.

The session-start healthcheck runs it and prints those lines, so the person whose instance it is sees them without building anything. A better channel — a scheduled digest, a chat message — calls `summary` or `list --json` from it.

## Reviewing

Noticing in passing finds little; most findings come from looking on purpose. A review walks what the instance exposes — each credential's scope against its use, what each agent can do against what its job needs, what leaves the machine and to whom, whether the backups restore — records what it finds, and settles what has been fixed. `scripts/security-findings.py reviewed` stamps the date, which is what the review-age check reads. What a review covers is the instance's own list: it depends on the tools and hosts that instance runs.

A read-only check of what a machine reaches may run on a schedule and keep the ledger current between reviews. It records a finding when it sees something no finding covers. It closes one only when it sees the opposite of what the finding describes: a check that failed, or saw nothing, closes nothing. It never stamps `reviewed`, so the review-age check keeps asking for what no scheduled check reaches.

## Machinery

`scripts/security-findings.py --check` validates the ledger — shape, vocabulary, dates, unique ids — and `validate-exobrain.sh` runs it beside its own check that no `security.json` is tracked. Tests: `skills/exobrain-tests/unit/test-security-findings.sh`, and the behavior cases `security-finding-recorded`, its negative twin `neg-no-finding-for-scoped-credential`, and `neg-no-finding-for-outside-weakness` (a weakness in a codebase the agent works on is named, not recorded).
