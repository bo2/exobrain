#!/usr/bin/env python3
"""knowledge-reads-job.py — one routine read of the domains, for a scheduler: read, research each
question in the repository, put what needs a person into the needs-human ledger, say one line.

In order: fast-forwards this checkout (a note when it cannot); writes the ledger's skip list
(`scripts/needs-human.py skip-ids`, of every source: a line any open item flags is not asked about
again); runs the routine read (`scripts/knowledge-reads.py run --routine`) with knowledge-reads.json
and the members of the ledger's settings; runs the resolve step on the outbox the reader left; takes
that outbox into the ledger (`take --source knowledge-reads`) whenever the reader left one, whatever
its exit; prunes its run directories past KEEP_DAYS, since they quote the pages. Changes no page and
knows no channel.

The resolve step. Each question of the outbox, at most --resolve-max a run in outbox order, goes to
one agent call through the reader's own Runner (its CLI, flags and confinement, its model, its budget,
pace and clock guards; KNOWLEDGE_READS_CLAUDE_BIN and KNOWLEDGE_READS_GAUGE replace the CLI and the
gauge). The call runs in a copy made with `git archive`: this repository's tracked files at the commit
read and, for each clone named in "clones" of knowledge-reads.json (or --clones a,b) and found under
src/ of the main checkout, that clone's tracked files at its HEAD under src/<name>/ of the copy; a
named clone that is missing is noted in the line. Nothing git does not track reaches the call,
and it reads nothing outside the copy: Read, Grep and Glob only, no writes, no commands, no network.
It is shown the question, its answers, its lines, what was tried and the git history of its lines,
and replies:

  {"settled": true | false, "answer": <index into answers> | null,
   "evidence": [{"file", "line", "text"}], "why": "<one sentence>",
   "looked_at": "<one or two sentences: what it looked at and what that showed>"}

Then, by code. A settled reply whose every evidence line reads so (stripped) at that line of the copy,
and that cites at least one line the item does not flag itself, gives the item

  proposed  {"answer", "evidence", "why"}
  asked_of  whom the reader meant to ask

and `ask` (and `for`, when set) becomes the curator, so the ledger routes it there. It stays a
question with its answers as they were; nothing is applied. Any other well-formed reply leaves it
unsettled. Either way the reply's `looked_at` is appended to the item's `tried`. A lost or malformed
reply, or a call that read outside the copy or a file named like a secret (.env, a key, credentials;
a second guard), leaves the item as the reader wrote it. Questions past the cap, or after a stop at
the pace line, the budget, the clock or the gauge, pass through untouched. The outbox taken is then `outbox.resolved.json` beside the
reader's, its run block gaining

  resolve   {"asked", "proposed", "unsettled", "lost", "skipped", "stopped": null | <why>}

and resolve.json in the run directory keeps each question's reply and outcome. --no-resolve takes the
reader's outbox as it is.

The clock: no call of either step starts later than --minutes after the job's start; with the resolve
step on, the reader is given up to RESOLVE_MINUTES less (at most a third), so the step has time of its own. --budget, in
dollars, goes to the reader, and what the reader leaves of it to the resolve step.

Prints one line: the items waiting for a person, per person and per kind; items new today; for how
many questions the resolve step proposed an answer; how far the month's full read is; a stop; a
person who has left an item unanswered for days; and what could not run. A reader exit of 4 (the
usage gauge could not be read, with the reader's reason from its stderr), 5 (another run holds the
reader's lock) or anything else but 0 and 3 (a crash, with its last line) is a failure. On 3, calls
lost, the line always names the loss, and the outbox says what it is: a failure when a job's loss is
a repeated one, when no call was answered, when the gauge stopped the run too, or when the outbox
does not say; otherwise a warning, since a lost job is read again in a later run.

The line opens with `failed — ` and the exit is 1 when the run could not do its job: a reader
failure, a run past its time, no outbox, the settings or the ledger refusing, a crash of the resolve
step. It opens with `attention — ` and the exit is 0 when calls were lost and nothing failed.
Otherwise the exit is 0, a stop at the pace line, the budget or the clock included, and calls the
resolve step lost.

Runs   tmp/knowledge-reads/routine-<YYYY-MM-DD-HHMMSS>/ in the main checkout (gitignored): the skip
       list, the reader's logs, reader/ (the directory the reader writes, outbox.resolved.json
       included), resolve.json and resolve/ (the step's transcripts)
State  local/knowledge-reads/state.json in the main checkout, the reader's own (KNOWLEDGE_READS_LOCAL
       names another directory); the ledger is scripts/needs-human.py's

Usage: knowledge-reads-job.py [--settings <file>] [--ledger-settings <file>] [--minutes N]
                              [--budget <dollars>] [--resolve-max N] [--no-resolve] [--clones a,b]
"""

from __future__ import annotations

import argparse
import copy as copying
import importlib.util
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timedelta
from pathlib import Path, PurePosixPath

REPO = Path(__file__).resolve().parent.parent
LEDGER = REPO / "scripts" / "needs-human.py"
READER = REPO / "scripts" / "knowledge-reads.py"
SOURCE = "knowledge-reads"
MINUTES = 45
RESOLVE_MAX = 10
RESOLVE_MINUTES = 10
CALL_SECONDS = 600
KEEP_DAYS = 14
HISTORY_LINES = 40
RUN_NAME = re.compile(r"^routine-(\d{4}-\d{2}-\d{2})-\d{6}(-\d+)?$")
STOPS = {"pace": "the pace line", "budget": "the budget", "clock": "the clock", "gauge": "the usage gauge",
         "signal": "a signal"}
KIND_WORDS = {"knowledge-fix": ("fix", "fixes"), "knowledge-question": ("question", "questions")}
SECRET = re.compile(r"(^|/)(\.env(\.(?!example$)[^/]*)?|[^/]*\.(pem|key|p12|pfx)|id_(rsa|dsa|ecdsa|ed25519)[^/]*|"
                    r"\.netrc|\.npmrc|\.pgpass|credentials(\.json)?)$", re.I)

RESOLVE = """A reader of a knowledge base kept for {subject} (Markdown pages under `{folder}/` in the current
directory, with the rest of the repository they live in) is about to put a question to a person. Before
it does, find out whether the repository already answers it. Today is {today}; the repository is as it
stood at commit {commit}.

The question, as the person would read it:
  {question}
Its answers:
{answers}
Where the reader saw it:
{lines}
What the reader already checked: {tried}
{history}
Look where an answer would be written down: the other domains under `{folder}/`, the files the pages
cite as their sources when those are files in this repository{clones}. Read the files you rely on;
never answer from memory or from the wording of the question. Read no file that holds a secret (an
.env file, a key, credentials).

The repository settles the question only when lines you have read say which answer holds, as a
recorded fact with its date or its source: not a plan, an intention or a guess, and not the lines
where the reader saw the question, which are what is in doubt. What only the person can know (what
they want, prefer or intend, or a fact the repository does not record) is never settled here.

Reply with JSON only:
{{"settled": true or false, "answer": <the number of the answer the lines settle on, or null>,
  "evidence": [{{"file": "<path from the current directory>", "line": <n>, "text": "<the line exactly as it reads>"}}],
  "why": "<one sentence: how those lines settle it>",
  "looked_at": "<one or two sentences: what you looked at and what it showed>"}}
Line numbers are as the Read tool shows them. When nothing settles it, "settled" is false, "answer"
null and "evidence" empty, and "looked_at" still says what you looked at. Put the JSON in your reply,
not in a file."""


def plural(n: int, one: str, many: str | None = None) -> str:
    return f"{n} {one if n == 1 else (many or one + 's')}"


def last_line(text: str) -> str:
    lines = [l for l in (text or "").splitlines() if l.strip()]
    return lines[-1].strip() if lines else ""


def one_line(text: str) -> str:
    return " ".join(str(text).split())


def git(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-C", str(REPO), *args], capture_output=True, text=True)


def main_checkout() -> Path:
    r = git("rev-parse", "--git-common-dir")
    if r.returncode != 0:
        return REPO
    common = Path(r.stdout.strip())
    return (common if common.is_absolute() else REPO / common).resolve().parent


def local_dir() -> Path:
    override = os.environ.get("KNOWLEDGE_READS_LOCAL")
    return Path(override) if override else main_checkout() / "local" / "knowledge-reads"


CLONE_NAME = re.compile(r"^[A-Za-z0-9][\w.-]*$")


def clone_names(raw) -> list:
    """The clones a settings value or a flag names: a list of folder names under src/; exits on another."""
    if raw is None:
        return []
    if isinstance(raw, str):
        raw = [x.strip() for x in raw.split(",") if x.strip()]
    if not isinstance(raw, list) or not all(isinstance(x, str) and CLONE_NAME.match(x) and x != ".." for x in raw):
        raise SystemExit(f'"clones" must be a list of folder names under src/, not {json.dumps(raw)[:60]}')
    return list(dict.fromkeys(raw))


def find_clone(name: str) -> Path | None:
    """The clone of that name under src/ of the main checkout: a git work tree with a HEAD."""
    d = main_checkout() / "src" / name
    if d.is_dir() and subprocess.run(["git", "-C", str(d), "rev-parse", "--verify", "-q", "HEAD^{commit}"],
                                     capture_output=True, text=True).returncode == 0:
        return d
    return None


def load_reader():
    """The reader as a module, for its Runner, its settings and its model; raises when it cannot load."""
    spec = importlib.util.spec_from_file_location("knowledge_reads", READER)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def save_json(path: Path, value) -> None:
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(value, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    tmp.replace(path)


# --- the resolve step ---------------------------------------------------------------------------------

def is_question(item) -> bool:
    return isinstance(item, dict) and (item.get("type") == "question" or item.get("kind") == "knowledge-question")


def secret_reads(out: str) -> list:
    """The paths a call's file tools named that look like a secret store."""
    hits = []
    for line in out.splitlines():
        try:
            ev = json.loads(line)
        except ValueError:
            continue
        msg = ev.get("message") if isinstance(ev, dict) else None
        content = msg.get("content") if isinstance(msg, dict) else None
        for block in content if isinstance(content, list) else []:
            if isinstance(block, dict) and block.get("type") == "tool_use" and isinstance(block.get("input"), dict):
                keys = ("file_path", "path") + {"Glob": ("pattern",), "Grep": ("glob",)}.get(block.get("name"), ())
                for k in keys:
                    v = block["input"].get(k)
                    if isinstance(v, str) and SECRET.search(v.rstrip("/")):
                        hits.append(f"secret:{v}")
    return hits


def reply_of(value, n_answers: int) -> dict | None:
    """A well-formed reply, its strings on one line, or None."""
    if not isinstance(value, dict) or not isinstance(value.get("settled"), bool):
        return None
    looked = value.get("looked_at")
    if not isinstance(looked, str) or not looked.strip():
        return None
    out = {"settled": value["settled"], "looked_at": one_line(looked)}
    if not value["settled"]:
        return out
    a, ev, why = value.get("answer"), value.get("evidence"), value.get("why")
    if not isinstance(a, int) or isinstance(a, bool) or not 0 <= a < n_answers:
        return None
    if not isinstance(why, str) or not why.strip() or not isinstance(ev, list) or not ev:
        return None
    for e in ev:
        if not (isinstance(e, dict) and isinstance(e.get("file"), str) and e["file"].strip()
                and isinstance(e.get("line"), int) and not isinstance(e.get("line"), bool) and e["line"] > 0
                and isinstance(e.get("text"), str) and e["text"].strip()):
            return None
    out.update(answer=a, why=one_line(why), evidence=[{"file": e["file"].strip(), "line": e["line"],
                                                        "text": e["text"].strip()} for e in ev])
    return out


def evidence_line(e: dict, copy: Path) -> dict | None:
    """The evidence line as it reads in the copy, its path from the copy's root (a clone's under src/),
    or None when that line of that file does not read so."""
    raw = Path(os.path.expanduser(e["file"]))
    if raw.is_absolute():
        r = raw.resolve()
        if not (copy in r.parents):
            return None
        parts = r.relative_to(copy).parts
    else:
        parts = PurePosixPath(e["file"]).parts
    if not parts or ".." in parts:
        return None
    path = copy.joinpath(*parts).resolve()
    if not (copy in path.parents) or not path.is_file():
        return None
    try:
        lines = path.read_text(encoding="utf-8", errors="ignore").split("\n")
    except OSError:
        return None
    n = e["line"]
    if not 0 < n <= len(lines) or lines[n - 1].strip() != e["text"].strip():
        return None
    return {"file": "/".join(parts), "line": n, "text": lines[n - 1].strip()}


def history_of(commit: str, lines: list) -> str:
    """The git history of the flagged lines up to the commit read, a few commits each, cut short."""
    out = []
    for l in lines[:4]:
        if not (isinstance(l, dict) and isinstance(l.get("file"), str) and isinstance(l.get("line"), int)):
            continue
        r = git("log", "--no-color", "-n", "3", "--date=short", "--format=commit %h %ad %s",
                f"-L{l['line']},{l['line']}:{l['file']}", commit)
        if r.returncode == 0 and r.stdout.strip():
            text = r.stdout.strip().splitlines()
            out.append(f"{l['file']} line {l['line']}:\n" + "\n".join(text[:HISTORY_LINES])
                       + ("\n…" if len(text) > HISTORY_LINES else ""))
    return ("\nThe history of those lines (git log -L, newest first):\n" + "\n\n".join(out) + "\n") if out else ""


def prompt_of(item: dict, subject: str, folder: str, today: str, commit: str, clones: list) -> str:
    answers = "\n".join(f"  {i}. {a.get('label')} — {a.get('change')}" for i, a in enumerate(item["answers"])
                        if isinstance(a, dict))
    lines = "\n".join(f"  - {l.get('file')}:{l.get('line')}: {l.get('text')}"
                      for l in item.get("lines") or [] if isinstance(l, dict)) or "  (no line: something the pages lack)"
    where = (f", the other repositories under `src/` ({', '.join(clones)}), their tracked files as they stand"
             if clones else "")
    return RESOLVE.format(subject=subject, folder=folder, today=today, commit=commit[:12],
                          question=item.get("question"), answers=answers, lines=lines,
                          tried=item.get("tried") or "nothing recorded",
                          history=history_of(commit, item.get("lines") or []), clones=where)


def flagged(item: dict) -> set:
    return {(l.get("file"), str(l.get("text") or "").strip()) for l in item.get("lines") or [] if isinstance(l, dict)}


def apply_reply(item: dict, reply: dict, copy: Path, curator: str) -> str:
    """Write a well-formed reply into the item; its outcome: proposed or unsettled."""
    outcome = "unsettled"
    if reply["settled"]:
        held = [evidence_line(e, copy) for e in reply["evidence"]]
        own = flagged(item)
        if all(held) and any((h["file"], h["text"]) not in own for h in held):
            item["proposed"] = {"answer": reply["answer"], "evidence": held, "why": reply["why"]}
            item["asked_of"] = item.get("for") or item.get("ask")
            item["ask"] = curator
            if "for" in item:
                item["for"] = curator
            outcome = "proposed"
        else:
            reply["refused"] = [e for e, h in zip(reply["evidence"], held) if h is None] or "only the flagged lines"
    tried = item.get("tried") if isinstance(item.get("tried"), str) else ""
    item["tried"] = (tried.rstrip() + " " if tried.strip() else "") + f"Searched the repository: {reply['looked_at']}"
    return outcome


def archive(repo: Path, commit: str, dest: Path) -> None:
    """The tracked files of the repository at the commit, written to dest: nothing git does not track."""
    dest.mkdir(parents=True)
    a = subprocess.Popen(["git", "-C", str(repo), "archive", "--format=tar", commit], stdout=subprocess.PIPE,
                         stderr=subprocess.PIPE)
    x = subprocess.run(["tar", "-x", "-C", str(dest)], stdin=a.stdout, capture_output=True)
    a.stdout.close()
    err = a.stderr.read().decode(errors="ignore")
    if a.wait() != 0 or x.returncode != 0:
        raise RuntimeError(f"cannot copy the repository at {commit[:12]}: "
                           f"{last_line(err) or last_line(x.stderr.decode(errors='ignore'))}")


def resolve(kr, outbox: dict, run_dir: Path, *, curator: str, conf: dict, clones: list, deadline: float, budget,
            cap: int, notes: list) -> dict:
    """The resolved outbox: the questions researched, the run block given its `resolve` counts."""
    out = copying.deepcopy(outbox)
    run = out.get("run") if isinstance(out.get("run"), dict) else {}
    items = out.get("items") if isinstance(out.get("items"), list) else []
    counts = {"asked": 0, "proposed": 0, "unsettled": 0, "lost": 0, "skipped": 0, "stopped": None}
    log = []
    questions = [it for it in items if is_question(it) and isinstance(it.get("answers"), list) and it["answers"]]
    commit = git("rev-parse", "--verify", f"{run.get('commit') or 'HEAD'}^{{commit}}").stdout.strip()
    work = None
    if questions and not commit:
        raise RuntimeError(f"the commit read, {run.get('commit')!r}, is not in the checkout")
    todo, past = questions[:cap], questions[cap:]
    found = {}
    for name in clones:
        found[name] = find_clone(name)
        if found[name] is None:
            notes.append(f"the clone {name} is not under src/, so the resolve step could not read it")
    if past:
        counts["stopped"] = "cap"
    try:
        if todo:
            kr.sweep(tempfile.gettempdir())
            work = Path(tempfile.mkdtemp(prefix="knowledge-reads-")).resolve()   # swept as the reader's copies are
            (work / ".owner").write_text(str(os.getpid()))
            copy = work / "notes"
            archive(REPO, commit, copy)
            for name, where in found.items():
                if where is not None:
                    archive(where, "HEAD", copy / "src" / name)
            read = [n for n, w in found.items() if w is not None]
            subject, folder = conf.get("subject") or "its people", kr.knowledge_folder(REPO, commit)

            class Lookup(kr.Runner):
                def outside(self, text, spill):
                    return super().outside(text, spill) + secret_reads(text)

            runner = Lookup(copy, run_dir / "resolve", kr.production_model(REPO), budget, timeout=CALL_SECONDS,
                            pace=conf.get("pace"), deadline=deadline, notes=set())
            kr.CHILDREN = kr.Children()
            today = datetime.now().date().isoformat()
            for n, item in enumerate(todo):
                try:
                    value = runner.call(prompt_of(item, subject, folder, today, commit, read), f"resolve-{item.get('id')}")
                except kr.Stop as s:
                    counts["stopped"] = s.reason
                    past = todo[n:] + past
                    break
                counts["asked"] += 1
                reply = reply_of(value, len(item["answers"]))
                if reply is None:
                    counts["lost"] += 1
                    log.append({"id": item.get("id"), "outcome": "lost", "reply": value})
                    continue
                outcome = apply_reply(item, reply, copy, curator)
                counts[outcome] += 1
                log.append({"id": item.get("id"), "outcome": outcome, "reply": reply})
    finally:
        if kr.CHILDREN:
            kr.CHILDREN.kill_all()
            kr.CHILDREN.close()
            kr.CHILDREN = None
        if work is not None:
            kr.forget([work / "notes"])
            shutil.rmtree(work, ignore_errors=True)
    counts["skipped"] = len(past)
    log += [{"id": it.get("id"), "outcome": "skipped"} for it in past]
    save_json(run_dir / "resolve.json", {"counts": counts, "questions": log})
    run["resolve"] = counts
    out["run"] = run
    return out


# --- the job --------------------------------------------------------------------------------------------

class Job:
    def __init__(self, ledger_settings: str):
        self.ledger_settings = ledger_settings
        self.failed: list[str] = []
        self.warned: list[str] = []
        self.notes: list[str] = []

    def ledger(self, *args: str) -> subprocess.CompletedProcess:
        return subprocess.run([sys.executable, str(LEDGER), "--settings", self.ledger_settings, *args],
                              capture_output=True, text=True)

    def read(self, argv_extra: list, minutes: float, run_dir: Path) -> tuple[Path, dict | None]:
        """Run the reader in run_dir/reader, a directory of its own; its outbox's path, and the outbox or None."""
        out_dir = run_dir / "reader"
        path, outbox = out_dir / "outbox.json", None
        argv = [sys.executable, str(READER), "run", "--routine", *argv_extra,
                "--state", str(local_dir() / "state.json"), "--minutes", f"{minutes:g}", "--out", str(out_dir)]
        log, err = run_dir / "reads.log", run_dir / "reads.err"
        try:
            with log.open("w", encoding="utf-8") as out, err.open("w", encoding="utf-8") as errs:
                rc = subprocess.run(argv, cwd=REPO, stdout=out, stderr=errs,
                                    timeout=(minutes + 5) * 60).returncode
        except subprocess.TimeoutExpired:
            rc = None
            self.failed.append(f"the reader ran past {minutes + 5:g} minutes and was stopped")
        why = last_line(err.read_text(encoding="utf-8")) or last_line(log.read_text(encoding="utf-8"))
        if path.is_file():
            try:
                outbox = json.loads(path.read_text(encoding="utf-8"))
            except (OSError, ValueError) as e:
                self.failed.append(f"the outbox is unreadable ({e})")
        run = (outbox or {}).get("run") or {}
        if rc == 3:
            self.weigh_loss(run)
        if rc == 4 or (rc == 3 and run.get("stopped") == "gauge"):
            self.failed.append("the usage gauge could not be read" + (f" ({why.rstrip('.')})" if why else ""))
        elif rc == 5:
            self.failed.append("another run holds the reader's lock, so nothing was read")
        elif rc not in (0, 3, None):
            self.failed.append(f"the reader crashed (exit {rc})" + (f": {why}" if why else ""))
        if rc in (0, 3) and not path.is_file():
            self.failed.append("the reader left no outbox")
        return path, outbox

    def weigh_loss(self, run: dict) -> None:
        """Lost calls into the failures or the warnings (the module docstring says which)."""
        lost, answered, repeated = run.get("lost"), run.get("answered"), run.get("repeated")
        said = f"the reader lost {plural(lost, 'call')}" if isinstance(lost, int) and lost else "the reader lost calls"
        if repeated:
            given_up = (run.get("counts") or {}).get("given_up")
            self.failed.append(f"{said}, repeating an earlier run's loss of {', '.join(map(str, repeated[:3]))}"
                               + (f" and {len(repeated) - 3} more" if len(repeated) > 3 else "")
                               + (f" ({given_up} given up)" if given_up else ""))
        elif answered == 0:
            self.failed.append(f"{said} and got no answer from any")
        elif isinstance(answered, int) and isinstance(repeated, list):
            self.warned.append(f"{said}, to be read again in a later run")
        else:
            self.failed.append(said)

    def prune(self, runs: Path, today) -> None:
        cutoff = today - timedelta(days=KEEP_DAYS)
        try:
            for child in sorted(runs.iterdir()) if runs.exists() else []:
                m = RUN_NAME.match(child.name)
                if child.is_dir() and m and datetime.strptime(m.group(1), "%Y-%m-%d").date() < cutoff:
                    shutil.rmtree(child)
        except OSError as e:
            self.notes.append(f"old runs could not be pruned ({e})")


def line(job: Job, outbox: dict | None, counts: dict | None, took: dict | None) -> str:
    parts = []
    if job.failed:
        parts.append("failed — " + "; ".join(job.failed + job.warned))
    elif job.warned:
        parts.append("attention — " + "; ".join(job.warned))
    if counts is not None:
        waiting = counts.get("waiting") or {}
        total = sum(waiting.values())
        if total:
            who = ", ".join(f"{p} {n}" for p, n in sorted(waiting.items(), key=lambda kv: (-kv[1], kv[0])))
            kinds = ", ".join(plural(n, *KIND_WORDS.get(k, (k, k))) for k, n in sorted((counts.get("kinds") or {}).items()))
            parts.append(f"{plural(total, 'item')} wait{'s' if total == 1 else ''} for a person ({who}): {kinds}")
        else:
            parts.append("nothing waits for a person")
    if took and (took["taken"] or took["reopened"]):
        parts.append(f"{took['taken'] + took['reopened']} new today")
    run = (outbox or {}).get("run") or {}
    res = run.get("resolve") or {}
    if res.get("asked"):
        parts.append(f"{res['proposed']} of {plural(res['asked'], 'question')} given a proposed answer from the repository")
        if res.get("lost"):
            parts.append(f"the resolve step lost {plural(res['lost'], 'call')}")
    if res.get("skipped"):
        why = "past the cap" if res.get("stopped") == "cap" else f"stopped at {STOPS.get(res.get('stopped'), res.get('stopped'))}"
        parts.append(f"{plural(res['skipped'], 'question')} went in unresearched ({why})")
    cycle = run.get("cycle") or {}
    if cycle.get("of"):
        parts.append(f"the month's full read {cycle.get('done', 0)} of {cycle['of']}"
                     + (f", opened {cycle['opened']}" if cycle.get("opened") else ""))
    if run.get("stopped") in STOPS:
        parts.append(f"stopped at {STOPS[run['stopped']]}, goes on in a later run")
    for s in (counts or {}).get("stuck", []):
        parts.append(f"{s['for']} has left an item unanswered {plural(s['days'], 'day')}, "
                     f"and is asked nothing more until it is answered")
    parts += job.notes
    return "knowledge reads: " + "; ".join(parts) + "."


def main() -> int:
    started = time.time()
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--settings", default=str(REPO / "knowledge-reads.json"), help="the reader's settings")
    ap.add_argument("--ledger-settings", default=str(REPO / "needs-human.json"), help="the ledger's settings")
    ap.add_argument("--minutes", type=float, default=MINUTES, help="the run's clock, both steps")
    ap.add_argument("--budget", type=float, help="dollars, both steps")
    ap.add_argument("--resolve-max", type=int, default=RESOLVE_MAX, help="questions researched a run")
    ap.add_argument("--no-resolve", action="store_true", help="take the reader's outbox as it is")
    ap.add_argument("--clones", help='"a,b": clones under src/ whose tracked files the resolve step reads; '
                                     'default: "clones" of the settings, else none')
    args = ap.parse_args()
    if args.minutes < 0 or args.resolve_max < 0 or (args.budget is not None and args.budget < 0):
        print("knowledge reads: failed — --minutes, --budget and --resolve-max take 0 or more.")
        return 1

    # The agent CLI's installer puts it here; a scheduler's PATH may lack it.
    os.environ["PATH"] = os.environ.get("PATH", "") + os.pathsep + str(Path.home() / ".local" / "bin")
    job = Job(args.ledger_settings)
    got = job.ledger("settings")
    if got.returncode != 0:
        print(f"knowledge reads: failed — {last_line(got.stderr)}.")
        return 1
    people = json.loads(got.stdout)

    if git("pull", "--ff-only", "-q").returncode != 0:
        job.notes.append("the checkout did not fast-forward, so the read used what it holds")

    kr, conf, clones = None, {}, []
    if not READER.is_file():
        job.failed.append(f"the reader {READER.relative_to(REPO)} is not in the checkout")
    else:
        try:
            kr = load_reader()
            conf = kr.load_settings(Path(args.settings).resolve(), True)
            raw = json.loads(Path(args.settings).read_text(encoding="utf-8"))
            clones = clone_names(args.clones if args.clones is not None else raw.get("clones"))
        except SystemExit as e:
            print(f"knowledge reads: failed — {str(e.code).removeprefix('knowledge-reads: ').rstrip('.')}.")
            return 1
        except Exception as e:      # noqa: BLE001 — a reader that cannot load is named, not raised
            kr = None
            job.failed.append(f"the reader could not be loaded ({type(e).__name__}: {e})")

    now = datetime.now().astimezone()
    runs = main_checkout() / "tmp" / "knowledge-reads"
    run_dir = runs / now.strftime("routine-%Y-%m-%d-%H%M%S")
    n = 1
    while run_dir.exists():   # a run of its own, even when two start in one second
        n += 1
        run_dir = runs / now.strftime(f"routine-%Y-%m-%d-%H%M%S-{n}")
    run_dir.mkdir(parents=True)
    skip = run_dir / "skip-ids.txt"
    resolving = not args.no_resolve and args.resolve_max > 0
    reserve = min(RESOLVE_MINUTES, args.minutes / 3) if resolving else 0
    path, outbox = None, None
    if kr is not None:
        ids = job.ledger("skip-ids")
        if ids.returncode != 0:
            job.failed.append(f"the ledger could not list what it holds ({last_line(ids.stderr)})")
        else:
            skip.write_text(ids.stdout, encoding="utf-8")
            extra = ["--settings", str(Path(args.settings).resolve()), "--members", ",".join(people["members"]),
                     "--skip-ids", str(skip)] + (["--budget", f"{args.budget:g}"] if args.budget is not None else [])
            path, outbox = job.read(extra, args.minutes - reserve, run_dir)

    if outbox is not None and resolving:
        try:
            spent = ((outbox.get("run") or {}).get("dollars") or 0) if isinstance(outbox, dict) else 0
            outbox = resolve(kr, outbox, run_dir, curator=people["curator"], conf=conf, clones=clones,
                             notes=job.notes, deadline=started + args.minutes * 60,
                             budget=None if args.budget is None else max(0.0, args.budget - spent),
                             cap=args.resolve_max)
            path = path.with_name("outbox.resolved.json")
            save_json(path, outbox)
        except (Exception, SystemExit) as e:      # noqa: BLE001 — the reader's outbox still goes in
            job.failed.append(f"the resolve step crashed ({type(e).__name__}: {str(e)[:160]}), so the reader's "
                              f"outbox went in as it was")

    took = None
    if outbox is not None:
        r = job.ledger("take", str(path), "--source", SOURCE)
        if r.returncode != 0:
            job.failed.append(f"the ledger refused the outbox ({last_line(r.stderr)})")
        else:
            took = json.loads(r.stdout)
            if took["rejected"]:
                job.failed.append("the ledger refused " + plural(len(took["rejected"]), "malformed item")
                                  + ": " + ", ".join(f"{x['id']} ({x['why']})" for x in took["rejected"]))

    c = job.ledger("counts")
    counts = json.loads(c.stdout) if c.returncode == 0 and c.stdout.strip() else None
    if counts is None:
        job.failed.append(f"the ledger could not count ({last_line(c.stderr) or 'no answer'})")

    job.prune(runs, now.date())
    print(line(job, outbox, counts, took))
    return 1 if job.failed else 0


if __name__ == "__main__":
    raise SystemExit(main())
