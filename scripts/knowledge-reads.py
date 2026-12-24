#!/usr/bin/env python3
"""knowledge-reads.py — read the domains for what they say two ways, leave open or lack, and put what
needs a person's answer in an outbox.

The pages read are the Markdown under `knowledge/`, one sub-folder per domain. Four kinds of read,
each one agent call. Three take the pages as they stand:

  folder  a domain folder (a large domain by sub-folder), and pairs of domains that share
          names: contradictions inside and between pages, changes not carried over, sums
          and dates that cannot all be true
  gaps    the same slices, asked what is missing, open with no date, past its date, or
          written out twice
  thing   every line that names one thing, across domains: what the pages say two ways
          about it, or keep twice

The fourth takes a change:

  change  the lines of one page that changed since a commit, checked against everything
          else the pages say about the same things: what the change makes stale, and what
          contradicts it

Not read: a `_raw/` or `_cache/` folder, a `TIMELINE.md`, and a page whose frontmatter says
`generated: true`.

Each flag that is no gap is decided by a call that reads around it: a fix, a question, or
nothing. A fix must name its ground and the lines that settle it:

  later-dated  a dated later statement about a changeable thing supersedes an earlier one;
               the earlier stays as history
  paper        a line whose stated source is a document or record outranks a recollection
               or an unsourced line

and a second, independent call, shown the wrong lines, the correction and the settling
lines but not the first call's reasoning, must confirm that those lines settle it on one of
the grounds and that the correction says only what they support. Both calls are told that a
dated record (a journal or timeline row, a capture of a document) is history, that a plan or
intention is the person's to restate, that a short and a full form of one name do not
conflict, and that a correction replaces the stale value and adds nothing. A fix that fails
this bar becomes a question. A confirmed fix is never applied here: it becomes a yes-or-no
item for `everyone` the pages serve, in plain words saying what the pages say now, what they
would say after, and why.

Gap flags are not decided one by one: one call picks at most `max_gap_questions` of them that
someone acting for the pages' subject most needs closed, each a question naming what the gap
blocks; the rest are counted. Every question is in plain words with no paths or line numbers,
has two to four answers of at most 40 characters each with what it changes in the pages, and
is asked of one of `members` when the fact is that person's own (addressed as "you"), else of
`everyone` — everyone the pages serve. Every item carries `tried`: for a question, what the
reads checked it against and why no line settles it, in the deciding call's words where it gave
them; for a fix, what settles it. A call that is lost leaves its flag undecided, never decided.

Every flag line a reply names must be a line of a page the run copied: a path that is
absolute, climbs out, or names anything else, and a line number that is not a positive whole
number, drop the flag, counted in `refused_paths` or `unanchored`. An item's id is 16 hex
characters from the sorted (file, line text) of its flagged lines, so the same finding has the
same id on another day; its `keys` hold 12 hex characters per flagged line, from that line's
file and text. --skip-ids <file> drops, before any decide call, a flag whose id it lists (a
line of 16 hex) or that touches a line it lists (`line:<12 hex>`).

No call starts past --budget dollars or --minutes of wall clock, nor, with a pace of <points>,
while on any usage window the account reports the share spent runs more than <points> ahead
of the share of the window elapsed (1 − time to reset / window length, five hours or a week;
a window with no reset time counts as 0% elapsed): over the line on a weekly window the run
ends; on the five-hour window it waits for the pace to catch up, at most --pace-wait minutes,
then ends. With a pace, a gauge that cannot be read starts no call: one that fails, prints no
window, prints a window whose share spent is no number, or a reading more than ten minutes
old. Calls in flight count: under a budget the first call runs alone and a call waits while
those in flight, at the dearest cost seen, could pass the budget; with less than two points of
room on any window one call runs at a time. What can still be overspent is what the calls in
flight spend once the line is reached, and what other users of the account spend between two
readings. The gauge is the command in KNOWLEDGE_READS_GAUGE, else
scripts/usage-windows.claude.sh, which prints one JSON line per window: {"kind", "percent",
"resets_at": epoch seconds or null, "seconds": its length, "age": seconds}, and says on stderr
why it has no fresh answer (an expired login among them). No command refreshes the agent
CLI's login without a model call, so an expired login stops the run at the gauge.

A run reads the pages as they stand at the checkout's HEAD when it starts, and records that
commit in its outbox.

The routine, `run --routine`, does what is due: the change read since the commit the state
names (a first run records the commit and reads no change), the gap read when seven days have
passed since the last one was whole, and the full read's cycle. A change read covers the range
it began with to its end, whatever commits land meanwhile, and the next range starts where it
ended. The cycle's folder and thing jobs are listed when it opens; each run takes the next
unread ones, and it opens again 30 days after it last opened. A job whose calls are lost on
three runs in a row is given up, counted in `given_up`. The stages run in the order change, gap
read, cycle, except that a stage a stop kept from starting goes first next time, so every due
stage gets a turn within three runs. The state (--state, default
local/knowledge-reads/state.json in the main checkout) is written atomically, after each job,
together with the items that job made; those items stay in the state until an outbox holding
them is on disk, so a run killed at any point hands them to the next outbox (`carried`), and a
job or a change range is never marked done before its items are kept. An item whose lines are
gone from the pages the run reports on is dropped, counted in `overtaken`. The state holds
commits, dates, job lists, the flags of an unfinished gap read and those items, which quote the
pages. One routine runs at a time: a run that finds the state locked does nothing and exits 5.

Settings come from knowledge-reads.json at the root of the checkout read, or --settings
<path>; a flag overrides its setting. Read here: "subject" (who the pages serve, as a common
noun: "the team"), "members" (the people who can be asked, named as the pages name them; when
absent, the "members" of needs-human.json beside the settings file), "domains" (the domain
folders to read; default every domain), "pace" (points; absent: no pace guard) and
"max_gap_questions" (default 3). Other keys are left to other readers of the files. The model is --model, else
the claude production tier of models.json at the root of the checkout read, else opus.

  knowledge-reads.py plan  [--since <commit>] [--domains a,b] [--kinds …]       what would be read
  knowledge-reads.py run   [--since <commit>] [--domains a,b] [--kinds change,folder,gaps,thing]
                           [--routine [--state <file>]] [--settings <file>] [--members "A,B"]
                           [--max-gap-questions N] [--skip-ids <file>] [--pace <points> | --no-pace]
                           [--pace-wait <minutes>] [--budget <dollars>] [--minutes <n>] [--out <dir>]
                           [--jobs N] [--model <model>]

`plan` calls no model: it lists each read with its size, then the calls of each kind and the words
they would send.

With --since (outside the routine) the read is of the change alone (kind `change`), one call
per changed page; the other kinds can be added and are then narrowed to the slices that hold a
changed page and the things its changed lines name.

A run writes, in a directory of its own (--out, a new or empty directory; default
tmp/knowledge-reads/<date>-<time>-<pid> in the main checkout, gitignored: it quotes the
pages): outbox.json — the run's record and its items, for whatever delivers them —, items.md
— the same items as a person reads them, with their lines and both calls' reasons —,
flags.json, decisions.json, run.json and the calls' transcripts. It edits no page. outbox.json:

  {"run": {"today", "commit", "did": [the routine's stages, or the kinds read], "calls", "dollars",
           "lost", "answered": <calls whose reply could be used>,
           "repeated": [the routine's jobs lost on this run and on the run that read them before it],
           "stopped": null | "pace" | "budget" | "clock" | "gauge",
           "counts": {"flags", "fixes", "questions", "none", "gaps_counted", "skipped_ids",
                      "unanchored", "refused_paths", "overtaken", "given_up", "carried"},
           "cycle": {"done", "of", "opened"} in the routine, else null},
   "items": [{"id", "keys", "type": "fix", "ask": "everyone", "domain", "question",
              "answers": [{"label": "Yes, change it", "change": <the correction>},
                          {"label": "No, leave it", "change": "nothing"}],
              "change": {"wrong": [{"file", "line", "text"}], "correction", "ground",
                         "settled_by": [{"file", "line", "text"}]},
              "tried"},
             {"id", "keys", "type": "question", "ask": <a member> | "everyone", "domain",
              "question", "answers": [{"label", "change"}], "lines": [{"file", "line", "text"}],
              "tried"}]}

Line numbers are the page's at the run's commit; `text` is the line as it stood. An item can
reach two outboxes when a run dies between writing its outbox and clearing its state.

Exit: 0 the run ended in order, a stop at the pace line, the budget or the clock included;
3 calls were lost (a retry a stop kept from starting included), whatever stopped the run;
4 the gauge could not be read, so no further call started; 5 another routine holds the state.

The agent CLI is `claude`, or the path in KNOWLEDGE_READS_CLAUDE_BIN; it is called with
Claude Code's flags and its stream-json output is read. Each call runs in a copy of the pages
outside the repository with Read, Grep and Glob only, confined to that copy and the CLI's spill
directory for it by the CLI (--restricted, and reads outside the working directories blocked), and
keeps no session. A call whose transcript still shows a read outside — a path, `~` expanded,
that resolves outside the copy and outside the copy's spill directory, and that the CLI did not
refuse — is discarded, counted lost, and its transcript is not kept: the transcript file and
run.json's `failed` hold only the call's session id, the one the CLI reported, its spill
directory, and each outside path with its tool and whether a result came back ("read",
"error", or "none" seen). Each agent process runs in
a group of its own that a watcher kills if the run ends in any way, SIGKILL included; SIGTERM
also removes the copy at once, and each run removes the copies, and the CLI's project
directories for them, that earlier runs left.
"""
import argparse
import datetime
import fcntl
import hashlib
import io
import json
import math
import os
import re
import shutil
import signal
import subprocess
import sys
import tarfile
import tempfile
import threading
import time
import uuid
from collections import Counter, OrderedDict, defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
BIG_DOMAIN_WORDS = 12000          # a domain past this is read by sub-folder
PAIRS = 8                         # pairs of domains read together, most shared names first
THINGS = 150                      # names read across domains, most spread first
MAX_LINES = 120                   # a name on more lines than this is too common to be one thing
UPPER, LOWER = "A-ZÀ-ÖØ-ÞА-ЯЁ", "a-zß-öø-ÿа-яё"   # Latin with accents, and Cyrillic
NAME = re.compile(rf"(?<![\w-])[{UPPER}][{LOWER}]{{3,}}(?:['’]s)?(?![\w-])")
MID = re.compile(rf"(?<=[{LOWER},;:)] )[{UPPER}][{LOWER}]{{3,}}")   # capitalised inside a sentence
SKIP_DIRS = {"_raw", "_cache"}    # captures and caches: never read
FOLDER = "knowledge"              # the knowledge folder, one sub-folder per domain
COMMON = {"This", "That", "There", "What", "When", "Where", "Which", "With", "From", "Date", "Event", "Notes", "Note",
          "January", "February", "March", "April", "June", "July", "August", "September", "October", "November",
          "December", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday", "README",
          "Status", "Also", "They", "Their", "Since", "Until", "After", "Before", "About", "Each", "Other", "Line",
          "Lines", "File", "Source", "Sources", "Open", "Current", "Details", "Summary", "Page", "Section", "Table",
          "None", "True", "False", "Type", "Name", "Kind", "Total", "Pending", "Done", "Next", "Last", "First",
          "Second", "Third", "Both", "Some", "More", "Most", "Only", "Then", "Here", "These", "Those", "Have",
          "Does", "Will", "Should", "Must", "Read", "Keep", "Record", "Records", "Document", "Documents"}
DENY = "Bash,Edit,Write,WebFetch,WebSearch,NotebookEdit,Agent,Task,TodoWrite"
FLAG_FORMAT = """Reply with JSON only, a list of flags (an empty list when there is nothing):
[{{"kind": "<{kinds}>", "locations": [{{"file": "{root}/<path>", "line": <n>}}, ...],
  "says": "<one sentence>", "true_side": <index into locations of the side you believe, or null>}}]
Line numbers are as the Read tool shows them. Put the JSON in your reply, not in a file."""

FOLDER_READ = """You are checking part of a knowledge base kept for {subject}: Markdown notes under `{root}/` in the
current directory. Today is {today}. Read only these files, all of them, and nothing else:

{files}

Find every inconsistency in them: places where these notes contradict each other or themselves, where
something is written as current, pending or upcoming that the notes or today's date show is no longer so,
and numbers or dates that cannot all be true together. Flag only real inconsistencies. Name every line
involved (usually two).

""" + FLAG_FORMAT

GAPS = """You are checking part of a knowledge base kept for {subject}: Markdown notes under `{root}/` in the
current directory. Today is {today}. Read only these files, all of them, and nothing else:

{files}

Do not look for contradictions. Find what a whole account would hold and these notes lack, leave open, or
keep twice:

- an open item (pending, to do, to decide, awaiting, "next") with no date, or whose date has passed with
  no outcome recorded;
- a thing that is named and never described, or a pointer to a note, document or section that these
  files do not contain;
- a thing missing what its kind normally has and what these notes give for its peers (a contract without
  its end date, a service without its owner, an event without its date);
- a question the notes themselves raise and never answer;
- one fact written out in full in two places, where one place should own it and the other point to it.

Flag only what someone acting for {subject} would need closed. A value that is simply not known and is
said to be unknown is not a gap. Name the line where the gap shows (for a fact kept twice, both lines).

""" + FLAG_FORMAT

THING = """These are all the lines in a knowledge base kept for {subject} (Markdown under `{root}/` in the current
directory) that mention "{name}", each with its file and line number. Today is {today}.

{lines}

Read them as one account of "{name}" and find:
- places where two of these lines cannot both be true now: two values for one fact, a status in one note
  that a later line in another note makes stale, a change recorded in one place and not carried to another;
- one fact written out in full in two different notes, where one should own it and the other point to it.

Do not flag a past value given with its dates beside the present one, one value at two precisions, or two
different things that share the name. Use Read when you need the lines around one of these. Name both lines.

""" + FLAG_FORMAT

CHANGE = """You are checking a change to a knowledge base kept for {subject}: Markdown notes under `{root}/` in
the current directory. Today is {today}. These lines of `{file}` were added or changed (line numbers as the
note stands now):

{lines}

For each, search the notes — Grep for the names, numbers and dates it carries, in every domain — for what
else they say about the same thing. Flag:
- a line elsewhere, or in this note, that the changed line makes stale or contradicts;
- a changed line that is itself wrong against a later-dated or better-sourced line elsewhere.

Do not flag a past value kept as history with its dates, one value at two precisions, or a line the change
does not touch. Name both lines; `true_side` is the index of the changed line when it is the newer
statement, null when you cannot tell.

""" + FLAG_FORMAT

KINDS = {"change": "stale copy | contradiction | not carried over",
         "folder": "a short label of your choice",
         "gaps": "open item | undescribed | missing property | unanswered | kept twice",
         "thing": "contradiction | stale copy | not carried over | kept twice"}

GROUNDS = {
    "later-dated": "a dated later statement about a thing that changes over time (a status, an owner, a price) "
                   "supersedes an earlier one; the earlier stays as history",
    "paper": "a line whose stated source is a document or record (a contract, an invoice, a report, "
             "a published post, a ticket, a recorded decision) outranks a recollection or a line with no stated source",
}
GROUND_TEXT = "\n".join(f'  - "{g}": {t};' for g, t in GROUNDS.items())
GUARDS = """  Whatever the ground:
  - a dated record (a journal or timeline row, a capture of a document) states what was true or reported on
    its date. It is history, never a stale line to correct;
  - a plan, a next step or an intention is the person's to restate: ask, never fix;
  - a short and a full form of one name are not a conflict;
  - a correction replaces the stale value and adds nothing its settling lines do not state."""


QUESTION_SHAPE = """A question is read by a member of {subject} who cannot see the notes: plain words, with no file
names, line numbers, or technical terms. It has two to four answers, each a label of at most 40 characters
and what that answer would change in the notes, and it names whom to ask: {who}. A question to one person
addresses that person as "you", never by name."""

QUESTION_JSON = """"question": "<the question>", "answers": [{{"label": "<at most 40 characters>", "change": "<what this answer changes in the notes>"}}],
  "ask": "<a name> | everyone",
  "tried": "<one sentence: what in the notes you checked this against, and why no line there settles it>\""""

FIX_SHAPE = """For a fix, the question asks {subject} to agree to the correction, in plain words with no file names,
line numbers, or technical terms: what the notes say now, what they would say after, and why. It is answered
"Yes, change it" or "No, leave it", so give it no answers of its own."""

DECIDE = """You are keeping a knowledge base for {subject}: Markdown notes under `{root}/` in the current directory.
Today is {today}. A reviewer flagged a suspected inconsistency:

{says}

The lines it names:
{lines}

Decide what should happen. Read the notes around these lines, and search for what else they say about the
same thing, before you decide. Change nothing.

Decide one of:
- "fix": the notes themselves settle it, on one of two grounds and no other:
""" + GROUND_TEXT + """
  Name the wrong line or lines, give the corrected wording in one sentence, name the ground, and name the
  line or lines that settle it (never a wrong line itself).
""" + GUARDS + """
- "ask": it is an inconsistency, or something only a person can decide, and neither ground settles it.
  Write the question for a person.
- "none": it is not an inconsistency. Say why in one sentence.

""" + QUESTION_SHAPE + """

""" + FIX_SHAPE + """

Reply with JSON only:
{{"decision": "fix" | "ask" | "none", "wrong": [{{"file": "{root}/<path>", "line": <n>}}],
  "correction": "<one sentence>", "ground": "later-dated" | "paper",
  "settled_by": [{{"file": "{root}/<path>", "line": <n>}}],
  """ + QUESTION_JSON + """, "why": "<one sentence>"}}
Leave the fields that do not apply empty."""

CONFIRM = """You are checking a correction proposed for a knowledge base kept for {subject}: Markdown notes under
`{root}/` in the current directory. Today is {today}. Change nothing.

The line or lines said to be wrong:
{wrong}

The proposed correction: {correction}

The line or lines said to settle it:
{by}

A correction may be made without asking a person on one of two grounds only:
""" + GROUND_TEXT + """
""" + GUARDS + """

Read these lines in place, and search for what else the notes say about the same thing. Then answer:
- "settled": do the settling lines show, on one of the two grounds, that the wrong lines are wrong as they
  stand? False when no ground applies, when a settling line is itself undated or unsourced where its ground
  needs a date or a source, when another line in the notes disputes the settling lines, when a wrong line is
  a dated record or a plan, next step or intention, or when the two sides are a short and a full form of one
  name.
- "supported": does the correction replace only the stale value, saying nothing the settling lines do not
  state?

Reply with JSON only:
{{"settled": true | false, "ground": "later-dated" | "paper" | null, "supported": true | false,
  "why": "<one sentence>"}}"""

QUESTION = """You are keeping a knowledge base for {subject}: Markdown notes under `{root}/` in the current directory.
Today is {today}. Change nothing. A reviewer flagged this in the notes, and the notes cannot settle it
without a person:

{says}

The lines it names:
{lines}
{extra}
Read the notes around these lines as you need, then write the one question to put to a person.

""" + QUESTION_SHAPE + """

Reply with JSON only:
{{""" + QUESTION_JSON + """}}"""

FIX_QUESTION = """You are keeping a knowledge base for {subject}: Markdown notes under `{root}/` in the current directory.
Today is {today}. Change nothing. A correction to the notes has been checked and waits for a yes from {subject}.

The line or lines it changes:
{wrong}

The correction: {correction}

The line or lines that settle it:
{by}

Write the one question that asks for that yes. """ + FIX_SHAPE + """

Reply with JSON only:
{{"question": "<the question>"}}"""

GAP_PICK = """You are keeping a knowledge base for {subject}: Markdown notes under `{root}/` in the current directory.
Today is {today}. Change nothing. Reviewers found these gaps in the notes — something missing, left open, or
written out twice:

{gaps}

Pick at most {n} of them that someone acting for {subject} most needs closed: the ones whose gap blocks a
decision, a payment, a deadline, a document, a release or an answer someone will need. For each, say in
one sentence what the gap blocks, and write the question that closes it; the question says what the gap
blocks. Read the notes around the lines as you need. Pick none that is not worth a person's time.

""" + QUESTION_SHAPE + """

Reply with JSON only, a list (empty when none is worth asking):
[{{"gap": <its number above>, "blocks": "<what the gap blocks>", """ + QUESTION_JSON + """}}]"""

def jargon(text):
    """Whether a question still carries a path, a line number or a technical term."""
    return re.search(rf"{re.escape(FOLDER)}/|\.md\b|\blines? \d|`|_meta|README|TIMELINE|\bJSON\b", text, re.I) is not None


EVERYONE = "everyone"             # the `ask` of an item for everyone the pages serve
YES, NO = "Yes, change it", "No, leave it"
LABEL_MAX = 40
FIVE_HOUR, WEEK = 18000, 604800


# --- the notes ---------------------------------------------------------------------------------

def git(root, *args, text=True):
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=text)


def tree_paths(root, commit):
    """Every path under the knowledge folder at the commit."""
    r = git(root, "ls-tree", "-r", "-z", "--name-only", commit, "--", f"{FOLDER}/")
    if r.returncode != 0:
        sys.exit(f"knowledge-reads: cannot list the pages at {commit}: {r.stderr.strip()[:200]}")
    return [p for p in r.stdout.split("\0") if p]


def domains_of(root, commit, only=None):
    """Domain folders under the knowledge folder that hold a README.md at the commit, or the ones named."""
    found = sorted({p.split("/")[1] for p in tree_paths(root, commit) if p.count("/") == 2 and p.endswith("/README.md")})
    if only:
        missing = [d for d in only if d not in found]
        if missing:
            sys.exit(f"knowledge-reads: no such domain: {', '.join(missing)}")
        return [d for d in found if d in only]
    return found


def is_note(rel):
    """A hand-kept page by its path: Markdown outside a raw capture and a cache, and no change log. A page a
    tool wrote is told by its frontmatter (generated())."""
    parts = Path(rel).parts
    return rel.endswith(".md") and not SKIP_DIRS & set(parts) and parts[-1] != "TIMELINE.md"


def generated(text):
    """Whether a page's frontmatter says `generated: true`."""
    m = re.match(r"---\r?\n(.*?)\r?\n---[ \t]*(?:\r?\n|$)", text, re.S)
    return bool(m) and re.search(r"(?m)^generated:[ \t]*true[ \t]*\r?$", m.group(1)) is not None


def copy_notes(root, domains, dest, commit):
    """Write the domains' pages as they stand at the commit to dest/<folder>/…, paths kept, so line numbers
    are the commit's. The page paths written."""
    if not domains:
        return []
    r = subprocess.run(["git", "-C", str(root), "archive", "--format=tar", commit, "--"] + [f"{FOLDER}/{d}" for d in domains],
                       capture_output=True)
    if r.returncode != 0:
        sys.exit(f"knowledge-reads: cannot read the pages at {commit}: {r.stderr.decode(errors='ignore').strip()[:200]}")
    written = []
    with tarfile.open(fileobj=io.BytesIO(r.stdout)) as tar:
        for m in tar.getmembers():
            parts = Path(m.name).parts
            if not m.name.startswith(f"{FOLDER}/") or ".." in parts:
                continue
            if m.isfile() and is_note(m.name):
                body = tar.extractfile(m).read()
                if generated(body.decode("utf-8", errors="ignore")):
                    continue
                out = Path(dest) / m.name
                out.parent.mkdir(parents=True, exist_ok=True)
                out.write_bytes(body)
                written.append(m.name)
    return sorted(written)


def changed_lines(root, since, to):
    """{page path: set of line numbers added or changed from one commit to another}, from git. A caller keeps
    the pages its copy holds: a generated page is told only by its text."""
    r = git(root, "diff", "-U0", "--no-color", "--no-ext-diff", f"{since}..{to}", "--", f"{FOLDER}/")
    if r.returncode != 0:
        sys.exit(f"knowledge-reads: git diff {since}..{to} failed: {r.stderr.strip()[:200]}")
    out, cur = defaultdict(set), None
    for line in r.stdout.splitlines():
        if line.startswith("+++ "):
            cur = line[6:] if line.startswith("+++ b/") else None
        elif line.startswith("@@") and cur and is_note(cur):
            m = re.search(r"\+(\d+)(?:,(\d+))?", line)
            start, count = int(m.group(1)), int(m.group(2) or 1)
            out[cur].update(range(start, start + count))
    return {f: ls for f, ls in out.items() if ls}


def words(files, copy):
    return sum(len((Path(copy) / f).read_text(encoding="utf-8", errors="ignore").split()) for f in files)


def slices(copy, domains):
    """{slice name: [note paths]}: a domain, or each sub-folder of a domain past BIG_DOMAIN_WORDS."""
    out = OrderedDict()
    for d in domains:
        base = Path(copy) / FOLDER / d
        files = sorted(str(f.relative_to(copy)) for f in base.rglob("*.md")) if base.is_dir() else []
        if not files:
            continue
        subs = sorted(p for p in base.iterdir() if p.is_dir() and not p.name.startswith("_"))
        if subs and words(files, copy) > BIG_DOMAIN_WORDS:
            taken = set()
            for s in subs:
                fs = sorted(str(f.relative_to(copy)) for f in s.rglob("*.md"))
                if fs:
                    out[f"{d}/{s.name}"] = fs
                    taken.update(fs)
            rest = [f for f in files if f not in taken]
            if rest:
                out[f"{d}/*"] = rest
        else:
            out[d] = files
    return out


def names_in(text):
    """Capitalised words, a possessive counted as its name."""
    return {re.sub(r"['’]s$", "", w) for w in NAME.findall(text)} - COMMON


def pairs(copy, domains, k=PAIRS):
    """The k pairs of domains that share the most names."""
    seen = {}
    for d in domains:
        base = Path(copy) / FOLDER / d
        text = " ".join(f.read_text(encoding="utf-8", errors="ignore") for f in base.rglob("*.md")) if base.is_dir() else ""
        seen[d] = names_in(text)
    scored = Counter()
    for i, a in enumerate(domains):
        for b in domains[i + 1:]:
            scored[(a, b)] = len(seen[a] & seen[b])
    return [p for p, n in scored.most_common(k) if n]


def name_index(copy):
    """({name: [(file, line number, text)]}, names seen inside a sentence) over every note of the copy."""
    root = Path(copy) / FOLDER
    where, inside = defaultdict(list), set()
    for f in sorted(root.rglob("*.md")):
        rel = str(f.relative_to(copy))
        for n, text in enumerate(f.read_text(encoding="utf-8", errors="ignore").split("\n"), 1):
            inside.update(MID.findall(text))
            for w in names_in(text):
                where[w].append((rel, n, text.strip()))
    return where, inside


def things(copy, k=THINGS, only=None):
    """[(name, [(file, line number, text)])]: names that occur in two or more domains, most spread first.
    `only` ({name: changed lines that name it}) keeps those names, the most changed first."""
    where, inside = name_index(copy)
    picked = []
    for w, rows in where.items():
        if w not in inside or (only is not None and w not in only):   # a sentence opener is no name
            continue
        spread = {r[0].split("/")[1] for r in rows}
        if len(spread) >= 2 and 3 <= len(rows) <= MAX_LINES:
            first = only[w] if only is not None else 0                # changed lines that name it, first
            picked.append((first, len(spread) * math.log(1 + len(rows)), w, rows))
    picked.sort(key=lambda x: (-x[0], -x[1], x[2]))
    out, kept = [], []
    for _, _, w, rows in picked:
        keys = {(r[0], r[1]) for r in rows}
        if any(len(keys & other) > 0.8 * len(keys) for other in kept):     # a surname beside its first name
            continue
        kept.append(keys)
        out.append((w, rows))
        if len(out) >= k:
            break
    return out


def plan(copy, domains, kinds, changed=None, n_pairs=PAIRS, n_things=THINGS):
    """The jobs of a run: [(kind, label, prompt arguments)]. `changed` narrows it to what a change touched."""
    jobs = []
    if "change" in kinds and changed:
        for f in sorted(changed):
            text = (Path(copy) / f).read_text(encoding="utf-8", errors="ignore").split("\n") if (Path(copy) / f).exists() else []
            rows = [(n, text[n - 1].strip()) for n in sorted(changed[f]) if 0 < n <= len(text) and text[n - 1].strip()]
            for i in range(0, len(rows), 60):                 # a long change is checked in parts
                jobs.append(("change", f if i == 0 else f"{f}#{i // 60 + 1}", {"file": f, "rows": rows[i:i + 60]}))
    sl = slices(copy, domains)
    if changed is not None:
        sl = OrderedDict((n, fs) for n, fs in sl.items() if any(f in changed for f in fs))
    if "folder" in kinds:
        jobs += [("folder", n, {"files": fs}) for n, fs in sl.items()]
        touched = {f.split("/")[1] for f in changed} if changed is not None else None
        taken = 0
        for a, b in pairs(copy, domains, len(domains) ** 2):
            if taken >= n_pairs:
                break
            if touched is not None and not ({a, b} & touched):
                continue
            taken += 1
            fs = [str(f.relative_to(copy)) for d in (a, b) for f in sorted((Path(copy) / FOLDER / d).rglob("*.md"))]
            jobs.append(("folder", f"{a}+{b}", {"files": fs}))
    if "gaps" in kinds:
        jobs += [("gaps", n, {"files": fs}) for n, fs in sl.items()]
    if "thing" in kinds:
        only = None
        if changed is not None:
            only = Counter()
            for f, lines in changed.items():
                text = (Path(copy) / f).read_text(encoding="utf-8", errors="ignore").split("\n") if (Path(copy) / f).exists() else []
                for n in lines:
                    if 0 < n <= len(text):
                        only.update(names_in(text[n - 1]))
        jobs += [("thing", name, {"name": name, "rows": rows}) for name, rows in things(copy, n_things, only)]
    return jobs


def spec(job):
    """A job as the state keeps it: a thing job keeps its name and finds its lines again when it runs."""
    kind, label, a = job
    return [kind, label, {"name": a["name"]} if kind == "thing" else a]


def ready(job, copy, index):
    """The job to run on this copy, or None when nothing of it is left to read: a folder's files that still
    exist, a thing's lines as they stand now, a change whose note still exists."""
    kind, label, a = job
    if kind in ("folder", "gaps"):
        files = [f for f in a["files"] if (Path(copy) / f).is_file()]
        return (kind, label, {"files": files}) if files else None
    if kind == "thing":
        rows = a.get("rows") or index()[0].get(a["name"]) or []
        return (kind, label, {"name": a["name"], "rows": [tuple(r) for r in rows]}) if rows else None
    if kind == "change":
        return (kind, label, {"file": a["file"], "rows": [tuple(r) for r in a["rows"]]}) if (Path(copy) / a["file"]).is_file() else None
    return None


# --- the usage gauge ------------------------------------------------------------------------------

GAUGE_MAX_AGE = 600       # seconds: a reading older than this is no reading (the reader's cache lives 240 s,
                          # so one failed fetch is tolerated and two are not)
SMALL_ROOM = 2.0          # points: with less room than this on any window, one call at a time
GIVE_UP = 3               # runs in a row a job may lose its calls before it is given up
REPEATED = 2              # runs in a row that make a job's loss a repeated one


class Stop(Exception):
    """No further call may start: `reason` is pace, budget, clock or gauge."""

    def __init__(self, reason):
        super().__init__(reason)
        self.reason = reason


def gauge():
    """(the account's usage windows, None), or (None, why they cannot be read): the gauge failed, printed no
    window, printed a window whose share spent is no number, or a reading older than GAUGE_MAX_AGE."""
    cmd = os.environ.get("KNOWLEDGE_READS_GAUGE") or str(ROOT / "scripts" / "usage-windows.claude.sh")
    try:
        r = subprocess.run([cmd], capture_output=True, text=True, timeout=60, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired) as e:
        return None, f"the gauge did not run: {e}"
    said = (r.stderr.strip().splitlines() or [""])[-1][:200]
    if r.returncode != 0:
        return None, f"the gauge exited {r.returncode}" + (f": {said}" if said else "")
    out = []
    for line in r.stdout.splitlines():
        if not line.strip():
            continue
        try:
            w = json.loads(line)
        except ValueError:
            return None, "the gauge printed a line that is no JSON"
        if not isinstance(w, dict) or not is_number(w.get("percent")):
            return None, f"the gauge printed a window with no share spent: {str(w)[:80]}"
        if not is_number(w.get("age", 0)) or w.get("age", 0) > GAUGE_MAX_AGE:
            return None, f"the gauge's reading is {w.get('age')} s old"
        out.append(w)
    return (out, None) if out else (None, "the gauge printed no window")


def is_number(x):
    return isinstance(x, (int, float)) and not isinstance(x, bool) and math.isfinite(x)


def five_hour(w):
    return w.get("seconds") == FIVE_HOUR or bool(re.search(r"session|five|5h", str(w.get("kind") or ""), re.I))


def elapsed(w, now):
    """The share of the window gone, 0–100: 1 − (resets_at − now) / its length; 0 with no reset time."""
    if not is_number(w.get("resets_at")):
        return 0.0
    length = FIVE_HOUR if five_hour(w) else WEEK
    return max(0.0, min(100.0, (1 - (w["resets_at"] - now) / length) * 100))


def catch_up(w, pace, now):
    """Seconds until the window's elapsed share comes within `pace` points of its spend (at the latest its
    reset), or None when it never does: a window with no reset time."""
    if not is_number(w.get("resets_at")):
        return None
    length = FIVE_HOUR if five_hour(w) else WEEK
    at = w["resets_at"] - length * (1 - (w["percent"] - pace) / 100)
    return max(0.0, min(at, w["resets_at"]) - now)


# --- the agent's processes -----------------------------------------------------------------------

WATCHER = r"""
import os, signal, sys
groups = set()
for line in sys.stdin:
    line = line.strip()
    if line[:1] == "+":
        groups.add(int(line[1:]))
    elif line[:1] == "-":
        groups.discard(int(line[1:]))
for g in groups:
    try:
        os.killpg(g, signal.SIGKILL)
    except OSError:
        pass
"""


class Children:
    """The agent processes of this run, each in its own process group. A watcher in a session of its own
    holds their groups and kills those still alive when this process ends in any way, a SIGKILL included:
    it sees its input close."""

    def __init__(self):
        self.lock, self.groups = threading.Lock(), set()
        self.watcher = subprocess.Popen([sys.executable, "-c", WATCHER], stdin=subprocess.PIPE, text=True,
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

    def _say(self, line):
        try:
            self.watcher.stdin.write(line + "\n")
            self.watcher.stdin.flush()
        except (OSError, ValueError):
            pass

    def add(self, pid):
        with self.lock:
            self.groups.add(pid)
            self._say(f"+{pid}")

    def remove(self, pid):
        with self.lock:
            self.groups.discard(pid)
            self._say(f"-{pid}")

    def kill_all(self):
        with self.lock:
            for g in list(self.groups):
                try:
                    os.killpg(g, signal.SIGKILL)
                except OSError:
                    pass

    def close(self):
        try:
            self.watcher.stdin.close()
            self.watcher.wait(timeout=10)
        except (OSError, subprocess.TimeoutExpired):
            pass


CHILDREN = None       # set by main(); a library caller's calls run without the watcher


def config_dir():
    return Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")


def slug(path):
    """The agent CLI's name for a working directory under its projects directory."""
    return re.sub(r"[^A-Za-z0-9]", "-", str(path))


# --- one agent call ------------------------------------------------------------------------------

class Runner:
    """Makes the agent calls of a run in one copy of the notes. Copies made with at() share the run's
    counts, its stop and its guard."""

    def __init__(self, copy, run_dir, model, budget=None, timeout=1500, pace=None, pace_wait=20, deadline=None, notes=None):
        self.copy, self.run_dir, self.model, self.budget, self.timeout = Path(copy).resolve(), Path(run_dir), model, budget, timeout
        self.pace, self.pace_wait, self.deadline = pace, pace_wait, deadline
        self.notes = set(notes) if notes is not None else None
        (self.run_dir / "transcripts").mkdir(parents=True, exist_ok=True)
        self.lock, self.cv = threading.Lock(), threading.Condition()
        self.t = {"calls": 0, "dollars": 0.0, "failed": [], "replies": 0, "unusable": 0, "stopped": None, "inflight": 0,
                  "max_cost": 0.0, "ended": 0, "why": None}

    def at(self, copy, notes):
        """This runner in another copy of the notes."""
        r = object.__new__(Runner)
        r.__dict__.update(self.__dict__)
        r.copy, r.notes = Path(copy).resolve(), set(notes)
        return r

    calls = property(lambda self: self.t["calls"])
    dollars = property(lambda self: self.t["dollars"])
    failed = property(lambda self: self.t["failed"])
    unusable = property(lambda self: self.t["unusable"])
    stopped = property(lambda self: self.t["stopped"])
    skipped = property(lambda self: 0)

    def note_set(self):
        if self.notes is None:
            base = self.copy / FOLDER
            self.notes = {str(f.relative_to(self.copy)) for f in base.rglob("*.md")} if base.is_dir() else set()
        return self.notes

    def lost(self):
        """Calls lost: failed or discarded, a retry a stop kept from starting, and replies that came but could
        not be used."""
        return len(self.t["failed"]) + self.t["unusable"]

    def answered(self):
        """Calls whose reply could be used."""
        return self.t["replies"] - self.t["unusable"]

    def useless(self):
        with self.lock:
            self.t["unusable"] += 1

    def guard(self):
        """Return when a call may start, counting it in flight; raise Stop when none may, now or later."""
        with self.cv:
            while True:
                if TERMINATED.is_set() and not self.t["stopped"]:
                    self.t["stopped"] = "signal"
                if self.t["stopped"]:
                    raise Stop(self.t["stopped"])
                verdict = self._why_not()
                if verdict is None:
                    self.t["inflight"] += 1
                    return
                if verdict == "wait":
                    self.cv.wait()
                    continue
                self.t["stopped"] = verdict
                self.cv.notify_all()
                raise Stop(verdict)

    def _ended(self, cost):
        with self.cv:
            self.t["inflight"] -= 1
            self.t["dollars"] += cost
            self.t["max_cost"] = max(self.t["max_cost"], cost)
            self.t["ended"] += 1
            self.cv.notify_all()

    def _why_not(self):
        """None (start), "wait" (for a call in flight to end), or why no call may start."""
        t = self.t
        if self.budget is not None:
            if t["dollars"] >= self.budget:
                return "budget"
            if t["inflight"] and (not t["ended"] or t["dollars"] + (t["inflight"] + 1) * t["max_cost"] > self.budget):
                return "wait"                # no cost known yet, or the calls in flight could pass the budget
        if self.deadline is not None and time.time() >= self.deadline:
            return "clock"
        if self.pace is None:
            return None
        waited = 0.0
        while True:
            windows, why = gauge()
            if windows is None:
                t["why"] = why
                return "gauge"
            now = time.time()
            over = [w for w in windows if w["percent"] > elapsed(w, now) + self.pace]
            if not over:
                room = min(elapsed(w, now) + self.pace - w["percent"] for w in windows)
                return "wait" if room < SMALL_ROOM and t["inflight"] else None
            if not all(five_hour(w) for w in over):
                return "pace"
            if t["inflight"]:
                return "wait"
            waits = [catch_up(w, self.pace, now) for w in over]
            if None in waits:
                return "pace"
            wait = max(waits) + 1
            left = self.pace_wait * 60 - waited
            if self.deadline is not None:
                left = min(left, self.deadline - now)
            if wait > left:
                return "pace"
            time.sleep(wait)
            waited += wait

    def call(self, prompt, label):
        """The reply's JSON value, or None when the call failed twice or touched a path outside the copy.
        A reply that is no JSON, or a call that dies, is made once more. Raises Stop when no call may start;
        a first attempt that failed and whose retry a stop kept from starting is counted lost."""
        value, again = self._once(prompt, label)
        if again:
            try:
                value, _ = self._once(prompt, label, last=True)
            except Stop as s:
                with self.lock:
                    self.t["failed"].append({"label": label, "retry": f"not started: {s.reason}"})
                raise
        return value

    def _once(self, prompt, label, last=False):
        self.guard()
        cost = 0.0
        try:
            with self.lock:
                self.t["calls"] += 1
                n = self.t["calls"]
            value, again, cost = self._run(prompt, label, n, last)
            return value, again
        finally:
            self._ended(cost)

    def _run(self, prompt, label, n, last):
        sid = str(uuid.uuid4())
        spill = config_dir() / "projects" / slug(self.copy) / sid / "tool-results"
        spill.mkdir(parents=True, exist_ok=True)        # the CLI's own file for an oversized result, readable
        cmd = [os.environ.get("KNOWLEDGE_READS_CLAUDE_BIN", "claude"), "-p", prompt, "--model", self.model,
               "--output-format", "stream-json", "--verbose", "--strict-mcp-config", "--setting-sources", "",
               "--tools", "Read,Grep,Glob", "--allowedTools", "Read,Grep,Glob", "--disallowedTools", DENY,
               "--restricted", "--no-session-persistence", "--session-id", sid, "--add-dir", str(spill),
               "--settings", json.dumps({"permissions": {"blockReadsOutsideWorkingDirectories": True}})]
        env = dict(os.environ, GIT_CEILING_DIRECTORIES=str(self.copy.parent))
        p = subprocess.Popen(cmd, cwd=self.copy, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                             stderr=subprocess.PIPE, text=True, env=env, start_new_session=True)
        if CHILDREN:
            CHILDREN.add(p.pid)
        try:
            out, _ = p.communicate(timeout=self.timeout)
            code = p.returncode
        except subprocess.TimeoutExpired:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except OSError:
                pass
            out, _ = p.communicate()
            code = 124
        finally:
            if CHILDREN:
                CHILDREN.remove(p.pid)
        # The CLI saves an oversized result under a session id of its own, not --session-id, so the
        # guard takes any session of the copy's project directory: each copy is a fresh directory
        # of this run, and only its calls use it.
        result, outside = None, self.outside(out or "", spill.parent.parent)
        events = []
        for line in (out or "").splitlines():
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            if isinstance(ev, dict) and ev.get("type") == "result":
                result = ev
            events.append(ev)
        safe = re.sub(r"[^\w.-]+", "-", label)[:60]
        transcript = self.run_dir / "transcripts" / f"{n:04d}-{safe}.jsonl"
        if outside:                                    # what was read outside the copy is not kept, only why it was discarded
            said = next((ev["session_id"] for ev in events if isinstance(ev, dict) and is_uuid(ev.get("session_id"))), None)
            discarded = {"session": sid, "cli_session": said, "spill": str(spill.resolve()), "outside": outside[:5]}
            transcript.write_text(json.dumps(dict(discarded, discarded="read outside the copy")) + "\n", encoding="utf-8")
        else:
            transcript.write_text(out or "", encoding="utf-8")
        cost = (result or {}).get("total_cost_usd") or sum((u.get("costUSD") or 0) for u in ((result or {}).get("modelUsage") or {}).values())
        ok = result is not None and not result.get("is_error") and code == 0 and not outside
        value = None
        if ok:
            try:
                value = parse_json(result.get("result") or "")
            except ValueError:
                ok = False
        if ok:
            with self.lock:
                self.t["replies"] += 1
        again = not ok and not outside and not last          # an outside read is not retried: it is a refusal
        if not ok and not again:
            with self.lock:
                self.t["failed"].append(dict({"n": n, "label": label, "exit": code}, **(discarded if outside else {"outside": []})))
        return (value if ok else None), again, float(cost or 0)

    def outside(self, out, spill):
        """What a call read outside its copy, as {path, tool, result}: a file tool's path, `~` expanded, that
        resolves outside the copy and outside `spill`, the copy's spill directory, and whose result was not a
        refusal. `result` says what came back for it: "read", "error", or "none" when no result was seen."""
        uses, results = [], {}
        for line in out.splitlines():
            try:
                ev = json.loads(line)
            except ValueError:
                continue
            msg = ev.get("message") if isinstance(ev, dict) else None
            for block in (msg.get("content") or []) if isinstance(msg, dict) and isinstance(msg.get("content"), list) else []:
                if not isinstance(block, dict):
                    continue
                if block.get("type") == "tool_use":
                    inp = block.get("input") if isinstance(block.get("input"), dict) else {}
                    hits = []
                    for k in ("file_path", "path", "notebook_path"):
                        v = inp.get(k)
                        if isinstance(v, str) and v:
                            p = Path(os.path.expanduser(v))
                            p = (p if p.is_absolute() else self.copy / p).resolve()
                            inside = p == self.copy or self.copy in p.parents
                            own = p == spill.resolve() or spill.resolve() in p.parents
                            if not inside and not own:
                                hits.append(str(p))
                    pat = inp.get("pattern")
                    if block.get("name") == "Glob" and isinstance(pat, str) and (pat.startswith(("/", "~")) or ".." in pat):
                        hits.append(f"glob:{pat}")
                    if hits:
                        uses.append((block.get("id"), str(block.get("name")), hits))
                elif block.get("type") == "tool_result":
                    i = block.get("tool_use_id")
                    results[i] = "error" if block.get("is_error") or results.get(i) == "error" else "read"
        return [{"path": h, "tool": tool, "result": results.get(i, "none")} for i, tool, hs in uses
                if i is None or results.get(i) != "error" for h in hs]


def is_uuid(v):
    return isinstance(v, str) and re.fullmatch(r"[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}", v) is not None


def parse_json(text):
    """The JSON value in a reply: the whole text, else a fenced block, else the outermost span."""
    t = text.strip()
    try:
        return json.loads(t)
    except ValueError:
        pass
    for cand in reversed(re.findall(r"```(?:json)?\s*(.*?)```", t, flags=re.S)):
        try:
            return json.loads(cand)
        except ValueError:
            pass
    spans = [(t.find(o), t.rfind(c)) for o, c in (("{", "}"), ("[", "]"))]
    for i, j in sorted(s for s in spans if s[0] != -1 and s[1] > s[0]):
        try:
            return json.loads(t[i:j + 1])
        except ValueError:
            continue
    raise ValueError("no JSON in the reply")


# --- read --------------------------------------------------------------------------------------------

def line_text(copy, loc):
    try:
        lines = (Path(copy) / loc["file"]).read_text(encoding="utf-8", errors="ignore").split("\n")
        n = int(loc["line"])
        return lines[n - 1].strip() if 0 < n <= len(lines) else None
    except (OSError, KeyError, TypeError, ValueError, OverflowError):
        return None


def line_number(n):
    """A positive whole line number, or None."""
    if isinstance(n, bool):
        return None
    if isinstance(n, float) and math.isfinite(n) and n.is_integer():
        n = int(n)
    return n if isinstance(n, int) and n >= 1 else None


def located(runner, locs):
    """(locations with their text, None) when every location a reply names is a line of a note the run
    copied; else (None, "refused") for a path that is no such note — absolute, climbing out, outside
    the knowledge folder — or (None, "unanchored") for a line that is not there."""
    if not isinstance(locs, list) or not locs:
        return None, "unanchored"
    notes, out = runner.note_set(), []
    for l in locs:
        f = l.get("file") if isinstance(l, dict) else None
        if not isinstance(f, str) or f.startswith("/") or ".." in f.split("/") or not f.startswith(f"{FOLDER}/") or f not in notes:
            return None, "refused"
        n = line_number(l.get("line"))
        text = line_text(runner.copy, {"file": f, "line": n}) if n else None
        if text is None:
            return None, "unanchored"
        out.append({"file": f, "line": n, "text": text})
    return out, None


def clean_locations(runner, locs):
    return located(runner, locs)[0]


def line_key(loc):
    """12 hex characters from one line's file and text."""
    return hashlib.sha256(json.dumps([loc["file"], loc["text"]], ensure_ascii=False).encode("utf-8")).hexdigest()[:12]


def item_id(locs):
    """16 hex characters from the sorted (file, line text) of the lines: the same on another day, whatever
    the line numbers or the read that found them."""
    key = sorted([l["file"], l["text"]] for l in locs)
    return hashlib.sha256(json.dumps(key, ensure_ascii=False).encode("utf-8")).hexdigest()[:16]


def domain(loc):
    parts = loc["file"].split("/")
    return parts[1] if len(parts) > 2 else parts[-1]


def reanchor_locs(copy, locs):
    """The lines found again by their text in another copy of the notes (the nearest match), or None when
    one is gone."""
    out = []
    for l in locs:
        try:
            lines = [t.strip() for t in (Path(copy) / l["file"]).read_text(encoding="utf-8", errors="ignore").split("\n")]
        except OSError:
            return None
        hits = [n for n, t in enumerate(lines, 1) if t == l["text"]]
        if not hits:
            return None
        out.append(dict(l, line=min(hits, key=lambda n: abs(n - l["line"]))))
    return out


def reanchor(copy, flag):
    locs = reanchor_locs(copy, flag["locations"])
    return dict(flag, locations=locs) if locs else None


def reanchor_item(copy, item):
    """An item with every line found again in another copy, or None when one is gone."""
    out = dict(item)
    if item["type"] == "fix":
        ch = dict(item["change"])
        for k in ("wrong", "settled_by"):
            ch[k] = reanchor_locs(copy, ch[k])
            if ch[k] is None:
                return None
        out["change"] = ch
    else:
        out["lines"] = reanchor_locs(copy, item["lines"])
        if out["lines"] is None:
            return None
    return out


def prompt_of(job, subject, today):
    kind, label, a = job
    if kind == "change":
        lines = "\n".join(f"{n}: {t[:400]}" for n, t in a["rows"])
        return CHANGE.format(root=FOLDER, subject=subject, today=today, file=a["file"], lines=lines, kinds=KINDS[kind])
    if kind == "thing":
        lines = "\n".join(f"{f}:{n}: {t[:400]}" for f, n, t in a["rows"])
        return THING.format(root=FOLDER, subject=subject, today=today, name=a["name"], lines=lines, kinds=KINDS[kind])
    files = "\n".join(f"- {f}" for f in a["files"])
    return (FOLDER_READ if kind == "folder" else GAPS).format(root=FOLDER, subject=subject, today=today, files=files, kinds=KINDS[kind])


def read_one(run, runner, job):
    """The flags one read raised, each anchored to lines of the copied notes and given its id and line keys;
    None when the call was lost or its reply is no list. A flag naming a path that is no copied note, or a
    line that is not there, is dropped and counted. Raises Stop."""
    kind, label, _ = job
    out = runner.call(prompt_of(job, run.subject, run.today), f"{kind}-{label}")
    if not isinstance(out, list):
        if out is not None:
            runner.useless()
        return None
    flags = []
    for f in out:
        locs, why = located(runner, f.get("locations")) if isinstance(f, dict) else (None, "unanchored")
        if not locs:
            run.count("refused_paths" if why == "refused" else "unanchored")
            continue
        flags.append({"id": item_id(locs), "keys": [line_key(l) for l in locs], "read": kind, "slice": label,
                      "kind": str(f.get("kind") or ""), "says": str(f.get("says") or ""), "locations": locs,
                      "true_side": f.get("true_side")})
    return flags


# --- decide ----------------------------------------------------------------------------------------

def quoted(copy, locs):
    return "\n".join(f"{l['file']}:{l['line']}: {line_text(copy, l)}" for l in locs)


def who_text(members):
    if not members:
        return f'"{EVERYONE}"'
    return (f"one of {', '.join(members)} when the fact is that person's own, otherwise \"{EVERYONE}\" "
            "(everyone the notes serve: a fact about anyone else, or about more than one person)")


def fallback_tried(locs):
    return (f"The reads checked the {'line' if len(locs) == 1 else f'{len(locs)} lines'} it names against the rest "
            "of the notes, and no line there settles it.")


def tried_of(*replies):
    """The first `tried` a reply gave, as one line; empty when none gave one."""
    for d in replies:
        t = " ".join(str(d.get("tried") or "").split()) if isinstance(d, dict) else ""
        if t:
            return t
    return ""


def fix_tried(fix, c):
    """What settles a confirmed fix: its ground, the settling lines as they read, and the second call's reason."""
    by = "; ".join(f'"{l["text"]}"' for l in fix["settled_by"])
    return (f"Settled on the {fix['ground']} ground by {by}. A second, independent read confirmed it"
            + (f": {c['why']}" if c.get("why") else "."))


def fix_of(runner, d):
    """(the fix the decide call proposed, None) when it meets the first half of the bar: wrong lines,
    a correction, a ground of GROUNDS, and settling lines that exist and are not the wrong lines;
    else (None, why it does not)."""
    wrong, by = clean_locations(runner, d.get("wrong")), clean_locations(runner, d.get("settled_by"))
    correction, ground = str(d.get("correction") or "").strip(), str(d.get("ground") or "").strip().lower()
    if not wrong or not correction:
        return None, "the fix names no wrong line or no correction"
    if ground not in GROUNDS:
        return None, "the fix names no later-dated or paper ground"
    if not by:
        return None, "the fix names no settling line"
    if {(l["file"], l["line"]) for l in by} & {(l["file"], l["line"]) for l in wrong}:
        return None, "a settling line is one of the wrong lines"
    return {"wrong": wrong, "correction": correction, "ground": ground, "settled_by": by}, None


def confirm(runner, fix, subject, today):
    """The second, independent call on a fix: it sees the wrong lines, the correction and the settling
    lines, never the first call's reasoning. Its answer, or None when the call was lost."""
    c = runner.call(CONFIRM.format(root=FOLDER, subject=subject, today=today, wrong=quoted(runner.copy, fix["wrong"]),
                                   correction=fix["correction"], by=quoted(runner.copy, fix["settled_by"])), "confirm")
    if not isinstance(c, dict) or not isinstance(c.get("settled"), bool) or not isinstance(c.get("supported"), bool):
        if c is not None:
            runner.useless()
        return None
    ground = str(c.get("ground") or "").strip().lower()
    return {"settled": c["settled"], "ground": ground if ground in GROUNDS else None,
            "supported": c["supported"], "why": str(c.get("why") or "").strip()}


def names(text, name):
    return re.search(rf"(?<!\w){re.escape(name)}(?!\w)", text, re.I) is not None


def question_of(d, members=()):
    """A question in its final shape — plain words, two to four answers each a short label with what it
    changes, whom to ask (a member addressed as "you", else everyone), and what was tried when the reply
    said — or None when `d` holds none."""
    if not isinstance(d, dict):
        return None
    q = str(d.get("question") or "").strip()
    raw = d.get("answers")
    if not q or not isinstance(raw, list) or not 2 <= len(raw) <= 4:
        return None
    answers = []
    for o in raw:
        if not isinstance(o, dict):
            return None
        label, change = str(o.get("label") or "").strip(), str(o.get("change") or "").strip()
        if not label or len(label) > LABEL_MAX or not change:
            return None
        answers.append({"label": label, "change": change})
    if any(jargon(t) for t in [q] + [x for o in answers for x in o.values()]):
        return None
    said = str(d.get("ask") or "").strip().lower()
    who = next((m for m in members if m.lower() == said), EVERYONE)
    if who != EVERYONE and any(names(t, who) for t in [q] + [o["label"] for o in answers]):
        return None                                   # a member is asked as "you", never in the third person
    return {"question": q, "answers": answers, "ask": who, "tried": tried_of(d)}


def fix_question_of(d):
    """The plain-words question asking for a yes to a fix, or None."""
    q = str(d.get("question") or "").strip() if isinstance(d, dict) else ""
    return q if q and not jargon(q) else None


def phrase(runner, flag, subject, today, members, extra=""):
    """One call that writes the question for a flag; None when the call was lost or the reply is still not
    in shape."""
    got = runner.call(QUESTION.format(root=FOLDER, subject=subject, today=today, says=flag["says"], who=who_text(members),
                                      lines=quoted(runner.copy, flag["locations"]), extra=extra), "question")
    q = question_of(got, members)
    if q is None and got is not None:
        runner.useless()
    return q


def phrase_fix(runner, fix, subject, today):
    got = runner.call(FIX_QUESTION.format(root=FOLDER, subject=subject, today=today, wrong=quoted(runner.copy, fix["wrong"]),
                                          correction=fix["correction"], by=quoted(runner.copy, fix["settled_by"])),
                      "fix-question")
    q = fix_question_of(got)
    if q is None and got is not None:
        runner.useless()
    return q


def decide_one(runner, flag, subject, today, members=()):
    """The flag with its decision: `apply` (a fix that meets the bar, with the question asking for a yes),
    `ask` (with its question), `none`; or None with `lost` naming the call that was lost — a lost call is
    never a decision — or `stopped` naming why no call could start."""
    try:
        return _decide(runner, flag, subject, today, members)
    except Stop as s:
        return dict(flag, decision=None, stopped=s.reason)


def _decide(runner, flag, subject, today, members):
    d = runner.call(DECIDE.format(root=FOLDER, subject=subject, today=today, says=flag["says"], who=who_text(members),
                                  lines=quoted(runner.copy, flag["locations"])), "decide")
    if not isinstance(d, dict) or d.get("decision") not in ("fix", "ask", "none"):
        if d is not None:
            runner.useless()
        return dict(flag, decision=None, lost="decide")
    out = dict(flag, proposed=d["decision"], why=str(d.get("why") or "").strip())
    if d["decision"] == "none":
        return dict(out, decision="none")
    fix = None
    if d["decision"] == "fix":
        fix, held = fix_of(runner, d)
        if fix:
            c = confirm(runner, fix, subject, today)
            if c is None:
                return dict(out, fix=fix, decision=None, lost="confirm")
            out["confirm"] = c
            if c["settled"] and c["supported"] and c["ground"]:
                q = fix_question_of(d) or phrase_fix(runner, fix, subject, today)
                if q is None:
                    return dict(out, fix=fix, decision=None, lost="question")
                return dict(out, fix=fix, decision="apply", question={
                    "question": q, "ask": EVERYONE, "tried": fix_tried(fix, c),
                    "answers": [{"label": YES, "change": fix["correction"]}, {"label": NO, "change": "nothing"}]})
            held = "the second call did not confirm it" + (f": {c['why']}" if c["why"] else "")
        out.update(held=held, fix=fix or {k: d.get(k) for k in ("wrong", "correction", "ground", "settled_by")})
    q = question_of(d, members) if d["decision"] == "ask" else None
    proposed = out["fix"] if d["decision"] == "fix" and str(out["fix"].get("correction") or "").strip() else None
    extra = f"\nA correction was proposed and not confirmed: {proposed['correction']}\n" if proposed else ""
    q = q or phrase(runner, flag, subject, today, members, extra)
    if q is None:
        return dict(out, decision=None, lost="question")
    if d["decision"] == "fix":                        # a fix held back: what was tried is the fix and why it fell
        tried = (f"A correction was proposed ({proposed['correction']}) and held back: {out['held']}." if proposed
                 else f"A correction was proposed and held back: {out['held']}.")
    else:
        tried = tried_of(d, q) or fallback_tried(flag["locations"])
    return dict(out, decision="ask", question=dict(q, tried=tried))


def decide(runner, flags, subject, today, workers, members=()):
    """Each flag through decide_one, in parallel."""
    with ThreadPoolExecutor(max_workers=max(1, workers)) as ex:
        return list(ex.map(lambda f: decide_one(runner, f, subject, today, members), flags))



# --- a run -------------------------------------------------------------------------------------------

COUNTS = ("flags", "fixes", "questions", "none", "gaps_counted", "skipped_ids", "unanchored", "refused_paths",
          "overtaken", "given_up", "carried")
TERMINATED = threading.Event()      # set on SIGTERM: no further call starts


class Run:
    """What the jobs of one run share: whom the notes serve, the ids seen and skipped, what was decided, the
    counts."""

    def __init__(self, runner, subject, today, members, skip_ids=(), skip_keys=(), decide=True):
        self.runner, self.subject, self.today, self.members, self.decide = runner, subject, today, members, decide
        self.skip_ids, self.skip_keys = set(skip_ids), set(skip_keys)
        self.lock = threading.Lock()
        self.seen, self.flags, self.decided, self.gave_up, self.repeated = set(), [], [], [], []
        self.counts = Counter({k: 0 for k in COUNTS})

    def count(self, k, n=1):
        with self.lock:
            self.counts[k] += n

    def skipped(self, f):
        return f["id"] in self.skip_ids or any(k in self.skip_keys for k in f.get("keys") or [])

    def admit(self, flags):
        """The flags not seen before in this run and not dropped by --skip-ids."""
        out = []
        with self.lock:
            for f in flags:
                if f["id"] in self.seen:
                    continue
                self.seen.add(f["id"])
                self.flags.append(f)
                self.counts["flags"] += 1
                if self.skipped(f):
                    self.counts["skipped_ids"] += 1
                    continue
                out.append(f)
        return out

    def add(self, d):
        """A decided flag into the record; (its item, the record) when it needs a person, else None."""
        with self.lock:
            self.decided.append(d)
            base = {"id": d["id"], "keys": d.get("keys") or [line_key(l) for l in d["locations"]]}
            if d.get("decision") == "apply":
                f = d["fix"]
                self.counts["fixes"] += 1
                return dict(base, type="fix", ask=EVERYONE, domain=domain(f["wrong"][0]),
                            question=d["question"]["question"], answers=d["question"]["answers"],
                            change={"wrong": f["wrong"], "correction": f["correction"], "ground": f["ground"],
                                    "settled_by": f["settled_by"]},
                            tried=d["question"].get("tried") or fallback_tried(f["settled_by"])), d
            if d.get("decision") == "ask":
                q = d["question"]
                self.counts["questions"] += 1
                return dict(base, type="question", ask=q["ask"], domain=domain(d["locations"][0]),
                            question=q["question"], answers=q["answers"], lines=d["locations"],
                            tried=q.get("tried") or fallback_tried(d["locations"])), d
            if d.get("decision") == "none":
                self.counts["none"] += 1
            return None


def do_job(run, runner, job):
    """Read one job and decide each new flag it raised that is no gap. (how it ended, its new gap flags,
    the (item, record) pairs it made): it ended "done" when its read and every decision got an answer,
    "lost" when a call was lost, "stopped" when a stop came first."""
    try:
        flags = read_one(run, runner, job)
    except Stop:
        return "stopped", [], []
    if flags is None:
        return "lost", [], []
    fresh = run.admit(flags)
    status, made = "done", []
    for f in fresh:
        if f["read"] == "gaps" or not run.decide:
            continue
        d = decide_one(runner, f, run.subject, run.today, run.members)
        got = run.add(d)
        if got:
            made.append(got)
        if d.get("decision") is None:
            if d.get("stopped"):
                status = "stopped"
                break
            status = "lost"
    return status, [f for f in fresh if f["read"] == "gaps"], made


def run_jobs(run, runner, jobs, workers, on_done, index=None):
    """Each job through do_job in this runner's copy, `workers` at a time, in order; on_done(job, how it
    ended, gap flags, made) one at a time as each ends. A job with nothing left to read ends "empty"."""
    lock = threading.Lock()

    def one(job):
        prepared = ready(job, runner.copy, index or (lambda: name_index(runner.copy)))
        if prepared is None:
            got = ("empty", [], [])
        elif runner.stopped:
            return
        else:
            got = do_job(run, runner, prepared)
        with lock:
            on_done(job, *got)
    with ThreadPoolExecutor(max_workers=max(1, workers)) as ex:
        list(ex.map(one, jobs))


def pick_gaps(run, gaps, n):
    """One call picks at most n gap flags someone acting for the notes' subject most needs closed; each
    becomes a question naming what it blocks, the rest are counted. (done, the (item, record) pairs made):
    not done when a call was lost or no call could start."""
    runner = run.runner
    gaps = [g for g in gaps if not run.skipped(g)]
    if not gaps or n <= 0:
        run.count("gaps_counted", len(gaps))
        return True, []
    listing = "\n\n".join(f"{i}. {g['says']}\n" + quoted(runner.copy, g["locations"]) for i, g in enumerate(gaps, 1))
    try:
        got = runner.call(GAP_PICK.format(root=FOLDER, subject=run.subject, today=run.today, gaps=listing, n=n,
                                          who=who_text(run.members)), "gaps-pick")
    except Stop:
        return False, []
    if not isinstance(got, list):
        if got is not None:
            runner.useless()
        return False, []
    picked = {}
    for p in got:
        i = p.get("gap") if isinstance(p, dict) else None
        if is_number(i) and int(i) == i and 1 <= i <= len(gaps) and int(i) not in picked \
                and str(p.get("blocks") or "").strip() and len(picked) < n:
            picked[int(i)] = p
    done, made = True, []
    for i, p in picked.items():
        g, blocks = gaps[i - 1], str(p["blocks"]).strip()
        q = question_of(p, run.members)
        if q is None:
            try:
                q = phrase(runner, g, run.subject, run.today, run.members,
                           f"\nWhat this gap blocks: {blocks}. The question says so.\n")
            except Stop:
                return False, made
        if q is None:
            run.add(dict(g, decision=None, lost="question", blocks=blocks))
            done = False
            continue
        tried = tried_of(p, q) or f"The gap read found nothing in the notes that closes it; it blocks {blocks.rstrip('.')}."
        made.append(run.add(dict(g, decision="ask", question=dict(q, tried=tried), blocks=blocks)))
    run.count("gaps_counted", len(gaps) - len(picked))
    return done, made


# --- the routine -------------------------------------------------------------------------------------

STAGES = ("change", "gaps", "cycle")


def key(job):
    return f"{job[0]}:{job[1]}"


def days_between(a, b):
    return (datetime.date.fromisoformat(b) - datetime.date.fromisoformat(a)).days


def new_state(old=None):
    since = ((old or {}).get("change") or {}).get("since")
    return {"version": 2, "runs": 0, "started": {},
            "change": {"since": since, "to": None, "jobs": None, "done": [], "failures": {}},
            "gaps": {"last": None, "round": None},
            "cycle": {"opened": None, "jobs": [], "done": [], "failures": {}},
            "pending": []}


def load_state(path):
    if not path.exists():
        return new_state()
    try:
        state = json.loads(path.read_text(encoding="utf-8"))
    except ValueError:
        sys.exit(f"knowledge-reads: the state file {path} is not JSON; move it aside to start afresh")
    if not isinstance(state, dict):
        sys.exit(f"knowledge-reads: the state file {path} holds no object")
    return state if state.get("version") == 2 else new_state(state)


def save_json(path, value):
    """Write atomically and durably: a killed run leaves the old file or the new one, never half of either,
    and what was written survives a crash of the machine."""
    path = Path(path)
    tmp = path.with_name(f".{path.name}.{os.getpid()}.{threading.get_ident()}.tmp")
    with open(tmp, "w", encoding="utf-8") as fh:
        fh.write(json.dumps(value, indent=1, ensure_ascii=False) + "\n")
        fh.flush()
        os.fsync(fh.fileno())
    os.replace(tmp, path)
    fd = os.open(path.parent, os.O_RDONLY)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def take_lock(path):
    """An exclusive lock on the file, or None when another run holds it. The kernel lets go when the holder
    ends in any way, so a lock left by a killed run is never stale."""
    fd = os.open(path, os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        os.close(fd)
        return None
    return fd


def is_commit(root, sha):
    return bool(sha) and git(root, "cat-file", "-e", f"{sha}^{{commit}}").returncode == 0


def add_pending(state, made):
    have = {p["item"]["id"] for p in state["pending"]}
    for item, record in made:
        if item["id"] not in have:
            state["pending"].append({"item": item, "record": record})
            have.add(item["id"])


def settle(run, state, stage, name, job, status, made):
    """A job's end into its stage, and what it made into the pending items, in one write of the state: a job
    is never marked done before its items are on disk. A job whose calls were lost on GIVE_UP runs in a row
    is given up: marked done and counted; from REPEATED on, the run names it as a repeated loss."""
    add_pending(state, made)
    k = key(job)
    if status in ("done", "empty"):
        stage["done"].append(k)
        stage["failures"].pop(k, None)
    elif status == "lost":
        stage["failures"][k] = stage["failures"].get(k, 0) + 1
        if stage["failures"][k] >= REPEATED:
            run.repeated.append(f"{name} {k}")
        if stage["failures"][k] >= GIVE_UP:
            stage["done"].append(k)
            run.count("given_up")
            run.gave_up.append(f"{name} {k}")


class Routine:
    """One routine run: the commit it reads, its copies of the notes, its state and how to save it."""

    def __init__(self, run, root, doms, commit, copy, notes, work, state, state_path, workers, max_gaps):
        self.run, self.root, self.doms, self.commit, self.copy = run, root, doms, commit, copy
        self.work, self.state, self.state_path, self.workers, self.max_gaps = work, state, state_path, workers, max_gaps
        self.copies, self.indexes, self.notes = {commit: (copy, notes)}, {}, []

    def save(self):
        save_json(self.state_path, self.state)

    def copy_at(self, commit):
        if commit not in self.copies:
            dest = self.work / f"notes-{commit[:12]}"
            self.copies[commit] = (dest, copy_notes(self.root, self.doms, dest, commit))
        return self.copies[commit]

    def index(self, copy):
        if copy not in self.indexes:
            self.indexes[copy] = name_index(copy)
        return lambda: self.indexes[copy]

    def go(self):
        """What is due, in order; a stage that a stop kept from starting goes first next time. (the stages
        started, the cycle's progress)"""
        s, run = self.state, self.run
        s["runs"] += 1
        ch, g, c = s["change"], s["gaps"], s["cycle"]
        if not is_commit(self.root, ch.get("since")) or (ch.get("to") and not is_commit(self.root, ch["to"])):
            if ch.get("since"):
                self.notes.append(f"the change marker {str(ch['since'])[:12]} is no commit here: recorded the run's commit, read no change")
            ch.update(since=self.commit, to=None, jobs=None, done=[], failures={})
        if g["round"] is None and (g["last"] is None or days_between(g["last"], run.today) >= 7):
            g["round"] = {"opened": run.today, "jobs": [spec(j) for j in plan(self.copy, self.doms, ["gaps"])],
                          "done": [], "failures": {}, "flags": [], "pick_failures": 0}
        closed = lambda: bool(c["opened"]) and {key(j) for j in c["jobs"]} <= set(c["done"])
        if not c["opened"] or (closed() and days_between(c["opened"], run.today) >= 30):
            c.update(opened=run.today, jobs=[spec(j) for j in plan(self.copy, self.doms, ["folder", "thing"])],
                     done=[], failures={})
        self.save()
        due = [x for x in STAGES if {"change": bool(ch["to"]) or ch["since"] != self.commit,
                                     "gaps": g["round"] is not None, "cycle": not closed()}[x]]
        did = []
        for stage in sorted(due, key=lambda x: (s["started"].get(x, 0), STAGES.index(x))):
            if run.runner.stopped or TERMINATED.is_set():
                break
            did.append(stage)
            before, calls = s["started"].get(stage, 0), run.runner.calls
            s["started"][stage] = s["runs"]
            self.save()
            getattr(self, stage)()
            if run.runner.calls == calls and run.runner.stopped:     # a stop refused its first call: no turn
                s["started"][stage] = before
                self.save()
        return did, {"done": len(c["done"]), "of": len(c["jobs"]), "opened": c["opened"]}

    def change(self):
        """The change read over a pinned range: an unfinished range goes on from where it stopped, whatever
        commits came since, and the next range starts where it ended."""
        ch, run = self.state["change"], self.run
        while not run.runner.stopped and (ch["to"] or ch["since"] != self.commit):
            if not ch["to"]:
                copy_b, notes_b = self.copy_at(self.commit)
                changed = {f: ls for f, ls in changed_lines(self.root, ch["since"], self.commit).items()
                           if f.split("/")[1] in self.doms and f in notes_b}
                ch.update(to=self.commit, jobs=[spec(j) for j in plan(copy_b, self.doms, ["change"], changed, 0, 0)],
                          done=[], failures={})
                self.save()
            copy_b, notes_b = self.copy_at(ch["to"])
            moved = ch["to"] != self.commit

            def ended(job, status, _, made):
                kept = []
                for item, record in made:
                    if moved:                               # found again in the notes the run reports on
                        item = reanchor_item(self.copy, item)
                        if item is None:
                            run.count("overtaken")
                            continue
                    kept.append((item, record))
                settle(run, self.state, ch, "change", job, status, kept)
                self.save()
            run_jobs(run, run.runner.at(copy_b, notes_b), [j for j in ch["jobs"] if key(j) not in ch["done"]],
                     self.workers, ended, self.index(copy_b))
            if not {key(j) for j in ch["jobs"]} <= set(ch["done"]):
                return
            ch.update(since=ch["to"], to=None, jobs=None, done=[], failures={})
            self.save()

    def gaps(self):
        r, run = self.state["gaps"]["round"], self.run

        def ended(job, status, flags, made):
            known = {f["id"] for f in r["flags"]}
            r["flags"] += [f for f in flags if f["id"] not in known]
            settle(run, self.state, r, "gaps", job, status, made)
            self.save()
        run_jobs(run, run.runner, [j for j in r["jobs"] if key(j) not in r["done"]], self.workers, ended)
        if not {key(j) for j in r["jobs"]} <= set(r["done"]) or run.runner.stopped:
            return
        flags = [f for f in (reanchor(self.copy, f) for f in r["flags"]) if f]
        run.count("skipped_ids", sum(1 for f in flags if run.skipped(f) and f["id"] not in run.seen))
        done, made = pick_gaps(run, flags, self.max_gaps)
        add_pending(self.state, made)
        if not done and not run.runner.stopped:
            r["pick_failures"] = r.get("pick_failures", 0) + 1
            if r["pick_failures"] >= REPEATED:
                run.repeated.append("gaps pick")
            if r["pick_failures"] >= GIVE_UP:
                run.count("given_up")
                run.gave_up.append("gaps pick")
                done = True
        if done:
            self.state["gaps"].update(last=run.today, round=None)       # dated by its completion
        self.save()

    def cycle(self):
        c, run = self.state["cycle"], self.run

        def ended(job, status, _, made):
            settle(run, self.state, c, "cycle", job, status, made)
            self.save()
        run_jobs(run, run.runner, [j for j in c["jobs"] if key(j) not in c["done"]], self.workers, ended,
                 self.index(self.copy))


# --- settings, places, leftovers ---------------------------------------------------------------------

def read_json(path):
    """A settings file's object; exits naming the file when it is no JSON object."""
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
    except ValueError as e:
        sys.exit(f"knowledge-reads: {path} is not JSON: {e}")
    if not isinstance(raw, dict):
        sys.exit(f"knowledge-reads: {path} holds no object")
    return raw


def names_list(v):
    return isinstance(v, list) and all(isinstance(x, str) and x.strip() and "," not in x for x in v)


def checked_members(raw, path):
    """`members` of a settings object, checked: distinct names, none `everyone`, none with a comma."""
    m = raw["members"]
    if not names_list(m) or len({x.strip().lower() for x in m}) != len(m) or any(x.strip().lower() == EVERYONE for x in m):
        sys.exit(f"knowledge-reads: {path}: \"members\" must be a list of distinct names, none \"{EVERYONE}\" and none "
                 f"with a comma, not {json.dumps(m)[:60]}")
    return [x.strip() for x in m]


def load_settings(path, required):
    """The settings this script reads, checked: {subject, members, domains, pace, max_gap_questions},
    each only when set. `members` comes from needs-human.json beside the file when the file names none.
    Exits with a message naming a bad value."""
    beside = path.parent / "needs-human.json"
    if not path.exists():
        if required:
            sys.exit(f"knowledge-reads: no settings file {path}")
        raw = {}
    else:
        raw = read_json(path)
    bad = lambda k, want: sys.exit(f"knowledge-reads: {path}: \"{k}\" must be {want}, not {json.dumps(raw[k])[:60]}")
    out = {}
    if "subject" in raw:
        if not isinstance(raw["subject"], str) or not raw["subject"].strip():
            bad("subject", "a non-empty string")
        out["subject"] = raw["subject"].strip()
    if "members" in raw:
        out["members"] = checked_members(raw, path)
    elif beside.exists():
        other = read_json(beside)
        if "members" in other:
            out["members"] = checked_members(other, beside)
    if "domains" in raw:
        if not names_list(raw["domains"]) or not raw["domains"] or any("/" in d for d in raw["domains"]):
            bad("domains", "a non-empty list of domain folder names")
        out["domains"] = [d.strip() for d in raw["domains"]]
    if "pace" in raw:
        if not is_number(raw["pace"]) or raw["pace"] < 0:
            bad("pace", "a number of points, 0 or more")
        out["pace"] = float(raw["pace"])
    if "max_gap_questions" in raw:
        if not isinstance(raw["max_gap_questions"], int) or isinstance(raw["max_gap_questions"], bool) \
                or raw["max_gap_questions"] < 0:
            bad("max_gap_questions", "a whole number, 0 or more")
        out["max_gap_questions"] = raw["max_gap_questions"]
    return out


def knowledge_folder(root, commit):
    """The knowledge folder's name; exits when the commit has none."""
    if git(root, "cat-file", "-e", f"{commit}:{FOLDER}").returncode != 0:
        sys.exit(f"knowledge-reads: no knowledge folder {FOLDER}/ at {commit[:12]}")
    return FOLDER


def production_model(root):
    """The claude production tier of models.json at the root of the checkout read; opus without one."""
    try:
        m = json.loads((Path(root) / "models.json").read_text(encoding="utf-8"))["claude"]["production"]
    except (OSError, ValueError, KeyError, TypeError):
        return "opus"
    return m if isinstance(m, str) and m.strip() else "opus"


def main_checkout(root):
    """The checkout a worktree was made from — the parent of the shared git dir; `root` itself outside git."""
    r = subprocess.run(["git", "-C", str(root), "rev-parse", "--git-common-dir"], capture_output=True, text=True)
    if r.returncode != 0:
        return root
    common = Path(r.stdout.strip())
    return (common if common.is_absolute() else root / common).resolve().parent


def alive(pid):
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


def sweep(tmp_root):
    """Remove the copies of the notes that earlier runs left behind — a copy whose run is no longer alive —
    and the agent CLI's project directories for them."""
    live = set()
    for d in Path(tmp_root).glob("knowledge-reads-*"):
        try:
            pid = int((d / ".owner").read_text().strip())
        except (OSError, ValueError):
            pid = None
        if pid and pid != os.getpid() and alive(pid):
            live.update(slug(p) for c in d.glob("notes*") for p in (c, c.resolve()))
            continue
        shutil.rmtree(d, ignore_errors=True)
    projects = config_dir() / "projects"
    for p in projects.glob("*knowledge-reads-*") if projects.is_dir() else []:
        if re.search(r"-knowledge-reads-[A-Za-z0-9-]+-notes(-[0-9a-f]{12})?$", p.name) and p.name not in live:
            shutil.rmtree(p, ignore_errors=True)


def forget(copies):
    """The agent CLI's project directories for these copies."""
    for c in copies:
        for p in {Path(c), Path(c).resolve()}:
            shutil.rmtree(config_dir() / "projects" / slug(p), ignore_errors=True)


def read_skips(path):
    """(ids, line keys) from a skip file: a line of 16 hex drops that finding, `line:<12 hex>` drops any
    flag that touches that line. Exits on any other line."""
    ids, keys = set(), set()
    try:
        lines = Path(path).read_text(encoding="utf-8").splitlines()
    except OSError as e:
        sys.exit(f"knowledge-reads: cannot read --skip-ids: {e}")
    for n, l in enumerate(lines, 1):
        l = l.strip()
        if not l:
            continue
        if re.fullmatch(r"[0-9a-f]{16}", l):
            ids.add(l)
        elif re.fullmatch(r"line:[0-9a-f]{12}", l):
            keys.add(l[5:])
        else:
            sys.exit(f"knowledge-reads: {path}:{n}: not an id (16 hex) nor line:<12 hex>: {l[:40]}")
    return ids, keys


# --- what a run writes -------------------------------------------------------------------------------

def sorted_items(got):
    return sorted(got, key=lambda p: (p[0]["type"] != "fix", p[0]["domain"], p[0]["id"]))


def write_items(got_items, out_dir, record):
    """items.md: every item as a person reads it, with its lines and the calls' reasons."""
    quote = lambda l: f"`{l['file']}:{l['line']}` — {l['text']}"
    c = record["counts"]
    head = (f"Read on {record['today']} at commit {record['commit']}: {c['flags']} flags, {c['fixes']} fixes waiting "
            f"for a yes, {c['questions']} questions, {c['none']} judged no inconsistency, {c['gaps_counted']} gaps "
            f"counted and not asked, {c['skipped_ids']} skipped as already known, {c['carried']} carried from a run "
            f"that ended before its outbox; {record['calls']} calls, ${record['dollars']:.2f}, {record['lost']} lost"
            + (f"; stopped at the {record['stopped']}" if record["stopped"] else "") + ". Nothing was changed in the notes.")
    out = [f"# Read of {record['today']}", "", head, ""]
    for n, (it, d) in enumerate(got_items, 1):
        out += [f"## {n}. {'Fix' if it['type'] == 'fix' else 'Question'} for {it['ask']} — {it['domain']} ({it['id']})", "",
                it["question"], ""] + [f"- {a['label']} — {a['change']}" for a in it["answers"]] + [""]
        if it["type"] == "fix":
            ch = it["change"]
            out += ["Change:"] + [f"- {quote(l)}" for l in ch["wrong"]]
            out += ["", f"To: {ch['correction']}", "", f"Ground: {ch['ground']}. Settled by:"]
            out += [f"- {quote(l)}" for l in ch["settled_by"]]
            why = (d.get("confirm") or {}).get("why")
            out += ["", f"Confirmed: {why}" if why else "Confirmed."]
        else:
            out += ["Lines:"] + [f"- {quote(l)}" for l in it["lines"]]
            if d.get("blocks"):
                out += ["", f"Blocks: {d['blocks']}"]
            if d.get("held"):
                out += ["", f"A fix was proposed and held back: {d['held']}."]
        out += ["", f"Tried: {it['tried']}"]
        out += ["", f"Found by the {d.get('read')} read of {d.get('slice')}." + (f" {d['why']}" if d.get("why") else ""), ""]
    (out_dir / "items.md").write_text("\n".join(out).rstrip() + "\n", encoding="utf-8")


def on_term(signum, frame):
    """SIGTERM: kill the agent processes, start no call, and leave through the cleanup."""
    TERMINATED.set()
    if CHILDREN:
        CHILDREN.kill_all()
    raise SystemExit(128 + signum)


def plan_words(job, copy):
    """The words of the pages or lines a read sends."""
    kind, _, a = job
    if kind in ("folder", "gaps"):
        return words(a["files"], copy)
    return sum(len(r[-1].split()) for r in a["rows"])


def main():
    global CHILDREN
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("command", choices=["plan", "run"])
    ap.add_argument("--root", default=str(ROOT), help="the checkout whose pages are read")
    ap.add_argument("--since", help="read only what changed since this commit")
    ap.add_argument("--domains", help="comma-separated domain folders; default: every domain")
    ap.add_argument("--kinds", help="default: folder,gaps,thing; with --since: change")
    ap.add_argument("--pairs", type=int, help=f"pairs of domains read together; default {PAIRS}, with --since 0")
    ap.add_argument("--things", type=int, help=f"names read across domains; default {THINGS}, with --since 20")
    ap.add_argument("--routine", action="store_true", help="do what is due: the change read, the gap read, the cycle")
    ap.add_argument("--state", help="the routine's state; default local/knowledge-reads/state.json in the main checkout")
    ap.add_argument("--settings", help="default: knowledge-reads.json at the root of the checkout read, when it exists")
    ap.add_argument("--members", help='"Name,Name": whom a question about their own fact goes to')
    ap.add_argument("--max-gap-questions", type=int, help="gap flags that become questions; default 3")
    ap.add_argument("--skip-ids", help="a file of ids and line:<key> lines: their flags are dropped before any decide call")
    ap.add_argument("--pace", type=float, help="points spending may run ahead of a usage window's elapsed share")
    ap.add_argument("--no-pace", action="store_true", help="no pace guard, whatever the settings say")
    ap.add_argument("--pace-wait", type=float, default=20, help="minutes to wait on the five-hour window; default 20")
    ap.add_argument("--subject", help='who the pages serve, as a common noun; default "its people"')
    ap.add_argument("--today", default=time.strftime("%Y-%m-%d"))
    ap.add_argument("--out", help="a new or empty directory; default tmp/knowledge-reads/<date>-<time>-<pid> in the main checkout")
    ap.add_argument("--budget", type=float, help="dollars; no call starts past it")
    ap.add_argument("--minutes", type=float, help="wall clock; no call starts after it")
    ap.add_argument("--jobs", type=int, default=3)
    ap.add_argument("--model", help="default: the claude production tier of models.json, else opus")
    ap.add_argument("--no-decide", action="store_true", help="stop after the reads: flags only")
    a = ap.parse_args()
    started = time.time()

    root = Path(a.root).resolve()
    conf = load_settings(Path(a.settings).resolve() if a.settings else root / "knowledge-reads.json", bool(a.settings))
    if a.pace is not None and a.pace < 0:
        sys.exit("knowledge-reads: --pace takes 0 points or more")
    if a.max_gap_questions is not None and a.max_gap_questions < 0:
        sys.exit("knowledge-reads: --max-gap-questions takes 0 or more")
    subject = a.subject or conf.get("subject") or "its people"
    members = [m.strip() for m in a.members.split(",") if m.strip()] if a.members is not None else conf.get("members", [])
    pace = None if a.no_pace else a.pace if a.pace is not None else conf.get("pace")
    max_gaps = a.max_gap_questions if a.max_gap_questions is not None else conf.get("max_gap_questions", 3)
    r = git(root, "rev-parse", "--verify", "HEAD^{commit}")
    if r.returncode != 0:
        sys.exit(f"knowledge-reads: {root} has no commit to read")
    commit = r.stdout.strip()                       # the one commit this run reads, whatever lands meanwhile
    knowledge_folder(root, commit)
    model = a.model or production_model(root)
    short = git(root, "rev-parse", "--short", commit).stdout.strip()
    doms = domains_of(root, commit, a.domains.split(",") if a.domains else conf.get("domains"))
    main_root = main_checkout(root)
    if a.routine:
        if a.command != "run":
            sys.exit("knowledge-reads: the routine is `run --routine`")
        if a.since or a.kinds or a.no_decide:
            sys.exit("knowledge-reads: the routine takes no --since, --kinds or --no-decide: it reads what is due")
    changed = None
    if a.since:
        changed = {f: ls for f, ls in changed_lines(root, a.since, commit).items() if f.split("/")[1] in doms}
    if a.kinds is None:
        a.kinds = "change" if a.since else "folder,gaps,thing"
    if a.pairs is None:
        a.pairs = 0 if a.since else PAIRS
    if a.things is None:
        a.things = 20 if a.since else THINGS
    kinds = [k for k in a.kinds.split(",") if k]
    bad = [k for k in kinds if k not in ("change", "folder", "gaps", "thing")]
    if "change" in kinds and not a.since and not a.routine:
        sys.exit("knowledge-reads: the change read needs --since <commit>")
    if bad:
        sys.exit(f"knowledge-reads: unknown kind: {', '.join(bad)}")
    skip_ids, skip_keys = read_skips(a.skip_ids) if a.skip_ids else (set(), set())

    lock = None
    if a.routine and a.command == "run":
        state_path = Path(a.state).resolve() if a.state else main_root / "local" / "knowledge-reads" / "state.json"
        state_path.parent.mkdir(parents=True, exist_ok=True)
        lock = take_lock(state_path.with_name(state_path.name + ".lock"))
        if lock is None:
            print(f"knowledge-reads: another run holds {state_path}.lock; nothing done", file=sys.stderr)
            return 5
    if a.command == "run":
        if a.out:
            out_dir = Path(a.out).resolve()
            if out_dir.exists() and (not out_dir.is_dir() or any(out_dir.iterdir())):
                sys.exit(f"knowledge-reads: --out {out_dir} is not a new or empty directory: a run's directory is its own")
        else:
            out_dir = main_root / "tmp" / "knowledge-reads" / f"{time.strftime('%Y%m%d-%H%M%S')}-{os.getpid()}"
        out_dir.mkdir(parents=True, exist_ok=bool(a.out))

    sweep(tempfile.gettempdir())
    work = Path(tempfile.mkdtemp(prefix="knowledge-reads-"))       # outside the repository: the agent sees notes only
    (work / ".owner").write_text(str(os.getpid()))
    signal.signal(signal.SIGTERM, on_term)
    copies = [work / "notes"]
    try:
        copy = work / "notes"
        notes = copy_notes(root, doms, copy, commit)
        if changed is not None:                    # a page the copy leaves out is no changed page
            changed = {f: ls for f, ls in changed.items() if f in notes}
        if a.command == "plan":
            jobs = plan(copy, doms, kinds, changed, a.pairs, a.things)
            print(f"{len(notes)} notes in {len(doms)} domains under {FOLDER}/; {len(jobs)} reads"
                  + (f"; {len(changed)} notes changed since {a.since}" if changed is not None else ""))
            for kind, label, args in jobs:
                size = len(args["rows"]) if kind in ("thing", "change") else len(args["files"])
                print(f"  {kind:6s} {label}  ({size} {'notes' if kind in ('folder', 'gaps') else 'lines'})")
            by = OrderedDict()
            for job in jobs:
                n, w = by.get(job[0], (0, 0))
                by[job[0]] = (n + 1, w + plan_words(job, copy))
            print("calls: " + ("; ".join(f"{k} {n} ({w:,} words)" for k, (n, w) in by.items()) or "none")
                  + f"; {sum(w for _, w in by.values()):,} words in all, with {model}")
            print("then: a decide call for each flag that is no gap (a second to confirm a fix, one more to word "
                  "a question out of shape), and one call to pick the gap questions")
            return 0
        CHILDREN = Children()
        deadline = started + a.minutes * 60 if a.minutes is not None else None
        runner = Runner(copy, out_dir, model, a.budget, pace=pace, pace_wait=a.pace_wait, deadline=deadline, notes=notes)
        run = Run(runner, subject, a.today, members, skip_ids, skip_keys, decide=not a.no_decide)
        cycle, state, extra = None, None, []
        if a.routine:
            state = load_state(state_path)
            routine = Routine(run, root, doms, commit, copy, notes, work, state, state_path, a.jobs, max_gaps)
            run.count("carried", len(state["pending"]))
            did, cycle = routine.go()
            extra = routine.notes
            copies = [c for c, _ in routine.copies.values()]
            got_items = []
            for p in state["pending"]:                     # found again in the notes this run reports on
                item = reanchor_item(copy, p["item"])
                if item is None:
                    run.count("overtaken")
                else:
                    got_items.append((item, p["record"]))
        else:
            made, gaps = [], []

            def ended(job, status, flags, got):
                gaps.extend(flags)
                made.extend(got)
            run_jobs(run, runner, plan(copy, doms, kinds, changed, a.pairs, a.things), a.jobs, ended)
            if gaps and run.decide and not runner.stopped:
                made.extend(pick_gaps(run, gaps, max_gaps)[1])
            got_items, did = made, kinds
        got_items = sorted_items(got_items)
        record = {"today": a.today, "commit": short, "did": did, "calls": runner.calls,
                  "dollars": round(runner.dollars, 4), "lost": runner.lost(), "answered": runner.answered(),
                  "repeated": run.repeated, "stopped": runner.stopped,
                  "counts": dict(run.counts), "cycle": cycle}
        save_json(out_dir / "outbox.json", {"run": record, "items": [p[0] for p in got_items]})
        if state is not None:                               # delivered: the outbox is on disk
            state["pending"] = []
            save_json(state_path, state)
        save_json(out_dir / "flags.json", run.flags)
        save_json(out_dir / "decisions.json", run.decided)
        write_items(got_items, out_dir, record)
        undecided = sum(1 for d in run.decided if d.get("decision") is None)
        save_json(out_dir / "run.json", dict(record, commit_full=commit, since=a.since, domains=doms, kinds=kinds,
                                             routine=a.routine, subject=subject, members=members, pace=pace,
                                             folder=FOLDER, model=model,
                                             failed=runner.failed, unusable=runner.unusable, undecided=undecided,
                                             gauge=runner.t["why"], gave_up=run.gave_up, notes=extra,
                                             seconds=round(time.time() - started)))
        c = run.counts
        print(f"{c['flags']} flags, {c['fixes']} fixes waiting for a yes, {c['questions']} questions, {c['none']} none, "
              f"{c['gaps_counted']} gaps counted, {c['skipped_ids']} skipped, {undecided} undecided; "
              f"{runner.calls} calls, ${runner.dollars:.2f}, {runner.lost()} lost"
              + (f"; stopped at the {runner.stopped}" + (f" ({runner.t['why']})" if runner.t["why"] else "") if runner.stopped else "")
              + f"; {out_dir}")
        if runner.lost():
            return 3
        return 4 if runner.stopped == "gauge" else 0
    finally:
        if CHILDREN:
            CHILDREN.kill_all()
            CHILDREN.close()
        forget(copies)
        shutil.rmtree(work, ignore_errors=True)
        if lock is not None:
            os.close(lock)


if __name__ == "__main__":
    sys.exit(main())
