#!/usr/bin/env python3
"""The needs-human ledger: what an agent could not settle alone and waits for a person.

Readers add items (`take` an outbox, `add` one from a session); the asking presents each
person their next item; an answer finds here exactly what it means, since it names only an
item id and an answer's number. Procedure: the exobrain-needs-human skill; the mechanism:
knowledge/exobrain/needs-human.md.

An item is kept whole as its reader wrote it, plus where it stands:
  id        16 hex digits, stable for the same finding on another day
  kind      one of KINDS below
  source    the reader that raised it
  for       the member it is routed to, once, when taken in
  question  what is asked, in plain words
  answers   2 to 4 choices, each {"label", "change"}: what choosing it changes
  tried     what was looked up before asking, and why that did not settle it (required)
  keys      one 12-hex key per line of a file the item flags (line_key below)
  status    queued -> sent -> answered | declined | stale, as the item's kind allows
  apply     set on an answer recorded before its change is made: "waiting" until an agent
            makes the change, then "done" (`answer --later`, `unapplied`, `applied`)
  proposed  optional: an answer a reader found and could not apply alone, {answer: the index
            of one of answers, evidence: [{file, line, text}], why}; the item still waits
            for a person (scripts/knowledge-reads-job.py's resolve step sets it)
  asked_of  optional: whom the reader meant to ask, when a proposal routed the item elsewhere
  and the kind's own fields, read only by that kind's handling.

Kinds (KINDS):
  knowledge-fix       a correction to a domain, applied only on the curator's yes and only
                      while its lines read as found. Routed to the curator. Own fields:
                      change {wrong: [{file, line, text}], correction, ground, settled_by}
  knowledge-question  what only a person can settle about a domain. Routed to the member
                      it names; `everyone`, a non-member or no name: the curator. Own
                      field: lines [{file, line, text}], where the fact was seen
  decision            a keep, change or remove decision about the repository that only a
                      person can make, raised by a reader such as the repository audit.
                      Routed to the member it names, else the curator. Own field: lines
                      [{file, line, text}], optional, what the decision is about; `check`
                      reads them before a waiting answer is applied

Status:
  stale     a fix, or a decision, whose lines no longer read as recorded; a reader may
            raise it again
  accepted  reserved for a kind that keeps an item as a known risk: accepted {reason,
            review_by}; no kind allows it yet

Outbox (taken by `take`, a reader's output, items kept whole):
  {"run": {"today": "YYYY-MM-DD", "commit": "<short sha>", ...},
   "items": [{"id", "keys", "type": "fix"|"question" (or "kind"), "ask": "<member>|everyone",
              "domain", "question", "answers", "tried", "change"|"lines", ...}]}
  `type` maps to the kind, `ask` to `for`. A malformed item is refused and named; the rest
  is still taken.

Settings: needs-human.json at the repository root (--settings overrides): members, curator
(one of members), per_person_daily. The ledger keeps members and curator from the last
take or add; before that, it reads them from the settings.

Subcommands:
  settings                      the checked settings, as JSON
  take <outbox> --source S [--members A,B] [--curator A]
                                take in an outbox; ids held are dropped, stale ones reopened
  add --kind K --question Q --answer LABEL CHANGE (2-4 times) --tried T
      [--source S] [--for P] [--domain D] [--line FILE:N ...]
      [--correction C] [--ground G] [--settled-by FILE:N ...] [--root DIR]
                                one item from a session; prints its id. --line marks the
                                lines it flags (a fix's wrong lines), read from --root
  skip-ids [--source S]         a reader's skip list, one a line: the id of every item
                                never to be raised again (answered, declined, accepted),
                                and `line:<key>` for each key of every open item
  next <person>                 the item to present now, or nothing (the reason on stderr):
                                nothing while one is sent and unsettled, nor after
                                per_person_daily were sent that day
  sent <id>                     mark it asked
  other <id>                    mark it waiting for a typed answer
  check <id> [--root <dir>]     does each line a fix would change, or a decision is
                                about, still read as recorded? exit 0 yes, 3 no; the
                                lines as JSON either way
  answer <id> <n|other> --result <line>   settle it with that answer, its change made
  answer <id> <n|other> --later [--note <line>]
                                record the answer and leave its change for an agent's
                                next run; --note keeps a typed answer's words
  unapplied [--source S]        answered items whose change waits, oldest first (JSON)
  applied <id> --result <line>  the waiting change is made: say what changed, and where
  decline <id> [--result <line>]          settle it as refused; never raised again
  stale <id> --result <line>              settle an item whose lines changed since,
                                also one whose answer waited to be applied
  assign <id> <person>          route a queued item to another member
  get <id>                      one item
  open [<person>]               items not settled, oldest first
  counts                        items waiting per person and per kind, items stuck,
                                answers waiting to be applied (JSON)

State: local/needs-human/ledger.json in the main checkout (NEEDS_HUMAN_LOCAL names another
directory), behind ledger.lock beside it: a write waits for any other reader or writer, so
a job taking in an outbox and a session settling an item never lose each other's change.
A read takes nothing when the directory does not exist. Times are the machine's local time
(NEEDS_HUMAN_NOW pins it).
"""

from __future__ import annotations

import argparse
import fcntl
import hashlib
import json
import os
import re
import subprocess
import sys
from datetime import datetime, timedelta
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
STUCK_DAYS = 3            # sent and unanswered this long: that person's queue is blocked
OPEN = ("queued", "sent")
NEVER_AGAIN = ("answered", "declined", "accepted")
ID = re.compile(r"^[0-9a-f]{16}$")
KEY = re.compile(r"^[0-9a-f]{12}$")
WRITES = ("take", "add", "sent", "other", "answer", "decline", "stale", "assign", "applied")
TYPES = {"fix": "knowledge-fix", "question": "knowledge-question"}


def die(msg: str, code: int = 1) -> None:
    print(f"needs-human: {msg}", file=sys.stderr)
    sys.exit(code)


def show(entry) -> None:
    print(json.dumps(entry, ensure_ascii=False, indent=1))


# --------------------------------------------------------------------------- kinds

def lines_problem(lines, what: str, required: bool) -> str | None:
    if lines is None and not required:
        return None
    if not isinstance(lines, list) or (required and not lines) or not all(
            isinstance(w, dict) and isinstance(w.get("file"), str) and w["file"]
            and isinstance(w.get("line"), int) and not isinstance(w.get("line"), bool)
            and isinstance(w.get("text"), str) for w in lines):
        return f"{what} must be a {'non-empty ' if required else ''}list of lines, each with file, line and text"
    return None


def fix_problem(item: dict) -> str | None:
    change = item.get("change")
    if not isinstance(change, dict) or not str(change.get("correction") or "").strip():
        return "a fix needs change.correction"
    return lines_problem(change.get("wrong"), "a fix's change.wrong", True) \
        or lines_problem(change.get("settled_by"), "a fix's change.settled_by", False)


def question_problem(item: dict) -> str | None:
    return lines_problem(item.get("lines"), "a question's lines", False)


# Per kind: who it is routed to (the curator, or the member the item names), the statuses
# it may reach, its own required fields (`problem`), the lines `check` reads (`wrong`), and
# whether an answer that changes nothing must be a decline.
KINDS = {
    "knowledge-fix": {
        "route": "curator",
        "statuses": ("queued", "sent", "answered", "declined", "stale"),
        "problem": fix_problem,
        "wrong": lambda e: e["change"]["wrong"],
        "no_is_decline": True,
    },
    "knowledge-question": {
        "route": "named",
        "statuses": ("queued", "sent", "answered", "declined"),
        "problem": question_problem,
        "wrong": None,
        "no_is_decline": False,
    },
    "decision": {
        "route": "named",
        "statuses": ("queued", "sent", "answered", "declined", "stale"),
        "problem": question_problem,
        "wrong": lambda e: e.get("lines") or [],
        "no_is_decline": False,
    },
}


def kind_of(entry: dict) -> dict:
    k = KINDS.get(entry.get("kind"))
    if k is None:
        die(f"{entry.get('id')} is of kind {entry.get('kind')!r}, which this ledger does not know")
    return k


def allows(entry: dict, status: str) -> None:
    if status not in kind_of(entry)["statuses"]:
        die(f"{entry['id']} is a {entry['kind']}, which is never {status}")


def problem(item) -> str | None:
    """Why an item cannot be taken in, or None."""
    if not isinstance(item, dict):
        return "not an object"
    if not ID.match(str(item.get("id", ""))):
        return "id is not 16 hex digits"
    kind = item.get("kind") or TYPES.get(item.get("type"))
    if kind not in KINDS:
        return f"kind is none of {', '.join(KINDS)} (nor type fix or question)"
    if not str(item.get("question") or "").strip():
        return "no question"
    keys = item.get("keys", [])
    if not isinstance(keys, list) or not all(isinstance(k, str) and KEY.match(k) for k in keys):
        return "keys must be a list of 12-hex line keys"
    answers = item.get("answers")
    if not isinstance(answers, list) or not 2 <= len(answers) <= 4 or not all(
            isinstance(a, dict) and str(a.get("label") or "").strip() and isinstance(a.get("change"), str)
            for a in answers):
        return "answers must be 2 to 4, each with a label and a change"
    if not isinstance(item.get("tried"), str) or not item["tried"].strip():
        return "no tried: say what was looked up before asking and why it did not settle it"
    return proposed_problem(item) or KINDS[kind]["problem"](item)


def proposed_problem(item: dict) -> str | None:
    """Why an item's proposed answer is malformed, or None (also when it has none)."""
    if "proposed" not in item:
        return None
    p, n = item["proposed"], len(item["answers"])
    if not isinstance(p, dict) or not isinstance(p.get("answer"), int) or isinstance(p.get("answer"), bool) \
            or not 0 <= p["answer"] < n:
        return f"proposed.answer must be the index of one of the {n} answers"
    if not isinstance(p.get("why"), str) or not p["why"].strip():
        return "proposed.why must say how its evidence settles it"
    return lines_problem(p.get("evidence"), "proposed.evidence", True)


def line_key(file: str, text: str) -> str:
    """The key of one flagged line, from its file's path and its text: it survives the line moving.
    The same 12 hex characters scripts/knowledge-reads.py gives the line, so a line a session
    flagged is skipped by the reads as one they flagged themselves."""
    return hashlib.sha256(json.dumps([file, text.strip()], ensure_ascii=False).encode("utf-8")).hexdigest()[:12]


def finding_id(kind: str, question: str, lines: list) -> str:
    """16 hex characters: from the sorted (file, text) of the flagged lines, as the reads make it, so
    the same finding has one id whoever found it; from the kind and the question when no line is flagged."""
    if lines:
        key = sorted([w["file"], w["text"].strip()] for w in lines)
        return hashlib.sha256(json.dumps(key, ensure_ascii=False).encode("utf-8")).hexdigest()[:16]
    return hashlib.sha256("\n".join([kind, question]).encode("utf-8")).hexdigest()[:16]


# ------------------------------------------------------------------------ settings

def checked_settings(path: Path) -> tuple[dict | None, str | None]:
    """(the settings, None), or (None, what is wrong with them)."""
    where = f"settings {path}"
    try:
        s = json.loads(path.read_text(encoding="utf-8"))
    except OSError as e:
        return None, f"{where} unreadable: {e}"
    except ValueError as e:
        return None, f"{where} is not JSON: {e}"
    if not isinstance(s, dict):
        return None, f"{where} is not an object"
    problems = []
    members = s.get("members")
    if not isinstance(members, list) or not members or not all(
            isinstance(m, str) and m.strip() for m in members):
        problems.append("members must be a non-empty list of names")
    elif len({m.lower() for m in members}) != len(members):
        problems.append("members must not repeat a name")
    elif s.get("curator") not in members:
        problems.append("curator must be one of members")
    v = s.get("per_person_daily")
    if not isinstance(v, int) or isinstance(v, bool) or v < 1:
        problems.append("per_person_daily must be a whole number of at least 1")
    if problems:
        return None, f"{where}: " + "; ".join(problems)
    return s, None


def load_settings(path: Path) -> dict:
    s, error = checked_settings(path)
    if error:
        die(error)
    return s


def people_from_settings(state: dict, path: Path) -> None:
    """A ledger nothing was added to yet knows its members and curator from the settings."""
    if state.get("members"):
        return
    s, _ = checked_settings(path)
    if s:
        state["members"], state["curator"] = s["members"], s["curator"]


# --------------------------------------------------------------------------- state

def main_checkout() -> Path:
    """The main checkout: local/ is gitignored, so it exists there and in no worktree."""
    try:
        common = subprocess.run(["git", "-C", str(REPO), "rev-parse", "--path-format=absolute",
                                 "--git-common-dir"], capture_output=True, text=True,
                                check=True).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return REPO
    common = Path(common)
    return common.parent if common.name == ".git" else REPO


def local_dir() -> Path:
    override = os.environ.get("NEEDS_HUMAN_LOCAL")
    return Path(override) if override else main_checkout() / "local" / "needs-human"


def now() -> datetime:
    pinned = os.environ.get("NEEDS_HUMAN_NOW")
    if pinned:
        t = datetime.fromisoformat(pinned)
        return t if t.tzinfo else t.astimezone()
    return datetime.now().astimezone()


def stamp() -> str:
    return now().isoformat(timespec="seconds")


def ledger_file() -> Path:
    return local_dir() / "ledger.json"


def lock(exclusive: bool):
    """Hold ledger.lock for the rest of the process: exclusive for a write, shared for a read.
    A read where the directory does not exist creates nothing and holds nothing."""
    d = local_dir()
    if not exclusive and not d.is_dir():
        return None
    d.mkdir(parents=True, exist_ok=True)
    handle = open(d / "ledger.lock", "a")
    fcntl.flock(handle, fcntl.LOCK_EX if exclusive else fcntl.LOCK_SH)
    return handle


def load() -> dict:
    path = ledger_file()
    if path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    return {"members": [], "curator": None, "seq": 0, "items": {}}


def save(state: dict) -> None:
    path = ledger_file()
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=1, ensure_ascii=False), encoding="utf-8")
    tmp.replace(path)


def member(names: list, name: str) -> str | None:
    """The member's name as the settings spell it, matched case-insensitively."""
    for m in names:
        if m.lower() == name.strip().lower():
            return m
    return None


def route(kind: str, ask, members: list, curator: str) -> str:
    if KINDS[kind]["route"] == "curator":
        return curator
    return member(members, str(ask or "")) or curator


def admit(state: dict, item: dict, source: str, found_on, commit, report: dict) -> None:
    """Queue one checked item, routed; an id held and not stale is dropped."""
    held = state["items"].get(item["id"])
    if held and held["status"] != "stale":
        report["held"] += 1
        return
    kind = item.get("kind") or TYPES[item["type"]]
    state["seq"] += 1
    entry = dict(item)
    entry.update(kind=kind, source=source,
                 status="queued", seq=state["seq"], taken_at=stamp(),
                 found_on=found_on, commit=commit,
                 sent_at=None, waiting_at=None, done_at=None, choice=None, result=None)
    entry["for"] = route(kind, item.get("for") or item.get("ask"), state["members"], state["curator"])
    if held:
        entry["history"] = held.get("history", []) + [
            {k: held.get(k) for k in ("status", "done_at", "result")}]
        report["reopened"] += 1
    else:
        report["taken"] += 1
    state["items"][item["id"]] = entry


def set_people(state: dict, members: list, curator: str) -> None:
    if curator not in members:
        die(f"the curator {curator!r} is not among the members")
    state["members"], state["curator"] = members, curator


def take(args, settings: dict) -> None:
    try:
        outbox = json.loads(Path(args.outbox).read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        die(f"outbox unreadable: {e}")
    if not isinstance(outbox, dict) or not isinstance(outbox.get("items"), list):
        die("outbox has no items list")
    members = [m.strip() for m in args.members.split(",") if m.strip()] if args.members \
        else settings["members"]
    run = outbox.get("run") if isinstance(outbox.get("run"), dict) else {}
    state = load()
    set_people(state, members, args.curator or settings["curator"])
    report = {"taken": 0, "held": 0, "reopened": 0, "rejected": []}
    for i, item in enumerate(outbox["items"]):
        why = problem(item)
        if why:
            ident = item.get("id") if isinstance(item, dict) else None
            report["rejected"].append({"id": ident or f"#{i}", "why": why})
            continue
        admit(state, item, args.source, run.get("today"), run.get("commit"), report)
    save(state)
    show(report)


def read_line(root: Path, spec: str) -> dict:
    """FILE:N, read from the checkout at root, as {file, line, text}."""
    file, sep, n = spec.rpartition(":")
    if not sep or not file or not n.isdigit():
        die(f"a line is FILE:N, not {spec!r}")
    path = root / file
    try:
        text = path.read_text(encoding="utf-8").splitlines()
    except OSError as e:
        die(f"cannot read {file}: {e}")
    if not 0 < int(n) <= len(text):
        die(f"{file} has no line {n}")
    return {"file": file, "line": int(n), "text": text[int(n) - 1].strip()}


def add(args, settings: dict) -> None:
    kind = TYPES.get(args.kind, args.kind)
    if kind not in KINDS:
        die(f"kind must be one of {', '.join(KINDS)}")
    root = Path(args.root)
    lines = [read_line(root, s) for s in args.line or []]
    item = {"question": args.question.strip(), "tried": args.tried,
            "answers": [{"label": a[0], "change": a[1]} for a in args.answer or []],
            "keys": sorted({line_key(w["file"], w["text"]) for w in lines})}
    if args.domain:
        item["domain"] = args.domain
    if args.for_:
        item["ask"] = args.for_
    if kind == "knowledge-fix":
        item["change"] = {"wrong": lines, "correction": args.correction or "",
                          "settled_by": [read_line(root, s) for s in args.settled_by or []]}
        if args.ground:
            item["change"]["ground"] = args.ground
    elif lines:
        item["lines"] = lines
    item["id"] = finding_id(kind, item["question"], lines)
    item["kind"] = kind
    why = problem(item)
    if why:
        die(f"refused: {why}")
    state = load()
    set_people(state, settings["members"], settings["curator"])
    report = {"taken": 0, "held": 0, "reopened": 0}
    admit(state, item, args.source, now().date().isoformat(), None, report)
    if report["held"]:
        print(f"held already: {item['id']} is {state['items'][item['id']]['status']}", file=sys.stderr)
    save(state)
    print(item["id"])


# --------------------------------------------------------------------------- reads

def pending(state: dict, person: str | None = None) -> list:
    out = [e for e in state["items"].values()
           if e["status"] in OPEN and (person is None or e["for"] == person)]
    return sorted(out, key=lambda e: e["seq"])


def unapplied(state: dict, source: str | None = None) -> list:
    """Answered items whose change no agent has made yet, oldest answer first."""
    out = [e for e in state["items"].values()
           if e["status"] == "answered" and e.get("apply") == "waiting"
           and (source is None or e.get("source") == source)]
    return sorted(out, key=lambda e: (e["done_at"] or "", e["seq"]))


def next_item(state: dict, name: str, daily: int) -> None:
    person = member(state["members"], name)
    if person is None:
        print(f"nothing: {name} is not a member the ledger knows", file=sys.stderr)
        return
    items = pending(state, person)
    sent = [e for e in items if e["status"] == "sent"]
    if sent:
        print(f"nothing: {person} has {sent[0]['id']} open, sent {sent[0]['sent_at']}", file=sys.stderr)
        return
    today = now().date()
    count = sum(1 for e in state["items"].values() if e["for"] == person and e["sent_at"]
                and datetime.fromisoformat(e["sent_at"]).date() == today)
    if count >= daily:
        print(f"nothing: {person} was sent {count} items today, the most a day", file=sys.stderr)
        return
    queued = [e for e in items if e["status"] == "queued"]
    if not queued:
        print(f"nothing: {person} has nothing queued", file=sys.stderr)
        return
    show(queued[0])


def check(entry: dict, root: Path) -> None:
    wrong = kind_of(entry)["wrong"]
    if wrong is None:
        die(f"{entry['id']} is a {entry['kind']}; only a fix or a decision has lines to check")
    lines, holds = [], True
    for w in wrong(entry):
        want = w["text"].strip()
        path = root / w["file"]
        found = None
        if path.is_file():
            text = path.read_text(encoding="utf-8").splitlines()
            if 0 < w["line"] <= len(text) and text[w["line"] - 1].strip() == want:
                found = w["line"]
            else:
                at = [n for n, line in enumerate(text, 1) if line.strip() == want]
                found = at[0] if len(at) == 1 else None
        lines.append({"file": w["file"], "line": w["line"], "now_at": found,
                      "reads_as_recorded": found is not None})
        holds = holds and found is not None
    show({"id": entry["id"], "holds": holds, "lines": lines})
    sys.exit(0 if holds else 3)


def counts(state: dict) -> None:
    t = now()
    open_items = pending(state)
    waiting: dict[str, int] = {}
    kinds: dict[str, int] = {}
    for e in open_items:
        waiting[e["for"]] = waiting.get(e["for"], 0) + 1
        kinds[e["kind"]] = kinds.get(e["kind"], 0) + 1
    stuck = []
    for e in open_items:
        if e["status"] == "sent":
            waited = t - datetime.fromisoformat(e["sent_at"])
            if waited >= timedelta(days=STUCK_DAYS):
                stuck.append({"id": e["id"], "for": e["for"], "sent_at": e["sent_at"],
                              "days": waited.days})
    settled: dict[str, int] = {}
    for e in state["items"].values():
        if e["status"] not in OPEN:
            settled[e["status"]] = settled.get(e["status"], 0) + 1
    show({"curator": state["curator"], "waiting": waiting, "kinds": kinds,
          "stuck": stuck, "settled": settled, "unapplied": len(unapplied(state))})


# ---------------------------------------------------------------------------- main

def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--settings", default=str(REPO / "needs-human.json"))
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("settings")
    t = sub.add_parser("take")
    t.add_argument("outbox")
    t.add_argument("--source", required=True)
    t.add_argument("--members")
    t.add_argument("--curator")
    a = sub.add_parser("add")
    a.add_argument("--kind", required=True)
    a.add_argument("--question", required=True)
    a.add_argument("--answer", nargs=2, action="append", metavar=("LABEL", "CHANGE"))
    a.add_argument("--tried", required=True)
    a.add_argument("--source", default="session")
    a.add_argument("--for", "--ask", dest="for_")
    a.add_argument("--domain")
    a.add_argument("--line", action="append", metavar="FILE:N")
    a.add_argument("--correction")
    a.add_argument("--ground")
    a.add_argument("--settled-by", action="append", metavar="FILE:N")
    a.add_argument("--root", default=str(REPO))
    sub.add_parser("skip-ids").add_argument("--source")
    n = sub.add_parser("next")
    n.add_argument("person")
    n.add_argument("--per-person-daily", type=int)
    for name in ("sent", "other", "get"):
        sub.add_parser(name).add_argument("id")
    c = sub.add_parser("check")
    c.add_argument("id")
    c.add_argument("--root", default=str(REPO))
    an = sub.add_parser("answer")
    an.add_argument("id")
    an.add_argument("choice")
    an.add_argument("--result")
    an.add_argument("--later", action="store_true")
    an.add_argument("--note")
    sub.add_parser("unapplied").add_argument("--source")
    ap = sub.add_parser("applied")
    ap.add_argument("id")
    ap.add_argument("--result", required=True)
    d = sub.add_parser("decline")
    d.add_argument("id")
    d.add_argument("--result")
    s = sub.add_parser("stale")
    s.add_argument("id")
    s.add_argument("--result", required=True)
    g = sub.add_parser("assign")
    g.add_argument("id")
    g.add_argument("person")
    sub.add_parser("open").add_argument("person", nargs="?")
    sub.add_parser("counts")
    args = p.parse_args()

    if args.cmd == "settings":
        show(load_settings(Path(args.settings)))
        return
    held = lock(args.cmd in WRITES)  # noqa: F841 — held until the process ends
    if args.cmd == "take":
        needs = not (args.members and args.curator)
        take(args, load_settings(Path(args.settings)) if needs else {})
        return
    if args.cmd == "add":
        add(args, load_settings(Path(args.settings)))
        return
    state = load()
    if args.cmd in ("next", "open", "counts", "assign"):
        people_from_settings(state, Path(args.settings))
    if args.cmd == "skip-ids":
        for e in sorted(state["items"].values(), key=lambda e: e["seq"]):
            if args.source and e.get("source") != args.source:
                continue
            if e["status"] in NEVER_AGAIN:
                print(e["id"])
            elif e["status"] in OPEN:
                for k in e.get("keys") or []:
                    print(f"line:{k}")
        return
    if args.cmd == "next":
        daily = args.per_person_daily or load_settings(Path(args.settings))["per_person_daily"]
        next_item(state, args.person, daily)
        return
    if args.cmd == "open":
        person = member(state["members"], args.person) if args.person else None
        if args.person and person is None:
            die(f"{args.person} is not a member the ledger knows")
        show(pending(state, person))
        return
    if args.cmd == "counts":
        counts(state)
        return
    if args.cmd == "unapplied":
        show(unapplied(state, args.source))
        return

    entry = state["items"].get(args.id)
    if entry is None:
        die(f"no item {args.id}")
    if args.cmd == "get":
        show(entry)
        return
    if args.cmd == "check":
        check(entry, Path(args.root))
    waits = entry["status"] == "answered" and entry.get("apply") == "waiting"
    if args.cmd == "applied":
        if not waits:
            die(f"{args.id} has no answer waiting to be applied: it is {entry['status']}")
        entry.update(apply="done", applied_at=stamp(), result=args.result.replace("\n", " ").strip())
        save(state)
        show(entry)
        return
    if waits and args.cmd == "stale":
        allows(entry, "stale")
        entry.update(status="stale", apply=None, done_at=stamp(),
                     result=args.result.replace("\n", " ").strip())
        save(state)
        show(entry)
        return
    if entry["status"] not in OPEN:
        if waits:
            die(f"{args.id} answered at {entry['done_at']}; its change waits to be applied")
        die(f"{args.id} already {entry['status']} at {entry['done_at']}: {entry['result']}")

    if args.cmd == "sent":
        if entry["status"] == "sent":
            die(f"{args.id} already sent at {entry['sent_at']}")
        entry.update(status="sent", sent_at=stamp())
    elif args.cmd == "other":
        entry.update(status="sent", sent_at=entry["sent_at"] or stamp(), waiting_at=stamp())
    elif args.cmd == "answer":
        allows(entry, "answered")
        if args.choice != "other":
            try:
                n = int(args.choice)
            except ValueError:
                die(f"choice must be an answer's number or 'other', not {args.choice!r}")
            if not 0 <= n < len(entry["answers"]):
                die(f"{args.id} has no answer {n}")
            if kind_of(entry)["no_is_decline"] and \
                    entry["answers"][n]["change"].strip().lower() == "nothing":
                die(f"answer {n} of {args.id} changes nothing: decline it instead")
        if args.later:
            if args.result:
                die("--later records an answer whose change is not made yet: it takes no --result")
            if args.choice == "other" and not (args.note or "").strip():
                die("a typed answer recorded --later needs its words: --note")
            entry.update(status="answered", done_at=stamp(), choice=args.choice, result=None,
                         apply="waiting", note=(args.note or "").replace("\n", " ").strip() or None)
        else:
            if not (args.result or "").strip():
                die("an answer needs --result (what changed, and where), or --later")
            entry.update(status="answered", done_at=stamp(), choice=args.choice,
                         result=args.result.replace("\n", " ").strip())
    elif args.cmd == "decline":
        allows(entry, "declined")
        entry.update(status="declined", done_at=stamp(),
                     result=(args.result or "declined").replace("\n", " ").strip())
    elif args.cmd == "stale":
        allows(entry, "stale")
        entry.update(status="stale", done_at=stamp(), result=args.result.replace("\n", " ").strip())
    elif args.cmd == "assign":
        if entry["status"] != "queued":
            die(f"{args.id} is {entry['status']}; only a queued item is reassigned")
        person = member(state["members"], args.person)
        if person is None:
            die(f"{args.person} is not a member the ledger knows")
        entry["for"] = person
    save(state)
    show(entry)


if __name__ == "__main__":
    main()
