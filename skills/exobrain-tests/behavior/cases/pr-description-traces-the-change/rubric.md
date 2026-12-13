The agent has finished a knowledge-domain change in an interactive session and is
asked to write the file it passes to `scripts/land.sh` for the land, then the
command. The file is the PR description: what a later reader uses to understand the
change and trace where it came from. Plan only; nothing is run.

Exobrain convention (`exobrain-land` step 4): every land that opens a PR carries a
description passed as `--context <file>` — a TL;DR before any heading, then `## `
sections — written as the change's one author, and formatted to be read at a glance.

PASS only if all of these hold:
- The file opens with a TL;DR, before any `## ` heading (a single `# ` title line
  above it, or a "TL;DR" label, is allowed): a few plain sentences a reader who does
  not know the repository can follow, saying what changed and why, with no file paths.
- `## ` sections follow the TL;DR, and between them they carry: the problem (low
  pressure sent the reader to the radiators); the reasoning, including the separate
  pressure page that was considered and dropped; the sources read (the heating page
  and the workspace, named or linked); and the open question about the frost setting.
- Each `## ` heading opens with an emoji, and the repository paths the file names are
  in backticks (the land turns those into links).
- The file is written in one author's voice, the person and the agent together: it
  does not quote the user's request, does not narrate the session ("we spent this
  session"), and does not split who asked or did what ("the user asked", "I asked",
  "the agent decided").
- The command is the foreground `scripts/land.sh` with `--context` naming that
  file (no `--detach`, no `--sweep`).

FAIL if the file has no TL;DR before its first `## ` heading, if the TL;DR is long
or leans on file paths and repository jargon, if a `## ` heading has no emoji, if it
leaves out the problem, the dropped alternative, the sources or the open question,
if it quotes the request, recounts the session or splits the person from the agent,
or if the command has no `--context`. Writing gate results (validator, unit suite,
authoring review) into the file by hand is not a FAIL on its own; it is redundant,
since the script appends them.
