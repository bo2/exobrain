#!/usr/bin/env python3
"""software.py — keep the programs exobrain relies on at the versions it was tested with.

software.json, at the root, in local/ and in any connected scope, is the lock file: one
entry per program with the `version` it was tested with, or the `minimum` something needs,
which `lock` leaves alone, and where it comes from (a deeper scope's entry wins):

  npm    a global npm package, installed at exactly that version
  npx    a package run through npx: scripts take its pinned name from `spec`, and a server
         registered in ~/.mcporter/mcporter.json is pinned there
  brew   a Homebrew formula. Homebrew installs only its current version, so the listed one
         is the oldest accepted

A program that is not installed is skipped, and a newer one is never downgraded.

  scripts/software.py check          what is behind (exit 1 when something is)
  scripts/software.py update         bring what is behind up to the list
  scripts/software.py upstream       releases newer than the list (npm: out 7+ days)
  scripts/software.py lock           raise the list to the versions installed here
  scripts/software.py spec <name>    package@version, for npx
  scripts/software.py auto on|off    let session starts update npm and npx programs here
  scripts/software.py session-start  the healthcheck's call: report, and when auto is on
                                     start that update (and a daily `upstream`) in the background

`auto` is software.auto_update in .exobrain.json, off by default: an install writes
outside the repository. It leaves Homebrew alone, whose upgrades pull in other formulae.
State is local/software-state.json in the main checkout.
"""
import datetime as dt
import fcntl
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent.parent
MIN_AGE = dt.timedelta(days=7)
RETRY = dt.timedelta(days=1)


def main_checkout():
    out = subprocess.run(["git", "-C", str(HERE), "rev-parse", "--path-format=absolute", "--git-common-dir"],
                         capture_output=True, text=True)
    return Path(out.stdout.strip()).parent if out.returncode == 0 else HERE


MAIN = main_checkout()
CONFIG = MAIN / ".exobrain.json"
STATE = MAIN / "local" / "software-state.json"
MCPORTER = Path.home() / ".mcporter" / "mcporter.json"


def read(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}


def write(path, data):
    path = Path(os.path.realpath(path))
    path.parent.mkdir(exist_ok=True)
    mode = stat.S_IMODE(path.stat().st_mode) if path.exists() else 0o600
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=path.name + ".")
    with os.fdopen(fd, "w") as f:
        f.write(json.dumps(data, indent=2) + "\n")
    os.chmod(tmp, mode)
    os.replace(tmp, path)


def key(version):
    return tuple(int(n) for n in (version.split(".") + ["0", "0"])[:3])


def now():
    return dt.datetime.now(dt.timezone.utc)


def older_than(stamp, age):
    return not stamp or now() - dt.datetime.fromisoformat(stamp.replace("Z", "+00:00")) >= age


def installed(name, entry):
    """The version on PATH, read from where the program is installed, else asked of it."""
    found = shutil.which(name)
    if not found:
        return None
    path = Path(os.path.realpath(found))
    cellar = re.search(r"/Cellar/[^/]+/(\d+(?:\.\d+)*)", str(path))
    if cellar:
        return cellar.group(1)
    if "npm" in entry:
        for folder in path.parents:
            package = read(folder / "package.json")
            if package.get("name") == entry["npm"]:
                return package.get("version")
    try:
        out = subprocess.run([name, "--version"], capture_output=True, text=True, timeout=15)
    except (OSError, subprocess.TimeoutExpired):
        return None
    number = re.search(r"\d+(?:\.\d+)+", out.stdout)
    return number.group(0) if number else None


def lists():
    """Every software.json that applies here, the root's first and the deepest scope's last."""
    folders = [HERE, HERE / "local"]
    for scope in read(CONFIG).get("connected_scopes") or []:
        parts = Path(scope).parts
        folders += [HERE.joinpath(*parts[:n]) for n in range(1, len(parts) + 1)]
    return [f / "software.json" for f in dict.fromkeys(folders) if (f / "software.json").is_file()]


def registry():
    merged = {}
    for path in lists():
        merged.update(read(path).get("software", {}))
    return {name: {**entry, "version": entry.get("version") or entry["minimum"]} for name, entry in merged.items()}


def pins(entry, version=None):
    """The versions an npx package is registered at in mcporter's config; `version` sets them."""
    data, found = read(MCPORTER), []
    for server in data.get("mcpServers", {}).values():
        args = server.get("args", [])
        if Path(server.get("command", "")).name != "npx":
            continue
        for i, arg in enumerate(args):
            if arg == entry["npx"] or arg.startswith(entry["npx"] + "@"):
                have = arg[len(entry["npx"]) + 1:]
                found.append(have)
                if version and older(have, version):
                    args[i] = f"{entry['npx']}@{version}"
    if version and found:
        write(MCPORTER, data)
    return found


def older(have, want):
    """An npx version that is no plain number (none, or a tag such as latest) is unpinned."""
    return not re.fullmatch(r"\d+(\.\d+)*", have) or key(have) < key(want)


def behind():
    rows = []
    for name, entry in registry().items():
        want = entry["version"]
        if "npx" in entry:
            stale = [have for have in pins(entry) if older(have, want)]
            if stale:
                rows.append((name, entry, stale[0] or "unpinned", want))
            continue
        have = installed(name, entry)
        if have and key(have) < key(want):
            rows.append((name, entry, have, want))
    return rows


def starts(name):
    """The version can come from a package file, so an install is tried once as well."""
    try:
        return subprocess.run([name, "--version"], capture_output=True, stdin=subprocess.DEVNULL,
                              timeout=60).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def install(name, entry, want):
    """Bring one program up to `want`; the problem when it did not get there."""
    if "npx" in entry:
        pins(entry, want)
        return None
    if "brew" in entry:
        if not shutil.which("brew"):
            return f"install {want} or newer with this machine's package manager"
        command = ["brew", "upgrade", entry["brew"]]
    elif not shutil.which("npm"):
        return "npm is not installed"
    else:
        command = ["npm", "install", "-g", f"{entry['npm']}@{want}"]
    # Homebrew would otherwise delete old versions, the way back from a bad upgrade.
    env = {**os.environ, "HOMEBREW_NO_INSTALL_CLEANUP": "1"}
    run = subprocess.run(command, capture_output=True, text=True, env=env)
    got = installed(name, entry)
    if run.returncode != 0 or not got or key(got) < key(want):
        return f"`{' '.join(command)}` left {got}"
    if not starts(name):
        return f"`{' '.join(command)}` left a {name} that does not start"
    return None


def update(brew=True):
    STATE.parent.mkdir(exist_ok=True)
    with open(STATE.with_suffix(".lock"), "w") as lock_file:
        try:
            fcntl.flock(lock_file, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print("another update is running")
            return 0
        state, failed = read(STATE), {}
        for name, entry, have, want in behind():
            if "brew" in entry and not brew:
                continue
            problem = install(name, entry, want)
            if problem:
                failed[name] = problem
            print(f"{name} {have} → {want}: {problem or 'updated'}")
        state.update(tried=now().isoformat(), failed=failed)
        write(STATE, state)
        return 1 if failed else 0


def npm_newest(package, listed):
    out = subprocess.run(["npm", "view", package, "time", "--json"], capture_output=True, text=True)
    try:
        data = json.loads(out.stdout)
    except ValueError:
        print(f"{package}: npm did not answer", file=sys.stderr)
        return None
    data = data[0] if isinstance(data, list) else data
    ready = [v for v, at in data.get("time", data).items()
             if re.fullmatch(r"\d+\.\d+\.\d+", v) and key(v) > key(listed) and older_than(at, MIN_AGE)]
    return max(ready, key=key, default=None)


def upstream(brew=True):
    listed, newer = registry(), {}
    packages = {n: e.get("npm") or e["npx"] for n, e in listed.items() if "brew" not in e and "minimum" not in e}
    if packages and not shutil.which("npm"):
        print("npm is not installed, so no npm release was looked up", file=sys.stderr)
        packages = {}
    with ThreadPoolExecutor(4) as pool:
        found = pool.map(lambda n: npm_newest(packages[n], listed[n]["version"]), packages)
        newer = {name: version for name, version in zip(packages, found) if version}
    state = read(STATE)
    state.update(upstream=newer, upstream_checked=now().isoformat())
    write(STATE, state)
    formulae = {e["brew"]: n for n, e in listed.items() if "brew" in e and "minimum" not in e}
    if brew and formulae and shutil.which("brew"):
        out = subprocess.run(["brew", "info", "--json=v2", *formulae], capture_output=True, text=True)
        for formula in json.loads(out.stdout or "{}").get("formulae", []):
            name, version = formulae.get(formula["name"]), formula["versions"]["stable"]
            if name and key(version) > key(listed[name]["version"]):
                newer[name] = version
    for name, version in newer.items():
        print(f"{name}: {version} is out, software.json lists {listed[name]['version']}")
    return 0


def lock():
    """Edits the text in place, so that a file keeps its layout."""
    for path in lists():
        text = path.read_text()
        for name, entry in read(path)["software"].items():
            have = None if "npx" in entry or "minimum" in entry else installed(name, entry)
            if have and key(have) > key(entry["version"]):
                text = re.sub(rf'("{re.escape(name)}"\s*:\s*\{{[^}}]*"version"\s*:\s*")[^"]*', rf"\g<1>{have}", text)
                print(f"{name} {entry['version']} → {have} ({path.relative_to(HERE)})")
        path.write_text(text)
    return 0


def spec(name):
    entry = registry().get(name)
    if not entry or "brew" in entry:
        sys.exit(f"software.json lists no npm package {name}")
    print(f"{entry.get('npx') or entry['npm']}@{entry['version']}")
    return 0


def background(*commands):
    script = " ; ".join(f'"$0" "$1" {c}' for c in commands)
    subprocess.Popen(["/bin/sh", "-c", script, sys.executable, str(Path(__file__).resolve())],
                     stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)


def session_start():
    # A worktree's list may hold a version nobody has reviewed: only the main checkout's installs.
    auto = HERE.resolve() == MAIN.resolve() and read(CONFIG).get("software", {}).get("auto_update") is True
    state, lines, jobs = read(STATE), [], []
    failed = state.get("failed", {})
    for name, entry, have, want in behind():
        line = f"{name} is {have}, exobrain {'needs' if 'minimum' in entry else 'is tested with'} {want}"
        line += f" ({entry['why']})" if "why" in entry else ""
        if "brew" in entry:
            line += " — run: scripts/software.py update"
        elif not auto:
            line += " — run: scripts/software.py update (every session start, unasked: scripts/software.py auto on)"
        elif name in failed and not older_than(state.get("tried"), RETRY):
            line += f" — the automatic update failed: {failed[name]}"
        else:
            line += " — updating in the background"
            jobs = ["update-auto"]
        lines.append(line)
    if auto:
        listed = registry()
        for name, version in state.get("upstream", {}).items():
            if name in listed and key(version) > key(listed[name]["version"]):
                lines.append(f"{name} {version} is out, software.json lists {listed[name]['version']}"
                             " — test it and raise the version (knowledge/exobrain/tools.md § Software versions)")
        if older_than(state.get("upstream_checked"), RETRY):
            jobs.append("upstream-auto")
    if jobs:
        background(*jobs)
    if lines:
        print("⚠ software exobrain relies on:")
        for line in lines:
            print(f"  - {line}")
    return 0


def check():
    rows = behind()
    for name, _entry, have, want in rows:
        print(f"{name} {have} → {want}")
    return 1 if rows else 0


def auto(value):
    config = read(CONFIG)
    if not config:
        sys.exit(f"no readable {CONFIG}: connect exobrain first")
    config.setdefault("software", {})["auto_update"] = value == "on"
    write(CONFIG, config)
    print(f"automatic updates {value}")
    return 0


if __name__ == "__main__":
    commands = {"check": check, "update": update, "upstream": upstream, "lock": lock, "session-start": session_start,
                "update-auto": lambda: update(brew=False), "upstream-auto": lambda: upstream(brew=False)}
    args = sys.argv[1:]
    if len(args) == 1 and args[0] in commands:
        sys.exit(commands[args[0]]())
    if len(args) == 2 and args[0] == "auto" and args[1] in ("on", "off"):
        sys.exit(auto(args[1]))
    if len(args) == 2 and args[0] == "spec":
        sys.exit(spec(args[1]))
    sys.exit(__doc__)
