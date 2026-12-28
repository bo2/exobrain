#!/usr/bin/env bash
# covers: scripts/connect-agent.sh + scripts/skills-registry.sh + scripts/session-path.sh (codex mode, through the connector and the worktree linker) + scripts/link-worktree.sh + scripts/create-worktree.sh
# shards: 2
# test-connect-agent.sh — tests for the connector + skills registry under the
# scope-tree / opt-in model. Exercises the framework scripts in <repo>/scripts/ of
# whichever instance this suite is installed in.
#
#   skills/exobrain-tests/unit/test-connect-agent.sh            # run all
#   skills/exobrain-tests/unit/test-connect-agent.sh <pattern>  # filter by name
#
# Each test builds an isolated fake exobrain in a temp dir and wires the agent
# surface side-effect-free (connect-agent.sh --wire-sandbox with HOME /
# CODEX_HOME / OPENCLAW_WORKSPACE pointed at temp dirs), so nothing touches the
# real repo or ~/. Function-level checks source skills-registry.sh directly.

set -uo pipefail
# land.sh runs this suite with its land marker exported; a hand push in these
# tests must not inherit it.
unset EXOBRAIN_LAND

TESTS_RUN=0; TESTS_PASSED=0; TESTS_FAILED=0; FAILURES=()
FILTER="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"          # .../exobrain-tests/unit
REPO_DIR="$(cd "$SCRIPT_DIR/../../.." && pwd)"        # repo root: unit→exobrain-tests→skills→root
SCRIPTS_DIR="$REPO_DIR/scripts"                       # framework scripts under test
# shellcheck source=../../../scripts/skills-registry.sh
source "$SCRIPTS_DIR/skills-registry.sh"

RED='\033[0;31m'; GREEN='\033[0;32m'; DIM='\033[0;90m'; RESET='\033[0m'

TEST_NO=0
run_test() {
    TEST_NO=$((TEST_NO + 1))   # UNIT_SHARD=<k>/<n>: this part runs every n-th test from the k-th
    [[ -z "${UNIT_SHARD:-}" ]] || (( (TEST_NO - 1) % ${UNIT_SHARD#*/} == ${UNIT_SHARD%/*} - 1 )) || return 0
    local name="$1"; shift
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return 0
    TESTS_RUN=$((TESTS_RUN + 1))
    printf "${DIM}%-56s${RESET} " "$name"
    mkdir -p "$REPO_DIR/tmp"
    TEST_DIR="$(mktemp -d "$REPO_DIR/tmp/connect-agent.XXXXXX")"
    trap 'rm -rf "$TEST_DIR"' RETURN
    local output
    if output=$("$@" 2>&1); then
        TESTS_PASSED=$((TESTS_PASSED + 1)); printf "${GREEN}PASS${RESET}\n"
    else
        TESTS_FAILED=$((TESTS_FAILED + 1)); FAILURES+=("$name"); printf "${RED}FAIL${RESET}\n"
        echo "$output" | sed 's/^/    /'
    fi
}

assert_eq()           { [[ "$1" == "$2" ]] || { echo "ASSERT_EQ${3:+ ($3)}: expected '$1', got '$2'"; return 1; }; }
assert_contains()     { [[ "$1" == *"$2"* ]] || { echo "ASSERT_CONTAINS${3:+ ($3)}: '$2' not in:"; echo "$1"; return 1; }; }
assert_not_contains() { [[ "$1" != *"$2"* ]] || { echo "ASSERT_NOT_CONTAINS${3:+ ($3)}: '$2' unexpectedly present"; return 1; }; }
assert_file()         { [[ -e "$1" ]] || { echo "ASSERT_FILE${2:+ ($2)}: $1 missing"; return 1; }; }
assert_no_file()      { [[ ! -e "$1" ]] || { echo "ASSERT_NO_FILE${2:+ ($2)}: $1 unexpectedly exists"; return 1; }; }
assert_symlink()      { [[ -L "$1" ]] || { echo "ASSERT_SYMLINK${2:+ ($2)}: $1 not a symlink"; return 1; }; }

# Everything a run left in a dir, one space-separated sorted line — for asserting
# exactly what a connect wrote into an agent's home config dir.
dir_listing()     { (cd "$1" && LC_ALL=C ls -A | LC_ALL=C sort | tr '\n' ' ' | sed 's/ $//'); }

claude_manifest() { cat "$1/.claude/connected-scopes.md"; }
claude_index()    { cat "$1/.claude/optional-skills.md"; }
claude_tools()    { cat "$1/.claude/tools-index.md"; }
claude_knowledge()  { cat "$1/.claude/knowledge-index.md"; }

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

setup_fake_exobrain() {
    local repo="$TEST_DIR/exobrain"
    mkdir -p "$repo/scripts"
    git -C "$repo" init -q
    cp "$SCRIPTS_DIR/connect-agent.sh"         "$repo/scripts/"
    cp "$SCRIPTS_DIR/skills-registry.sh"       "$repo/scripts/"
    cp "$SCRIPTS_DIR/fetch-external-skills.sh"  "$repo/scripts/"
    cp "$SCRIPTS_DIR/skills-validate.sh"        "$repo/scripts/"
    cp "$SCRIPTS_DIR/create-worktree.sh"        "$repo/scripts/"
    cp "$SCRIPTS_DIR/exobrain-healthcheck.sh"   "$repo/scripts/"
    cp "$SCRIPTS_DIR/strip-agent-attribution.sh" "$repo/scripts/"
    if [[ -f "$SCRIPTS_DIR/link-worktree.sh" ]]; then
        cp "$SCRIPTS_DIR/link-worktree.sh" "$repo/scripts/"
    fi
    cp "$SCRIPTS_DIR/session-path.sh"           "$repo/scripts/"
    cp "$REPO_DIR/skills.schema.json"          "$repo/"
    chmod +x "$repo/scripts/"*.sh
    printf '# Exobrain\n' > "$repo/AGENTS.md"
    printf '{"scopes":[{"type":"group","collection":"groups"},{"type":"person","collection":"people"},{"type":"host","collection":"hosts"}]}\n' > "$repo/scopes.json"
    printf '{"$schema":"./skills.schema.json","skills":[]}\n' > "$repo/skills.json"
    printf '.claude/\n.codex\n.agents/\n.openclaw\nAGENTS.override.md\n.exobrain.json\nsrc/\n' > "$repo/.gitignore"
    echo "$repo"
}

# add_group <repo> <group> — a group scope (groups/<g>/AGENTS.md) + empty registry.
add_group() {
    local repo="$1" g="$2"
    mkdir -p "$repo/groups/$g"
    printf '# %s — group scope\n' "$g" > "$repo/groups/$g/AGENTS.md"
    printf '{"$schema":"../../skills.schema.json","skills":[]}\n' > "$repo/groups/$g/skills.json"
}

# add_person <repo> <person-path> — person + host AGENTS.md at <person-path>
# (e.g. people/alice or groups/acme/people/alice). Host is <person-path>/hosts/h1.
add_person() {
    local repo="$1" p="$2"
    mkdir -p "$repo/$p/hosts/h1"
    printf '# person scope\n' > "$repo/$p/AGENTS.md"
    printf '# host scope\n' > "$repo/$p/hosts/h1/AGENTS.md"
}

# declare_skill <repo> <scope> <name> <tier> [force] — a declaration in <scope>'s
# skills.json, with a real skill dir + SKILL.md. owner = the scope leaf basename
# (or "owner" for global). force=true appends "force":true.
declare_skill() {
    local repo="$1" scope="$2" name="$3" tier="$4" force="${5:-}"
    local dir owner jf rel
    if [[ "$scope" == "global" ]]; then dir="$repo/skills/$name"; jf="$repo/skills.json"; owner="owner"; rel="./skills.schema.json"
    else dir="$repo/$scope/skills/$name"; jf="$repo/$scope/skills.json"; owner="${scope##*/}"
        local depth; depth="$(awk -F/ '{print NF}' <<< "$scope")"; rel=""; local i; for ((i=0;i<depth;i++)); do rel="../$rel"; done; rel="${rel}skills.schema.json"
    fi
    mkdir -p "$dir"
    printf -- '---\nname: %s\ndescription: desc for %s\n---\n# %s\n' "$name" "$name" "$name" > "$dir/SKILL.md"
    [[ -f "$jf" ]] || printf '{"$schema":"%s","skills":[]}\n' "$rel" > "$jf"
    local force_json=""; [[ "$force" == "force" ]] && force_json=',"force":true'
    jq --arg n "$name" --arg o "$owner" --arg t "$tier" \
       ".skills += [{name:\$n,owner:\$o,tier:\$t$force_json}]" "$jf" > "$jf.t" && mv "$jf.t" "$jf"
}

# override_skill <repo> <into-scope> <name> <from-scope> <tier> — write an override.
override_skill() {
    local repo="$1" into="$2" name="$3" from="$4" tier="$5" jf rel
    if [[ "$into" == "global" ]]; then jf="$repo/skills.json"; rel="./skills.schema.json"
    else jf="$repo/$into/skills.json"; local depth; depth="$(awk -F/ '{print NF}' <<< "$into")"; rel=""; local i; for ((i=0;i<depth;i++)); do rel="../$rel"; done; rel="${rel}skills.schema.json"; fi
    [[ -f "$jf" ]] || printf '{"$schema":"%s","skills":[]}\n' "$rel" > "$jf"
    jq --arg n "$name" --arg f "$from" --arg t "$tier" '.skills += [{name:$n,from:$f,tier:$t}]' "$jf" > "$jf.t" && mv "$jf.t" "$jf"
}

# add_tool <repo> <scope> <name> <summary> — tool doc; first content line = summary.
add_tool() {
    local repo="$1" scope="$2" name="$3" summary="$4" dir
    if [[ "$scope" == "global" ]]; then dir="$repo/tools"; else dir="$repo/$scope/tools"; fi
    mkdir -p "$dir"
    printf '# %s\n\n%s\n' "$name" "$summary" > "$dir/$name.md"
}

# add_domain <repo> <name> <summary> — domain README with frontmatter summary.
# Domains are root-only and unscoped, so there's no scope arg.
add_domain() {
    local repo="$1" name="$2" summary="$3"
    mkdir -p "$repo/knowledge/$name"
    printf -- '---\nname: %s\ntype: reference\ncurator: alice\nsummary: %s\n---\n\n# %s\n' \
        "$name" "$summary" "$name" > "$repo/knowledge/$name/README.md"
}

write_config() { printf '{"connected_scopes":["%s"],"agents":["%s"]}\n' "$2" "${3:-claude}" > "$1/.exobrain.json"; }

# fake_openclaw — a stand-in `openclaw` CLI for the connector's runtime-config step:
# `config file` (the path of the JSON state; FAKE_NO_CONFIG_FILE=1 makes it an
# unsupported command), `config get <path> --json` / `config set --batch-json <ops>`
# over that file, every argv logged. Every wiring helper points OPENCLAW_BIN at it, so no test
# reaches a real openclaw binary or its config.
fake_openclaw() {
    mkdir -p "$TEST_DIR/bin"
    [[ -f "$TEST_DIR/oc-config.json" ]] || echo '{}' > "$TEST_DIR/oc-config.json"
    cat > "$TEST_DIR/bin/openclaw" <<EOF
#!/usr/bin/env bash
STATE="$TEST_DIR/oc-config.json"
echo "\$*" >> "$TEST_DIR/oc-calls.txt"
case "\$1 \$2" in
  "config file")
    [[ "\${FAKE_NO_CONFIG_FILE:-}" == 1 ]] && { echo "fake openclaw: unsupported: \$*" >&2; exit 2; }
    echo "\$STATE" ;;
  "config get")
    v="\$(jq -c --arg p "\$3" 'getpath(\$p | split("."))' "\$STATE")"
    if [[ "\$v" == "null" ]]; then echo '{"ok":false}'; exit 1; fi
    echo "\$v" ;;
  "config set")
    jq --argjson ops "\$4" 'reduce \$ops[] as \$o (.; setpath(\$o.path | split("."); \$o.value))' "\$STATE" > "\$STATE.t" && mv "\$STATE.t" "\$STATE"
    echo "Updated \$(jq length <<< "\$4") config paths." ;;
  *) echo "fake openclaw: unsupported: \$*" >&2; exit 2 ;;
esac
EOF
    chmod +x "$TEST_DIR/bin/openclaw"
}
oc_config()    { jq -c "$1" "$TEST_DIR/oc-config.json"; }
oc_set_calls() { local n; n="$(grep -c "^config set" "$TEST_DIR/oc-calls.txt" 2>/dev/null)"; echo "${n:-0}"; }

# wire_sandbox <repo> <agent> — wire the agent surface side-effect-free, HOME-isolated.
wire_sandbox() {
    local repo="$1" agent="$2"
    mkdir -p "$TEST_DIR/home" "$TEST_DIR/codex" "$TEST_DIR/ocw"; fake_openclaw
    (cd "$repo" && env "HOME=$TEST_DIR/home" "CODEX_HOME=$TEST_DIR/codex" \
        "OPENCLAW_WORKSPACE=$TEST_DIR/ocw" "OPENCLAW_BIN=$TEST_DIR/bin/openclaw" bash scripts/connect-agent.sh "$agent" --wire-sandbox)
}

# wire_sandbox_flags <repo> <agent> <flag...> — wire with explicit identity flags, so
# resolve_from_flags runs and writes .exobrain.json into the sandbox.
wire_sandbox_flags() {
    local repo="$1" agent="$2"; shift 2
    mkdir -p "$TEST_DIR/home" "$TEST_DIR/codex" "$TEST_DIR/ocw"; fake_openclaw
    (cd "$repo" && env "HOME=$TEST_DIR/home" "CODEX_HOME=$TEST_DIR/codex" \
        "OPENCLAW_WORKSPACE=$TEST_DIR/ocw" "OPENCLAW_BIN=$TEST_DIR/bin/openclaw" bash scripts/connect-agent.sh "$agent" --wire-sandbox "$@")
}

# connect_flags <repo> <agent> <flag...> — a REAL connect, not a sandbox wiring: the only
# way to reach the marker, the git hooks, and the scope hooks. Everything it
# writes stays in the temp repo or the temp HOME.
connect_flags() {
    local repo="$1" agent="$2"; shift 2
    mkdir -p "$TEST_DIR/home" "$TEST_DIR/codex" "$TEST_DIR/ocw"; fake_openclaw
    (cd "$repo" && env "HOME=$TEST_DIR/home" "CODEX_HOME=$TEST_DIR/codex" \
        "OPENCLAW_WORKSPACE=$TEST_DIR/ocw" "OPENCLAW_BIN=$TEST_DIR/bin/openclaw" bash scripts/connect-agent.sh "$agent" "$@")
}

# relink <repo> <agent> — what the post-merge hook runs for each agent in turn.
relink() { connect_flags "$1" "$2" --relink; }

# add_scope_hook <repo> <scope> <agent-suffix|""> [exit-code] — an executable
# connect hook in <scope>/scripts that appends its argv to <repo>/hook-calls.txt.
add_scope_hook() {
    local repo="$1" scope="$2" suffix="$3" rc="${4:-0}" name="connect-agent"
    [[ -n "$suffix" ]] && name="connect-agent.$suffix"
    mkdir -p "$repo/$scope/scripts"
    cat > "$repo/$scope/scripts/$name.sh" <<EOF
#!/usr/bin/env bash
echo "$name|\$1|\$2|\$3" >> "$repo/hook-calls.txt"
[[ $rc -eq 0 ]] || echo "hook is unhappy" >&2
exit $rc
EOF
    chmod +x "$repo/$scope/scripts/$name.sh"
}

hook_calls() { cat "$1/hook-calls.txt" 2>/dev/null; }

# resolve <repo> <leaf> — TSV of resolved skills (empty agent = no filtering).
resolve() { skills_resolve "$1" "" "$2"; }
# tier of <name> in resolved TSV, or "ABSENT".
tier_of() { local t; t="$(awk -F'\t' -v n="$2" '$1==n{print $4}' <<< "$1")"; echo "${t:-ABSENT}"; }

# ---------------------------------------------------------------------------
# Tests — scope chain
# ---------------------------------------------------------------------------

test_scope_chain_shallow_to_deep() {
    local r; r="$(setup_fake_exobrain)"; add_group "$r" acme; add_person "$r" groups/acme/people/alice
    local chain; chain="$(build_scope_chain "$r" groups/acme/people/alice/hosts/h1 | tr '\n' ' ')"
    assert_eq "global groups/acme groups/acme/people/alice groups/acme/people/alice/hosts/h1 " "$chain" "chain shallow->deep"
}

# ---------------------------------------------------------------------------
# Tests — handle classification (what the setup wizard gates on)
# ---------------------------------------------------------------------------

test_person_scope_ids_lists_people_only() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice; add_person "$r" groups/acme/people/bob
    add_group "$r" acme
    mkdir -p "$r/lab"; printf '# lab\n' > "$r/lab/AGENTS.md"   # standalone scope, not a person
    assert_eq "alice bob" "$(person_scope_ids "$r" | tr '\n' ' ' | sed 's/ $//')" "person scopes at any depth, nothing else"
}

test_handle_free_when_unused() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    assert_eq "" "$(handle_taken_by "$r" carol)" "an unused id is free"
}

test_handle_taken_by_person() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    assert_eq "person people/alice" "$(handle_taken_by "$r" alice)" "an existing person is reported as such"
}

# The gate that matters: hosts (and any other scope type) share the handle
# namespace, because identity is name-matched. `--handle h1` would connect
# alice's host scope as if it were a person.
test_handle_taken_by_non_person_scope() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    assert_eq "host people/alice/hosts/h1" "$(handle_taken_by "$r" h1)" "a host name collides with the handle namespace"
}

test_generic_handles_flagged() {
    is_generic_handle admin   || { echo "admin not flagged"; return 1; }
    is_generic_handle ADMIN   || { echo "uppercase not flagged"; return 1; }
    is_generic_handle root    || { echo "root not flagged"; return 1; }
    is_generic_handle carol  && { echo "a real name was flagged"; return 1; }
    return 0
}

# ---------------------------------------------------------------------------
# Tests — scope hooks
# ---------------------------------------------------------------------------

test_scope_hook_runs_with_scope_args() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_scope_hook "$r" people/alice ""
    connect_flags "$r" claude --handle alice --host h1 >/dev/null 2>&1 || return 1
    assert_eq "connect-agent|claude|$r/.claude|$r/people/alice" "$(hook_calls "$r")" \
        "the hook gets agent, target dir, and its own scope dir"
}

# Every scope in the chain runs, shallow→deep — not just the connected leaf.
test_scope_hooks_run_shallow_to_deep() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_scope_hook "$r" people/alice ""
    add_scope_hook "$r" people/alice/hosts/h1 ""
    connect_flags "$r" claude --handle alice --host h1 >/dev/null 2>&1 || return 1
    assert_eq "people/alice people/alice/hosts/h1" \
        "$(hook_calls "$r" | sed "s|^[^|]*|$r|;s|.*$r/||" | tr '\n' ' ' | sed 's/ $//')" \
        "person hook runs before its host's"
}

test_scope_hook_agent_specific_is_filtered() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_scope_hook "$r" people/alice codex
    connect_flags "$r" claude --handle alice --host h1 >/dev/null 2>&1 || return 1
    assert_eq "" "$(hook_calls "$r")" "another agent's hook is not run" || return 1
    connect_flags "$r" codex --handle alice --host h1 >/dev/null 2>&1 || return 1
    assert_contains "$(hook_calls "$r")" "connect-agent.codex|codex|" "its own agent runs it"
}

# The universal hook and this agent's hook both run, universal first.
test_scope_hook_both_variants_run() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_scope_hook "$r" people/alice ""
    add_scope_hook "$r" people/alice claude
    connect_flags "$r" claude --handle alice --host h1 >/dev/null 2>&1 || return 1
    assert_eq "connect-agent connect-agent.claude" \
        "$(hook_calls "$r" | cut -d'|' -f1 | tr '\n' ' ' | sed 's/ $//')" "universal first, then agent-specific"
}

# A scope's own extra must never cost the human their wiring.
test_scope_hook_failure_is_reported_not_fatal() {
    local r out; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_scope_hook "$r" people/alice "" 3
    out="$(connect_flags "$r" claude --handle alice --host h1 2>&1)" || return 1
    assert_contains "$out" "failed (exit 3) — connect continues" "the failure is named" || return 1
    assert_contains "$out" "hook is unhappy" "its output is surfaced" || return 1
    assert_contains "$out" "✓ Connected claude." "the connect still completes"
}

# The same guarantee for the deepest scope's *last* hook failing **silently** —
# the case the loop tails decide, and the one an output-producing fixture can
# never reach. Printing the hook's (empty) output runs a read loop whose body
# ends on a false test; that status is the loop's, the enclosing loops' and
# finally run_scope_hooks', whose bare call site aborts the connect under
# `set -e` — after the surface is written and before "✓ Connected".
test_scope_hook_silent_failure_is_not_fatal() {
    local r out; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    mkdir -p "$r/people/alice/hosts/h1/scripts"
    printf '#!/usr/bin/env bash\nexit 4\n' > "$r/people/alice/hosts/h1/scripts/connect-agent.claude.sh"
    chmod +x "$r/people/alice/hosts/h1/scripts/connect-agent.claude.sh"
    out="$(connect_flags "$r" claude --handle alice --host h1 2>&1)" || return 1
    assert_contains "$out" "failed (exit 4) — connect continues" "the failure is named" || return 1
    assert_contains "$out" "✓ Connected claude." "the connect still completes"
}

# Wiring a sandbox promises no writes outside the target dir; a hook is arbitrary code.
test_scope_hooks_skipped_on_wire_sandbox() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_scope_hook "$r" people/alice ""
    wire_sandbox_flags "$r" claude --handle alice --host h1 >/dev/null 2>&1 || return 1
    assert_eq "" "$(hook_calls "$r")" "no hook runs under --wire-sandbox"
}

# The repo root's scripts/connect-agent.sh is the connector itself: running it as
# a scope hook would recurse.
test_global_connector_is_not_a_scope_hook() {
    local r out; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    out="$(connect_flags "$r" claude --handle alice --host h1 2>&1)" || return 1
    assert_eq "1" "$(grep -c '✓ Connected claude.' <<< "$out")" "the connector runs once, not recursively"
}

# ---------------------------------------------------------------------------
# Tests — the setup wizard, driven over a pty
# ---------------------------------------------------------------------------
# The wizard reads /dev/tty, so it only runs with a terminal attached. These
# drive it through one, which is the only way to reach the prompts, the handle
# gates, and the scope menu. `--configure` performs a real connect, contained to
# the temp repo (Claude's surface is <repo>/.claude, the hooks <repo>/.git).
# python3 supplies the pty; with none installed the cases self-skip, keeping the
# suite runnable on bash + jq alone.

# drive_wizard <repo> <answer>|<answer>|… — feed one answer each time the
# connector falls quiet; print the transcript.
drive_wizard() {
    local repo="$1" answers="$2"
    cat > "$TEST_DIR/drive.py" <<'PY'
import os, pty, select, sys, time
answers = os.environ["ANSWERS"].split("|")
pid, fd = pty.fork()
if pid == 0:
    os.execv(sys.argv[1], sys.argv[1:])
out, i, deadline = b"", 0, time.time() + 30
while time.time() < deadline:
    r, _, _ = select.select([fd], [], [], 0.4)
    if r:
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        out += chunk
    elif i < len(answers):
        os.write(fd, (answers[i] + "\n").encode()); i += 1
    else:
        break
os.close(fd); os.waitpid(pid, 0)
sys.stdout.write(out.decode(errors="replace").replace("\r\n", "\n"))
PY
    ANSWERS="$answers" python3 "$TEST_DIR/drive.py" "$repo/scripts/connect-agent.sh" claude --configure 2>/dev/null
}

# wizard_fixture — two people (alice, zoe) so a menu always has an unchecked
# last row, and a fixed git email so the derived default handle is "dev".
wizard_fixture() {
    local r; r="$(setup_fake_exobrain)"
    add_person "$r" people/alice; add_person "$r" people/zoe
    git -C "$r" config user.email dev@example.com
    echo "$r"
}

test_wizard_gates_generic_and_taken_handles() {
    command -v python3 >/dev/null 2>&1 || { echo "SKIP: python3 unavailable"; return 0; }
    local r t; r="$(wizard_fixture)"
    t="$(drive_wizard "$r" 'admin|n|alice|n|h1|carol|mbp|||')"
    assert_contains "$t" "People already here: alice zoe" "existing people are listed up front" || return 1
    assert_contains "$t" "'admin' is a machine login" "a machine login is challenged" || return 1
    assert_contains "$t" "'alice' is an existing person scope" "an existing person is challenged" || return 1
    assert_contains "$t" "'h1' already names a host scope" "a non-person scope name is refused" || return 1
    assert_eq "carol" "$(jq -r '.person' "$r/.exobrain.json")" "the accepted handle is stored" || return 1
    assert_file "$r/people/carol/AGENTS.md" "the new person scope is scaffolded"
}

# A generic default is never offered for a bare Enter — the prompt drops its
# "[default]" and asks outright.
test_wizard_withholds_generic_default() {
    command -v python3 >/dev/null 2>&1 || { echo "SKIP: python3 unavailable"; return 0; }
    local r t; r="$(wizard_fixture)"
    git -C "$r" config user.email admin@example.com
    t="$(drive_wizard "$r" 'carol|mbp|||')"
    assert_not_contains "$t" "[admin]" "a machine login is not offered as the default" || return 1
    assert_eq "carol" "$(jq -r '.person' "$r/.exobrain.json")" "the typed handle is stored"
}

# Regression: the scope menu's last row is unchecked here (zoe's host). A
# selection loop that ends on a false test returns non-zero, and as a function's
# last command that aborted the whole wizard under `set -e` — after the human had
# answered every prompt, leaving no config behind.
test_wizard_completes_with_unchecked_last_row() {
    command -v python3 >/dev/null 2>&1 || { echo "SKIP: python3 unavailable"; return 0; }
    local r t; r="$(wizard_fixture)"
    t="$(drive_wizard "$r" 'alice|y|h1|||')"
    assert_contains "$t" "✓ Connected claude." "the connect runs to completion" || return 1
    assert_file "$r/.exobrain.json" "config is written" || return 1
    assert_eq "alice" "$(jq -r '.person' "$r/.exobrain.json")" "the joined person is stored" || return 1
    assert_eq "people/alice,people/alice/hosts/h1" \
        "$(jq -r '.connected_scopes | join(",")' "$r/.exobrain.json")" "person + host connected, zoe's left out" || return 1
    assert_file "$r/local/AGENTS.md" "the first run creates the gitignored local/ scope" || return 1
    assert_not_contains "$t" "[ ] local" "local/ auto-joins, so the menu does not offer it"
}

# ---------------------------------------------------------------------------
# Tests — opt-in resolution (force / owner / override / deepest / off)
# ---------------------------------------------------------------------------

test_force_reaches_nonowner() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global shared optional force
    local res; res="$(resolve "$r" people/alice/hosts/h1)"
    assert_eq "optional" "$(tier_of "$res" shared)" "forced global reaches a non-owner"
}

test_owner_gated_off_for_others() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice; add_person "$r" people/bob
    declare_skill "$r" people/bob private optional   # owner=bob, not forced
    # alice connects → bob's private skill must be absent (off)
    local res; res="$(resolve "$r" people/alice/hosts/h1)"
    assert_eq "ABSENT" "$(tier_of "$res" private)" "non-owned, non-forced skill is off for others"
}

test_owner_match_enables_for_owner() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/bob
    declare_skill "$r" people/bob private always     # owner=bob, not forced
    local res; res="$(resolve "$r" people/bob/hosts/h1)"
    assert_eq "always" "$(tier_of "$res" private)" "owner-match enables own non-forced skill"
}

# The stored .person key is authoritative for owner-match, not the folder type:
# here the config names zoe while the connected person scope is bob, so bob's own
# owner-gated skill must go off and self-ids must be ["zoe"].
test_stored_person_overrides_type() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/bob
    declare_skill "$r" people/bob private always     # owner=bob, not forced
    printf '{"connected_scopes":["people/bob/hosts/h1"],"person":"zoe","agents":["claude"]}\n' > "$r/.exobrain.json"
    assert_eq '["zoe"]' "$(owner_self_ids "$r" people/bob/hosts/h1)" "stored .person wins over type-derivation" || return 1
    local res; res="$(resolve "$r" people/bob/hosts/h1)"
    assert_eq "ABSENT" "$(tier_of "$res" private)" "owner-match keys off stored person, not folder type"
}

test_override_opts_in() {
    local r; r="$(setup_fake_exobrain)"; add_group "$r" acme; add_person "$r" groups/acme/people/alice
    declare_skill "$r" groups/acme team-skill optional        # group decl, owner=acme, not forced
    override_skill "$r" groups/acme/people/alice team-skill groups/acme always  # alice opts in
    local res; res="$(resolve "$r" groups/acme/people/alice/hosts/h1)"
    assert_eq "always" "$(tier_of "$res" team-skill)" "override opts a non-forced skill in"
}

test_override_off_shadows_force() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global shared always force             # forced global
    override_skill "$r" people/alice shared global off        # alice opts out
    local res; res="$(resolve "$r" people/alice/hosts/h1)"
    assert_eq "off" "$(tier_of "$res" shared)" "deeper off override shadows a forced global"
}

test_deepest_override_wins() {
    local r; r="$(setup_fake_exobrain)"; add_group "$r" acme; add_person "$r" groups/acme/people/alice
    declare_skill "$r" global shared optional force
    override_skill "$r" groups/acme shared global always      # group says always
    override_skill "$r" groups/acme/people/alice shared global unlisted  # person says unlisted (deeper)
    local res; res="$(resolve "$r" groups/acme/people/alice/hosts/h1)"
    assert_eq "unlisted" "$(tier_of "$res" shared)" "deepest override wins"
}

test_unlisted_resolves() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global danger unlisted force
    local res; res="$(resolve "$r" people/alice/hosts/h1)"
    assert_eq "unlisted" "$(tier_of "$res" danger)" "unlisted resolves as unlisted"
}

# ---------------------------------------------------------------------------
# Tests — description extraction (what the optional-skills index renders)
# ---------------------------------------------------------------------------

# write_desc <file> <frontmatter-description-lines> — a SKILL.md whose frontmatter
# carries the given raw `description:` text, verbatim.
write_desc() { mkdir -p "$(dirname "$1")"; printf -- '---\nname: s\n%b\n---\n# body\ndescription: body line, not frontmatter\n' "$2" > "$1"; }

test_description_single_line_forms() {
    local f="$TEST_DIR/s/SKILL.md"
    write_desc "$f" 'description: a plain one liner'
    assert_eq "a plain one liner" "$(skills_extract_description "$f")" "plain scalar" || return 1
    write_desc "$f" 'description: "a quoted one liner"'
    assert_eq "a quoted one liner" "$(skills_extract_description "$f")" "double-quoted scalar" || return 1
    write_desc "$f" "description: 'a quoted one liner'"
    assert_eq "a quoted one liner" "$(skills_extract_description "$f")" "single-quoted scalar"
}

# The reported defect: a folded description rendered as the bare fold indicator,
# leaving the index row blank for exactly the skills it had to describe.
test_description_folded_block() {
    local f="$TEST_DIR/s/SKILL.md"
    write_desc "$f" 'description: >\n  line one\n  line two'
    assert_eq "line one line two" "$(skills_extract_description "$f")" "folded block joined" || return 1
    write_desc "$f" 'description: |\n  line one\n  line two'
    assert_eq "line one line two" "$(skills_extract_description "$f")" "literal block joined" || return 1
    write_desc "$f" 'description: >-\n  chomped'
    assert_eq "chomped" "$(skills_extract_description "$f")" "chomping indicator accepted" || return 1
    write_desc "$f" 'description: >\n  para one\n\n  para two'
    assert_eq "para one para two" "$(skills_extract_description "$f")" "blank line inside the block folded"
}

# A block scalar must stop at the next key and at the frontmatter fence — bleeding
# into either one puts YAML or body prose in the index row.
test_description_block_stops_at_boundaries() {
    local f="$TEST_DIR/s/SKILL.md"
    write_desc "$f" 'description: >\n  the description\nname: not-the-description'
    assert_eq "the description" "$(skills_extract_description "$f")" "stops at the next key" || return 1
    write_desc "$f" 'description: >\n  the description'
    assert_eq "the description" "$(skills_extract_description "$f")" "stops at the closing fence"
}

test_description_absent_or_body_only() {
    local f="$TEST_DIR/s/SKILL.md"
    printf -- '---\nname: s\n---\n# body\ndescription: body line\n' > "$f"
    assert_eq "" "$(skills_extract_description "$f")" "no frontmatter description" || return 1
    printf -- '# body\ndescription: body line\n' > "$f"
    assert_eq "" "$(skills_extract_description "$f")" "body text is not frontmatter" || return 1
    assert_eq "" "$(skills_extract_description "$TEST_DIR/s/missing.md")" "missing file"
}

# End to end: a folded description has to survive into the generated index, which
# is the only thing telling the agent what an un-loaded optional skill does.
test_optional_index_carries_folded_description() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global optme optional force
    write_desc "$r/skills/optme/SKILL.md" 'description: >\n  folded across\n  two lines'
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    local i; i="$(claude_index "$r")"
    assert_contains "$i" "folded across two lines" "folded description rendered in the index" || return 1
    assert_not_contains "$i" "| > |" "no bare fold indicator as the summary"
}

# ---------------------------------------------------------------------------
# Tests — tools resolution
# ---------------------------------------------------------------------------

test_tools_resolve_deepest_wins() {
    local r; r="$(setup_fake_exobrain)"; add_group "$r" acme; add_person "$r" groups/acme/people/alice
    add_tool "$r" global dup "shallow global dup."
    add_tool "$r" groups/acme dup "deep group dup."
    add_tool "$r" global gtool "global only."
    local tsv; tsv="$(tools_resolve "$r" groups/acme/people/alice/hosts/h1)"
    assert_contains "$tsv" "groups/acme/tools/dup.md" "deepest tool doc wins" || return 1
    assert_not_contains "$tsv" "$(printf 'dup\ttools/dup.md')" "shallow dup shadowed" || return 1
    assert_contains "$tsv" "gtool" "global-only tool present"
}

test_tools_resolve_excludes_template() {
    local r; r="$(setup_fake_exobrain)"
    add_tool "$r" global example-tool "the template."
    printf '# Tools\nreadme.\n' > "$r/tools/README.md"
    local tsv; tsv="$(tools_resolve "$r" "")"
    assert_eq "" "$tsv" "README + example-tool excluded from the catalog"
}

# ---------------------------------------------------------------------------
# Tests — Claude surface (manifest of @-imports)
# ---------------------------------------------------------------------------

test_claude_manifest_relative_and_resolves() {
    local r; r="$(setup_fake_exobrain)"; add_group "$r" acme; add_person "$r" groups/acme/people/alice
    write_config "$r" groups/acme/people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    local m; m="$(claude_manifest "$r")"
    assert_contains "$m" "@../groups/acme/AGENTS.md" "group spec imported (relative)" || return 1
    assert_contains "$m" "@../groups/acme/people/alice/AGENTS.md" "person spec imported" || return 1
    assert_not_contains "$m" "@../AGENTS.md" "global omitted from manifest (loaded via root CLAUDE.md)" || return 1
    # every @-import resolves to a real file, relative to .claude/
    local p; while IFS= read -r p; do
        [[ -z "$p" ]] && continue
        assert_file "$r/.claude/${p#@}" "manifest import resolves: $p" || return 1
    done < <(grep '^@' <<< "$m")
    assert_file "$r/.claude/CLAUDE.md" "generated CLAUDE.md" || return 1
    local c; c="$(cat "$r/.claude/CLAUDE.md")"
    assert_contains "$c" "@connected-scopes.md" "CLAUDE.md imports manifest" || return 1
    assert_no_file "$r/.claude/AGENTS.override.md" "no stale inlined override"
}

# Claude is the one surface that reads the indexes as files on disk, so every
# @-import in the generated CLAUDE.md must land on one.
test_claude_index_imports_resolve() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global optme optional force
    add_tool "$r" global github "Read and act on GitHub via the gh CLI."
    add_domain "$r" health "Conditions, meds, providers, and insurance."
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    local c; c="$(cat "$r/.claude/CLAUDE.md")"
    assert_contains "$c" "@optional-skills.md" "CLAUDE.md imports the optional-skills index" || return 1
    assert_contains "$c" "@tools-index.md" "CLAUDE.md imports the tools index" || return 1
    assert_contains "$c" "@knowledge-index.md" "CLAUDE.md imports the knowledge index" || return 1
    local p; while IFS= read -r p; do
        [[ -z "$p" ]] && continue
        assert_file "$r/.claude/${p#@}" "CLAUDE.md import resolves: $p" || return 1
    done < <(grep '^@' <<< "$c")
    # The durable copies carry the generated content, not an empty placeholder.
    assert_contains "$(claude_index "$r")" "optme" "optional-skills.md holds its rows" || return 1
    assert_contains "$(claude_tools "$r")" "github" "tools-index.md holds its rows" || return 1
    assert_contains "$(claude_knowledge "$r")" "health" "knowledge-index.md holds its rows"
}

# Regression for the set -e abort: a connected scope with no per-agent sidecar must
# still wire cleanly (the manifest emitter's last branch returns 0).
test_wire_no_sidecar_exit0() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice  # no CLAUDE.md sidecars
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1
    assert_eq "0" "$?" "wiring exits 0 when scopes lack sidecars"
}

test_always_skill_linked_unlisted_not() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global linkme always force
    declare_skill "$r" global hideme unlisted force
    declare_skill "$r" global optme optional force
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    assert_symlink "$r/.claude/skills/linkme" "always skill linked" || return 1
    assert_no_file "$r/.claude/skills/hideme" "unlisted skill not linked" || return 1
    local idx; idx="$(claude_index "$r")"
    assert_contains "$idx" "optme" "optional skill indexed" || return 1
    assert_not_contains "$idx" "hideme" "unlisted skill not in optional index"
}

# ---------------------------------------------------------------------------
# Tests — Codex surface (in-repo AGENTS.override.md, read natively)
# ---------------------------------------------------------------------------

test_codex_inlines_specs() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 codex
    wire_sandbox "$r" codex >/dev/null 2>&1 || return 1
    assert_file "$r/AGENTS.override.md" "codex override generated in-repo" || return 1
    local a; a="$(cat "$r/AGENTS.override.md")"
    # The override supersedes the bare AGENTS.md, so it must carry the root spec…
    assert_contains "$a" "<!-- scope: global -->" "root spec inlined into override" || return 1
    # …plus each deeper scope's spec.
    assert_contains "$a" "person scope" "person spec inlined into override" || return 1
    # Codex's surface is in-repo, not in CODEX_HOME.
    assert_no_file "$TEST_DIR/codex/AGENTS.md" "no marker block left in ~/.codex/AGENTS.md"
}

# The indexes are build inputs for the composed surface, not deliverables: Codex
# reads them inlined in the override, so nothing belongs in CODEX_HOME — a shared
# dir two checkouts would overwrite, and which the connector leaves untouched.
test_codex_indexes_inlined_not_in_home() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global optme optional force
    add_tool "$r" global github "Read and act on GitHub via the gh CLI."
    add_domain "$r" health "Conditions, meds, providers, and insurance."
    write_config "$r" people/alice/hosts/h1 codex
    wire_sandbox "$r" codex >/dev/null 2>&1 || return 1
    local a; a="$(cat "$r/AGENTS.override.md")"
    assert_contains "$a" "<!-- optional-skills index -->" "optional-skills index inlined" || return 1
    assert_contains "$a" "<!-- tools index -->" "tools index inlined" || return 1
    assert_contains "$a" "<!-- knowledge index -->" "knowledge index inlined" || return 1
    assert_contains "$a" "optme" "optional skill row inlined" || return 1
    assert_contains "$a" "github" "tool row inlined" || return 1
    assert_contains "$a" "health" "domain row inlined" || return 1
    assert_eq "" "$(dir_listing "$TEST_DIR/codex")" \
        "nothing written to CODEX_HOME"
}

# A sandbox wiring advertised as side-effect-free must refuse the one default that isn't:
# openclaw's AGENTS.md targets the real home config dir when the override is unset.
test_wire_openclaw_refuses_without_workspace() {
    local r out; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    out="$(cd "$r" && env "HOME=$TEST_DIR/hm" "CODEX_HOME=$TEST_DIR/codex" "OPENCLAW_WORKSPACE=" \
        bash scripts/connect-agent.sh openclaw --wire-sandbox 2>&1)" && { echo "should refuse"; return 1; }
    assert_contains "$out" "OPENCLAW_WORKSPACE" "error names the override" || return 1
    assert_no_file "$TEST_DIR/hm/.openclaw/workspace/AGENTS.md" "nothing written to home workspace"
}

# ---------------------------------------------------------------------------
# Tests — OpenClaw surface (workspace AGENTS.md marker block)
# ---------------------------------------------------------------------------

test_openclaw_indexes_inlined_not_in_home() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global optme optional force
    add_tool "$r" global github "Read and act on GitHub via the gh CLI."
    add_domain "$r" health "Conditions, meds, providers, and insurance."
    write_config "$r" people/alice/hosts/h1 openclaw
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    local u; u="$(cat "$TEST_DIR/ocw/AGENTS.md")"
    assert_contains "$u" "<!-- scope: root -->" "root AGENTS.md inlined" || return 1
    [[ "$u" == *"<!-- scope: root -->"*"<!-- scope: people/alice -->"* ]] \
        || { echo "root AGENTS.md must come before the deeper scopes"; return 1; }
    assert_contains "$u" "<!-- optional-skills index -->" "optional-skills index inlined" || return 1
    assert_contains "$u" "<!-- tools index -->" "tools index inlined" || return 1
    assert_contains "$u" "<!-- knowledge index -->" "knowledge index inlined" || return 1
    assert_contains "$u" "optme" "optional skill row inlined" || return 1
    assert_contains "$u" "github" "tool row inlined" || return 1
    assert_contains "$u" "health" "domain row inlined" || return 1
    # AGENTS.md is the surface; no index files alongside it.
    assert_no_file "$TEST_DIR/ocw/optional-skills.md" "no optional-skills.md in OPENCLAW_WORKSPACE" || return 1
    assert_no_file "$TEST_DIR/ocw/tools-index.md" "no tools-index.md in OPENCLAW_WORKSPACE" || return 1
    assert_no_file "$TEST_DIR/ocw/knowledge-index.md" "no knowledge-index.md in OPENCLAW_WORKSPACE" || return 1
    # AGENTS.md is the surface and SOUL.md the stub that defers to it; skills/ is
    # OpenClaw's always-tier link dir. Nothing else: USER.md is never created, since
    # OpenClaw injects at most 4000 chars of it.
    assert_eq "AGENTS.md SOUL.md skills" "$(dir_listing "$TEST_DIR/ocw")" \
        "only AGENTS.md, the SOUL.md stub + the skills link dir written to OPENCLAW_WORKSPACE"
}

# The connector owns the workspace AGENTS.md whole: the runtime's seeded text is kept
# once beside it as AGENTS.pre-exobrain.md and never rides into the prompt again.
test_openclaw_agents_md_owned_whole() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/ocw"
    printf '# AGENTS.md\n\nRuntime conventions.\n\n<!-- BEGIN exobrain -->\nold block\n<!-- END exobrain -->\n\n## Group chats\n\nStay quiet.\n' > "$TEST_DIR/ocw/AGENTS.md"
    local out; out="$(wire_sandbox "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    local a; a="$(cat "$TEST_DIR/ocw/AGENTS.md")"
    [[ "$a" == "<!-- Auto-generated by connect-agent.sh"*"# AGENTS.md"*"<!-- BEGIN exobrain -->"*"<!-- scope: root -->"*"<!-- END exobrain -->" ]] \
        || { echo "AGENTS.md must be the header plus the block, nothing else: $a"; return 1; }
    assert_not_contains "$a" "Runtime conventions." "runtime text no longer in AGENTS.md" || return 1
    assert_not_contains "$a" "Stay quiet." "text below the old block no longer in AGENTS.md" || return 1
    assert_not_contains "$a" "old block" "old block content replaced" || return 1
    local k; k="$(cat "$TEST_DIR/ocw/AGENTS.pre-exobrain.md")"
    assert_contains "$k" "Runtime conventions." "runtime text kept aside" || return 1
    assert_contains "$k" "Stay quiet." "text below the old block kept aside" || return 1
    assert_not_contains "$k" "old block" "the old block itself is not kept" || return 1
    assert_contains "$out" "kept as AGENTS.pre-exobrain.md" "run names where the text went" || return 1
    assert_contains "$out" "AGENTS.md is " "run reports the surface size against the budget"
}

# A second run regenerates the same file without a warning or a second copy aside.
test_openclaw_agents_md_regeneration_is_quiet() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    local first; first="$(cat "$TEST_DIR/ocw/AGENTS.md")"
    local out; out="$(wire_sandbox "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "carried text outside" "header-only file is not reported" || return 1
    assert_no_file "$TEST_DIR/ocw/AGENTS.pre-exobrain.md" "nothing kept aside" || return 1
    assert_eq "$first" "$(cat "$TEST_DIR/ocw/AGENTS.md")" "the same file both times" || return 1
    assert_contains "$out" "AGENTS.md (generated)"
}

# COMPAT 0002 (remove after 2027-03-13) — both USER.md migration tests go with the shim.
# A block an earlier connect put in USER.md is removed, the human text around it is
# kept and named as still injected; a USER.md that was only the block goes entirely.
test_openclaw_user_md_block_removed_text_kept() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/ocw"
    printf '# USER.md\n\nCall me Alex.\n\n<!-- BEGIN exobrain -->\nold surface\n<!-- END exobrain -->\n' > "$TEST_DIR/ocw/USER.md"
    local out; out="$(wire_sandbox "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    local u; u="$(cat "$TEST_DIR/ocw/USER.md")"
    assert_contains "$u" "Call me Alex." "human text kept" || return 1
    assert_not_contains "$u" "old surface" "the stale block is gone" || return 1
    assert_not_contains "$u" "BEGIN exobrain" "its markers too" || return 1
    assert_contains "$out" "stale exobrain block removed" || return 1
    assert_contains "$out" "USER.md exists" "what is left is named as still injected" || return 1
    assert_contains "$(cat "$TEST_DIR/ocw/AGENTS.md")" "<!-- scope: root -->" "the surface is in AGENTS.md"
}
test_openclaw_user_md_of_only_the_block_is_removed() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/ocw"
    printf '<!-- BEGIN exobrain -->\nold surface\n<!-- END exobrain -->\n' > "$TEST_DIR/ocw/USER.md"
    local out; out="$(wire_sandbox "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_no_file "$TEST_DIR/ocw/USER.md" "a file that was only the block is gone" || return 1
    assert_contains "$out" "it held only the stale exobrain block" || return 1
    assert_not_contains "$out" "USER.md exists" "nothing left to warn about"
}

# SOUL.md: written as the stub when absent or already the connector's; a hand-written
# one is left alone and named, since OpenClaw injects it as the persona to follow.
test_openclaw_soul_stub_and_hand_written_soul() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    local out; out="$(wire_sandbox "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    local s; s="$(cat "$TEST_DIR/ocw/SOUL.md")"
    assert_contains "$s" "follow the exobrain block" "stub defers to the block" || return 1
    assert_contains "$out" "SOUL.md (stub)" || return 1
    printf '# SOUL.md\n\n- Be terse.\n' > "$TEST_DIR/ocw/SOUL.md"
    out="$(wire_sandbox "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_eq "$(printf '# SOUL.md\n\n- Be terse.')" "$(cat "$TEST_DIR/ocw/SOUL.md")" "hand-written SOUL.md untouched" || return 1
    assert_contains "$out" "SOUL.md is hand-written" "run names the persona file"
}

# MEMORY.md at the workspace root is injected into every direct chat; the run says so
# and leaves the file, since what is durable in it must first be moved by hand.
test_openclaw_memory_md_warned_not_deleted() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/ocw"; printf '# MEMORY.md\n\n- A lesson.\n' > "$TEST_DIR/ocw/MEMORY.md"
    local out; out="$(wire_sandbox "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "MEMORY.md exists" || return 1
    assert_eq "$(printf '# MEMORY.md\n\n- A lesson.')" "$(cat "$TEST_DIR/ocw/MEMORY.md")" "MEMORY.md left for the human to sweep"
}

# Past the per-file budget OpenClaw keeps a head and a tail; the connect says so and
# still completes.
test_openclaw_oversize_surface_warned() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    python3 -c "print('x' * 81000)" > "$r/AGENTS.md"
    local out; out="$(wire_sandbox "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "over the 80000-char per-file bootstrap budget" "oversize surface warned"
}

# ---------------------------------------------------------------------------
# Tests — tools index injection
# ---------------------------------------------------------------------------

test_tools_index_claude() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_tool "$r" global github "Read and act on GitHub via the gh CLI."
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    assert_file "$r/.claude/tools-index.md" "tools-index.md generated" || return 1
    local t; t="$(claude_tools "$r")"
    assert_contains "$t" "github" "tool row present" || return 1
    assert_contains "$t" "Read and act on GitHub via the gh CLI." "first-line summary extracted" || return 1
    local c; c="$(cat "$r/.claude/CLAUDE.md")"
    assert_contains "$c" "@tools-index.md" "CLAUDE.md imports the tools index"
}

# A purpose paragraph hard-wrapped across lines lands in the index whole, and ends at
# the first blank line — the next paragraph is not part of the summary.
test_tools_index_joins_wrapped_purpose() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_tool "$r" global mail "$(printf 'Read and send the family mail through the\n  mail CLI, as the personal account.\n\n## Setup\n\nNot part of it.')"
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    local t; t="$(claude_tools "$r")"
    assert_contains "$t" "Read and send the family mail through the mail CLI, as the personal account." "wrapped lines joined" || return 1
    assert_not_contains "$t" "Not part of it" "the summary stops at the paragraph's end"
}

test_tools_index_empty_skip() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice  # no tool docs
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    assert_no_file "$r/.claude/tools-index.md" "no tools-index.md when no tool docs" || return 1
    local c; c="$(cat "$r/.claude/CLAUDE.md")"
    assert_not_contains "$c" "@tools-index.md" "CLAUDE.md does not import a missing tools index"
}

# ---------------------------------------------------------------------------
# Tests — knowledge index injection
# ---------------------------------------------------------------------------

test_knowledge_index_claude() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_domain "$r" health "Conditions, meds, providers, and insurance."
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    assert_file "$r/.claude/knowledge-index.md" "knowledge-index.md generated" || return 1
    local d; d="$(claude_knowledge "$r")"
    # Both dead-copy prunes identify a stale index by this heading rather than by
    # name, so a human's same-named file survives — change the heading, change them.
    assert_contains "$d" "# Knowledge domains" "heading matches the dead-copy prunes" || return 1
    assert_contains "$d" "health" "domain row present" || return 1
    assert_contains "$d" $'`knowledge/<name>/README.md`\n- health: ' "README path once for the group, the row under it" || return 1
    assert_contains "$d" "Conditions, meds, providers, and insurance." "summary extracted from frontmatter" || return 1
    local c; c="$(cat "$r/.claude/CLAUDE.md")"
    assert_contains "$c" "@knowledge-index.md" "CLAUDE.md imports the knowledge index"
}

# A domain (or tool doc) going away must take its durable copy with it — otherwise
# Claude keeps @-importing an index that no longer describes the checkout.
test_claude_index_removed_when_source_goes() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    add_domain "$r" health "Conditions, meds, providers, and insurance."
    add_tool "$r" global github "Read and act on GitHub via the gh CLI."
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    assert_file "$r/.claude/knowledge-index.md" "knowledge index present while the domain exists" || return 1
    rm -rf "$r/knowledge" "$r/tools"
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    assert_no_file "$r/.claude/knowledge-index.md" "stale knowledge index cleared on relink" || return 1
    assert_no_file "$r/.claude/tools-index.md" "stale tools index cleared on relink" || return 1
    local c; c="$(cat "$r/.claude/CLAUDE.md")"
    assert_not_contains "$c" "@knowledge-index.md" "CLAUDE.md drops the removed knowledge import" || return 1
    assert_not_contains "$c" "@tools-index.md" "CLAUDE.md drops the removed tools import"
}

test_knowledge_index_empty_skip() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice  # no knowledge/
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    assert_no_file "$r/.claude/knowledge-index.md" "no knowledge-index.md when no knowledge/" || return 1
    local c; c="$(cat "$r/.claude/CLAUDE.md")"
    assert_not_contains "$c" "@knowledge-index.md" "CLAUDE.md does not import a missing knowledge index"
}

# ---------------------------------------------------------------------------
# Tests — connect marker / --relink gating
# ---------------------------------------------------------------------------

# fresh_clone_claude_dir <repo> — the shape every clone has before anyone
# connects: .claude/ exists because settings.json is committed, nothing else.
fresh_clone_claude_dir() {
    mkdir -p "$1/.claude"
    printf '{"hooks":{}}\n' > "$1/.claude/settings.json"
}

# The post-merge hook relinks all three agents and leans entirely on this guard,
# so a marker a clone carries for free would connect an agent nobody chose.
test_relink_skips_unconnected_claude() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    fresh_clone_claude_dir "$r"
    relink "$r" claude >/dev/null 2>&1 || return 1
    assert_eq "settings.json" "$(dir_listing "$r/.claude")" "relink wrote nothing into .claude/" || return 1
    assert_no_file "$r/.git/hooks/post-merge" "a skipped relink installs no hooks"
}

test_relink_skips_unconnected_file_marker_agents() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    relink "$r" codex >/dev/null 2>&1 || return 1
    relink "$r" openclaw >/dev/null 2>&1 || return 1
    assert_no_file "$r/AGENTS.override.md" "codex surface absent without a marker" || return 1
    assert_no_file "$r/.agents/skills" "codex skills unlinked without a marker" || return 1
    assert_eq "" "$(dir_listing "$TEST_DIR/codex")" "nothing written to CODEX_HOME" || return 1
    assert_eq "" "$(dir_listing "$TEST_DIR/ocw")" "nothing written to OPENCLAW_WORKSPACE"
}

# The other half: once connected, a relink must still refresh the surface.
test_relink_refreshes_connected_claude() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    fresh_clone_claude_dir "$r"
    connect_flags "$r" claude >/dev/null 2>&1 || return 1
    assert_file "$r/.claude/CLAUDE.md" "connect writes the marker" || return 1
    rm -f "$r/.claude/connected-scopes.md"
    relink "$r" claude >/dev/null 2>&1 || return 1
    assert_file "$r/.claude/connected-scopes.md" "relink regenerated the surface" || return 1
    assert_file "$r/.git/hooks/post-merge" "relink refreshed the hooks"
}

# A config with a typo is not a missing one: no run may rewire the machine as a guest over
# it, and what is said must reach stdout, all that the post-merge hook lets through.
test_unreadable_config_changes_nothing() {
    local r before out bad; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    connect_flags "$r" claude >/dev/null 2>&1 || return 1
    before="$(claude_manifest "$r")"
    assert_contains "$before" "people/alice" "connected to start with" || return 1
    for bad in '{"connected_scopes":["people/alice/hosts/h1"],}' '["people/alice/hosts/h1"]' '{"connected_scopes":"people/alice"}' ''; do
        printf '%s' "$bad" > "$r/.exobrain.json"
        out="$(relink "$r" claude 2>/dev/null)" && { echo "relinked over: $bad"; return 1; }
        assert_contains "$out" "cannot be read, so nothing was changed" "$bad" || return 1
        assert_eq "$before" "$(claude_manifest "$r")" "the scopes stay connected: $bad" || return 1
        out="$(connect_flags "$r" claude --guest 2>&1)" && { echo "connected over: $bad"; return 1; }
        assert_eq "$bad" "$(cat "$r/.exobrain.json")" "the file is left as it is" || return 1
    done
    out="$( (cd "$r" && bash scripts/exobrain-healthcheck.sh claude) 2>&1 )"
    assert_contains "$out" ".exobrain.json cannot be read" "the session start says so"
}

# relink_all <repo> [flag...] — `--relink` with no agent, HOME-isolated like connect_flags.
relink_all() {
    local repo="$1"; shift
    mkdir -p "$TEST_DIR/home" "$TEST_DIR/codex" "$TEST_DIR/ocw"; fake_openclaw
    (cd "$repo" && env "HOME=$TEST_DIR/home" "CODEX_HOME=$TEST_DIR/codex" \
        "OPENCLAW_WORKSPACE=$TEST_DIR/ocw" "OPENCLAW_BIN=$TEST_DIR/bin/openclaw" bash scripts/connect-agent.sh --relink "$@")
}

# With no agent named, --relink refreshes every connected agent and leaves the rest alone.
test_relink_all_connected_agents() {
    local r out; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    fresh_clone_claude_dir "$r"
    connect_flags "$r" claude >/dev/null 2>&1 || return 1
    connect_flags "$r" codex >/dev/null 2>&1 || return 1
    add_domain "$r" health "Conditions, meds, providers, and insurance."
    out="$(relink_all "$r" 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$(claude_knowledge "$r")" "health" "claude surface refreshed" || return 1
    assert_contains "$(cat "$r/AGENTS.override.md")" "health" "codex surface refreshed" || return 1
    assert_contains "$out" "── claude" "claude relinked" || return 1
    assert_contains "$out" "── codex" "codex relinked" || return 1
    assert_not_contains "$out" "── openclaw" "unconnected openclaw skipped" || return 1
    assert_eq "" "$(dir_listing "$TEST_DIR/ocw")" "nothing written to OPENCLAW_WORKSPACE"
}

test_relink_all_nothing_connected() {
    local r out; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    fresh_clone_claude_dir "$r"
    out="$(relink_all "$r" 2>&1)" || { echo "exit non-zero: $out"; return 1; }
    assert_contains "$out" "No agent is connected" || return 1
    assert_eq "settings.json" "$(dir_listing "$r/.claude")" "nothing written into .claude/" || return 1
    assert_no_file "$r/.git/hooks/post-merge" "no hooks installed"
}

test_relink_all_refuses_other_flags() {
    local r out; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    out="$(relink_all "$r" --configure 2>&1)"; local rc=$?
    assert_eq "2" "$rc" "usage error" || return 1
    assert_contains "$out" "takes no other flags"
}

# ---------------------------------------------------------------------------
# Tests — git hooks
# ---------------------------------------------------------------------------

# The hooks are the only thing keeping a checkout's surface fresh after a pull, and
# install_hook locates them through git's --git-common-dir, which answers relative
# to the repo. Resolved against the caller's cwd instead, the hooks land wherever
# the human was standing and the repo silently gets none.
test_hooks_install_into_repo_from_other_cwd() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    mkdir -p "$TEST_DIR/elsewhere" "$TEST_DIR/home"
    (cd "$TEST_DIR/elsewhere" && env "HOME=$TEST_DIR/home" \
        bash "$r/scripts/connect-agent.sh" claude --handle alice --host h1) >/dev/null 2>&1 || return 1
    assert_file "$r/.git/hooks/post-merge" "hooks installed in the repo" || return 1
    assert_no_file "$TEST_DIR/elsewhere/.git" "nothing created in the caller's cwd"
}

# With core.hooksPath set, git never looks in .git/hooks: connect says so, writes nothing
# into the other directory, and the command it prints makes the hooks run.
test_connect_names_a_hooks_path_that_hides_the_hooks() {
    local r out cmd; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1; mkdir -p "$TEST_DIR/shared-hooks"
    out="$(connect_flags "$r" claude 2>&1)" || return 1
    [[ "$out" != *"core.hooksPath"* ]] || { echo "warned with nothing set"; return 1; }
    git -C "$r" config core.hooksPath "$TEST_DIR/shared-hooks"
    out="$(connect_flags "$r" claude 2>&1)" || return 1
    assert_contains "$out" "git runs hooks from $TEST_DIR/shared-hooks (core.hooksPath)" || return 1
    assert_eq "" "$(ls "$TEST_DIR/shared-hooks")" "nothing written there" || return 1
    cmd="$(grep -E '^ +git -C .* config core.hooksPath' <<< "$out")"; eval "$cmd" || return 1
    [[ "$(cd "$r" && git rev-parse --git-path hooks)" -ef "$r/.git/hooks" ]] || { echo "the printed command did not point git at the hooks"; return 1; }
    out="$(connect_flags "$r" claude 2>&1)"
    [[ "$out" != *"core.hooksPath"* ]] || { echo "still warns after the fix"; return 1; }
}

test_connect_keeps_a_hook_it_did_not_write() {
    local r out; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1; mkdir -p "$r/.git/hooks"
    printf '#!/bin/sh\necho mine\n' > "$r/.git/hooks/pre-push"
    out="$(connect_flags "$r" claude 2>&1)" || return 1
    assert_contains "$out" "kept as pre-push.before-exobrain" || return 1
    assert_contains "$(cat "$r/.git/hooks/pre-push.before-exobrain")" "echo mine" || return 1
    out="$(connect_flags "$r" claude 2>&1)" || return 1
    [[ "$out" != *"before-exobrain"* ]] || { echo "a second connect says it again"; return 1; }
    assert_contains "$(cat "$r/.git/hooks/pre-push.before-exobrain")" "echo mine" "the copy survives"
}

# Whatever the committing agent was told to append, a connected checkout's history
# stays agent-neutral: the commit-msg hook strips the attribution as the commit is made.
test_commit_msg_hook_strips_agent_attribution() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    fresh_clone_claude_dir "$r"
    connect_flags "$r" claude >/dev/null 2>&1 || return 1
    assert_file "$r/.git/hooks/commit-msg" "commit-msg hook installed" || return 1
    git -C "$r" -c user.email=t@example.com -c user.name=t -c commit.gpgsign=false \
        commit -q --allow-empty -m $'Change x\n\nCo-Authored-By: Claude Opus 5 <noreply@anthropic.com>' 2>/dev/null || return 1
    local msg; msg="$(git -C "$r" log -1 --format=%B)"
    assert_contains "$msg" "Change x" "message kept" || return 1
    assert_not_contains "$msg" "Co-Authored-By" "trailer stripped"
}

# The relink hooks run only in the main checkout: from a linked worktree a relink
# would point the shared agent surfaces at a directory removed when it is.
test_relink_hooks_skip_a_linked_worktree() {
    local r wt h; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    fresh_clone_claude_dir "$r"
    connect_flags "$r" claude >/dev/null 2>&1 || return 1
    git -C "$r" add -A
    git -C "$r" -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -q -m fixture || return 1
    wt="$TEST_DIR/wt"; git -C "$r" worktree add -q -b feature "$wt" 2>/dev/null || { echo "no worktree"; return 1; }
    assert_file "$wt/scripts/connect-agent.sh" "the worktree carries the connector" || return 1
    for d in "$r" "$wt"; do
        printf '#!/usr/bin/env bash\necho ran >> "%s/relinked"\n' "$d" > "$d/scripts/connect-agent.sh"
        chmod +x "$d/scripts/connect-agent.sh"
    done
    for h in post-merge post-rewrite; do
        (cd "$wt" && "$r/.git/hooks/$h" rebase) || { echo "$h failed in the worktree"; return 1; }
        assert_no_file "$wt/relinked" "$h relinked from a linked worktree" || return 1
        (cd "$r" && "$r/.git/hooks/$h" rebase) || { echo "$h failed in the main checkout"; return 1; }
        assert_file "$r/relinked" "$h relinks the main checkout" || return 1
        rm -f "$r/relinked"
    done
}

# push_fixture — a connected checkout with its hooks, a stub validator that records
# each run and exits $FAKE_VALIDATE_EXIT, and a bare origin whose default branch it
# tracks. Prints the checkout's path.
push_fixture() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    fresh_clone_claude_dir "$r"
    connect_flags "$r" claude >/dev/null 2>&1 || return 1
    printf '#!/usr/bin/env bash\necho validate >> "%s/validated"\nexit "${FAKE_VALIDATE_EXIT:-0}"\n' "$TEST_DIR" > "$r/scripts/validate-exobrain.sh"
    chmod +x "$r/scripts/validate-exobrain.sh"
    mkdir -p "$r/knowledge/notes"; printf -- '---\nname: notes\nsummary: Notes.\n---\n' > "$r/knowledge/notes/README.md"
    printf '.exobrain.json\n.claude/\n' > "$r/.gitignore"
    git -C "$r" checkout -q -b main 2>/dev/null || git -C "$r" checkout -q main
    git -C "$r" add -A
    git -C "$r" -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -q -m fixture || return 1
    git clone -q --bare "$r" "$TEST_DIR/origin.git"
    git -C "$r" remote add origin "$TEST_DIR/origin.git"
    git -C "$r" fetch -q origin && git -C "$r" remote set-head origin main >/dev/null || return 1
    echo "$r"
}

# branch_with <repo> <branch> <file> — a branch off main committing one new line to <file>.
branch_with() {
    git -C "$1" checkout -q -b "$2" main
    mkdir -p "$(dirname "$1/$3")"; echo "change" >> "$1/$3"
    git -C "$1" add -A
    git -C "$1" -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -q -m "Change $3"
}

# A push of what the verification gate judges goes through land.sh, whose pushes
# carry the mark; the refusal names how to land it, and the validator still runs on
# a push the guard lets through.
test_pre_push_refuses_a_gated_change_pushed_by_hand() {
    local r out rc; r="$(push_fixture)" || return 1
    branch_with "$r" spec AGENTS.md
    out="$(git -C "$r" push -q origin spec 2>&1)"; rc=$?
    assert_eq 1 "$((rc != 0))" "the push was refused" || return 1
    assert_contains "$out" "Push refused" || return 1
    assert_contains "$out" "  - AGENTS.md" "names the gated path" || return 1
    assert_contains "$out" "scripts/land.sh" "names how to land it" || return 1
    git -C "$TEST_DIR/origin.git" rev-parse --verify --quiet refs/heads/spec >/dev/null && { echo "the branch reached origin"; return 1; }
    assert_no_file "$TEST_DIR/validated" "a refused push stops before the validator" || return 1
    for f in scripts/tool.sh skills/x/SKILL.md tools/t.md knowledge/notes/README.md people/alice/skills.json; do
        branch_with "$r" "b-${f//\//-}" "$f"
        git -C "$r" push -q origin "b-${f//\//-}" >/dev/null 2>&1 && { echo "a push of $f went through"; return 1; }
    done
    git -C "$r" checkout -q spec
    EXOBRAIN_LAND=land git -C "$r" push -q origin spec >/dev/null 2>&1 || { echo "the land's push was refused"; return 1; }
    assert_file "$TEST_DIR/validated" "the validator ran on the land's push" || return 1
    # COMPAT 0001 (remove after 2027-03-13) — the mark's old value passes too.
    branch_with "$r" spec-old-mark AGENTS.md
    EXOBRAIN_LAND=persist git -C "$r" push -q origin spec-old-mark >/dev/null 2>&1 || { echo "a push under the old mark was refused"; return 1; }
}

# Anything else pushes as before: the guard is silent, and the validator still runs
# and still blocks on a violation.
test_pre_push_lets_other_changes_through_to_the_validator() {
    local r; r="$(push_fixture)" || return 1
    branch_with "$r" note knowledge/notes/fact.md
    git -C "$r" push -q origin note >/dev/null 2>&1 || { echo "a plain change was refused"; return 1; }
    assert_eq 1 "$(grep -c validate "$TEST_DIR/validated")" "the validator ran" || return 1
    branch_with "$r" note2 knowledge/notes/other.md
    FAKE_VALIDATE_EXIT=1 git -C "$r" push -q origin note2 >/dev/null 2>&1 && { echo "a validator violation did not block"; return 1; }
    git -C "$r" push -q origin --delete note >/dev/null 2>&1 || { echo "a branch deletion was refused"; return 1; }
    return 0
}

# The validator reads a working tree, so each pushed branch is checked where it is checked
# out, never in the checkout the push was typed in.
test_pre_push_validates_the_branch_that_is_pushed() {
    local r out; r="$(push_fixture)" || return 1
    # The stub refuses a checkout that holds the file `bad`.
    printf '#!/usr/bin/env bash\npwd -P >> "%s/validated"\n[[ ! -e knowledge/notes/bad.md ]]\n' "$TEST_DIR" > "$r/scripts/validate-exobrain.sh"
    git -C "$r" -c user.email=t@t -c user.name=t -c core.hooksPath=/dev/null commit -qam stub && git -C "$r" -c core.hooksPath=/dev/null push -q origin main || return 1
    branch_with "$r" bad knowledge/notes/bad.md
    git -C "$r" checkout -q main
    out="$(git -C "$r" push -q origin bad 2>&1)" && { echo "a branch checked out nowhere was pushed"; return 1; }
    assert_contains "$out" "bad is checked out nowhere" || return 1
    git -C "$r" worktree add -q "$TEST_DIR/wt" bad
    rm -f "$TEST_DIR/validated"
    out="$(git -C "$r" push -q origin bad 2>&1)" && { echo "a bad branch was pushed from main"; return 1; }
    assert_eq "$(cd "$TEST_DIR/wt" && pwd -P)" "$(cat "$TEST_DIR/validated")" "validated in its own worktree" || return 1
    # From the bad worktree, a sound branch is judged by its own checkout too.
    branch_with "$r" good knowledge/notes/good.md
    git -C "$TEST_DIR/wt" push -q origin good >/dev/null 2>&1 || { echo "a sound branch was refused"; return 1; }
    # A tag on published history passes; one on an unpublished commit nobody stands at does not.
    git -C "$r" tag old main && git -C "$r" push -q origin old >/dev/null 2>&1 || { echo "a tag on main was refused"; return 1; }
    git -C "$r" worktree remove --force "$TEST_DIR/wt"; git -C "$r" tag new bad
    git -C "$r" push -q origin new >/dev/null 2>&1 && { echo "a tag on an unread commit was pushed"; return 1; }
    return 0
}

# The land gate's reading of "the same text": whitespace and link targets aside,
# a word changed, added, or dropped — link text included — is a different text.
test_rule_text_hash_ignores_only_whitespace_and_link_targets() {
    local a="$TEST_DIR/a.md" h
    printf '# Rule\n\nKeep it [tight](a.md) and\nshort.\n\n[ref]: https://one.example\n' > "$a"
    h="$(rule_text_hash "$a")"
    assert_eq "$h" "$(printf '# Rule\nKeep   it [tight](b/c.md) and short.\n[ref]: https://two.example\n' | rule_text_hash)" "reflow and repointed links" || return 1
    [[ "$h" != "$(printf '# Rule\n\nKeep it [tight](a.md) and\nbrief.\n\n[ref]: https://one.example\n' | rule_text_hash)" ]] || { echo "a changed word hashed the same"; return 1; }
    [[ "$h" != "$(printf '# Rule\n\nKeep it [short](a.md) and\nshort.\n\n[ref]: https://one.example\n' | rule_text_hash)" ]] || { echo "changed link text hashed the same"; return 1; }
    [[ "$h" != "$(printf '# Rule\n\nKeepit [tight](a.md) and\nshort.\n\n[ref]: https://one.example\n' | rule_text_hash)" ]] || { echo "two words merged hashed the same"; return 1; }
    assert_eq "$(printf '' | rule_text_hash)" "$(rule_text_hash "$TEST_DIR/absent.md")" "an absent file hashes as an empty one"
}

# Every tier any scope gives a skill: its declaration at home, and overrides naming
# that home — never a same-named skill declared elsewhere.
test_skill_tiers_reads_every_scope() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global k optional force
    printf '{"skills":[{"name":"k","from":"global","tier":"always"},{"name":"other","from":"global","tier":"always"}]}\n' > "$r/people/alice/skills.json"
    assert_eq $'optional\nalways' "$(skill_tiers "$r" skills/k/SKILL.md | sort -r)" || return 1
    printf '{"skills":[{"name":"k","owner":"alice","tier":"always"}]}\n' > "$r/people/alice/skills.json"
    assert_eq optional "$(skill_tiers "$r" skills/k/SKILL.md)" "a same-named skill at another home is not this one" || return 1
    assert_eq always "$(skill_tiers "$r" people/alice/skills/k/SKILL.md)"
}

# ---------------------------------------------------------------------------
# Tests — validator
# ---------------------------------------------------------------------------

# The portability gate. A published rule did not keep bash-4 constructs out of the
# framework, so the constructs themselves are checked — while the prose that
# discusses them stays writable.
test_validate_flags_bash4_constructs() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$r/scripts/"
    printf '#!/usr/bin/env bash\ndeclare -A m=()\n# a comment naming mapfile and declare -A\n' \
        > "$r/scripts/probe.sh"
    local o; o="$(cd "$r" && bash scripts/validate-exobrain.sh 2>&1)"
    assert_contains "$o" "bash 4 construct in scripts/probe.sh:2" "flagged with its line" || return 1
    assert_not_contains "$o" "scripts/probe.sh:3" "a comment mentioning one is not flagged"
}

# The companion gate. Names are collected repo-wide, so the array assigned empty
# in one file is still caught where another expands it — the shape that let the
# behavioral harness die before the agent started.
test_validate_flags_unguarded_array_expansion() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$r/scripts/"
    printf '#!/usr/bin/env bash\nSINK=()\n' > "$r/scripts/lib.sh"
    printf '#!/usr/bin/env bash\nfoo "${SINK[@]}"\n# prose naming "${SINK[@]}"\n' > "$r/scripts/probe.sh"
    local o; o="$(cd "$r" && bash scripts/validate-exobrain.sh 2>&1)"
    assert_contains "$o" "unguarded array expansion in scripts/probe.sh:2" "flagged across files" || return 1
    assert_not_contains "$o" "scripts/probe.sh:3" "a comment mentioning one is not flagged"
}

test_validate_guarded_array_expansion_passes() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$r/scripts/"
    printf '#!/usr/bin/env bash\nSINK=()\nfoo ${SINK[@]+"${SINK[@]}"}\n' > "$r/scripts/probe.sh"
    local o; o="$(cd "$r" && bash scripts/validate-exobrain.sh 2>&1)"
    assert_not_contains "$o" "unguarded array expansion" "the guarded form is not flagged as its own substring"
}

test_validate_ignores_never_empty_array() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$r/scripts/"
    printf '#!/usr/bin/env bash\nfixed=(one two)\nrun "${fixed[@]}"\n' > "$r/scripts/probe.sh"
    local o; o="$(cd "$r" && bash scripts/validate-exobrain.sh 2>&1)"
    assert_not_contains "$o" "unguarded array expansion" "a never-empty array is not flagged"
}

test_validate_bash4_optout_honored() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    cp "$SCRIPTS_DIR/validate-exobrain.sh" "$SCRIPTS_DIR/changed-paths.sh" "$r/scripts/"
    printf '#!/usr/bin/env bash\n# exobrain-allow-bash4 — deliberately bash 4 only\nmapfile -t a < <(echo hi)\n' \
        > "$r/scripts/probe.sh"
    local o; o="$(cd "$r" && bash scripts/validate-exobrain.sh 2>&1)"
    assert_not_contains "$o" "bash 4 construct" "an opted-out script is skipped"
}

test_validate_clean() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global ok optional force
    (cd "$r" && bash scripts/skills-validate.sh >/dev/null 2>&1)
    assert_eq "0" "$?" "valid registry passes validation"
}

test_validate_dangling_override() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    override_skill "$r" people/alice ghost global always   # no 'ghost' declaration anywhere
    local o; o="$(cd "$r" && bash scripts/skills-validate.sh 2>&1)" && { echo "expected non-zero exit"; return 1; }
    assert_contains "$o" "DANGLING OVERRIDE" "dangling override flagged"
}

# ---------------------------------------------------------------------------
# Tests — external fetcher (arg plumbing + plan resolution; no network)
# ---------------------------------------------------------------------------

test_fetcher_accepts_leaves_no_external() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    local o; o="$(cd "$r" && bash scripts/fetch-external-skills.sh "$TEST_DIR/sk" --agent claude --leaves people/alice/hosts/h1 2>&1)"
    assert_eq "0" "$?" "fetcher exits 0 with --leaves and no external skills" || return 1
    assert_contains "$o" "no external skills" "fetcher reports empty plan"
}

test_external_resolve_plan() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    # external declaration at global (forced) + a person override turning it off
    jq '.skills += [{name:"ext",owner:"acme",tier:"optional","force":true,source:{repo:"https://example.com/r",path:"p",ref:"main"}}]' \
        "$r/skills.json" > "$r/skills.json.t" && mv "$r/skills.json.t" "$r/skills.json"
    local plan; plan="$(skills_resolve_external_json "$r" "" people/alice/hosts/h1)"
    assert_eq "optional" "$(jq -r '.[0].tier' <<< "$plan")" "forced external declaration resolves on" || return 1
    override_skill "$r" people/alice ext external off
    # external overrides carry owner; patch it in (override_skill omits owner)
    jq '(.skills[] | select(.name=="ext" and .from=="external")) |= (. + {owner:"acme"})' \
        "$r/people/alice/skills.json" > "$r/people/alice/skills.json.t" && mv "$r/people/alice/skills.json.t" "$r/people/alice/skills.json"
    plan="$(skills_resolve_external_json "$r" "" people/alice/hosts/h1)"
    assert_eq "off" "$(jq -r '.[0].tier' <<< "$plan")" "external override off wins"
}

# A local git repo stands in for the skill's remote.
make_skill_source() {
    local src="$TEST_DIR/skill-src-$RANDOM"
    git init -q -b main "$src"; mkdir -p "$src/skills/ext"
    echo "v1" > "$src/skills/ext/SKILL.md"
    git -C "$src" add -A; git -C "$src" -c user.email=t@t -c user.name=t commit -qm v1
    git -C "$src" tag v1
    echo "$src"
}

declare_external() {   # <repo> <src> <ref>
    jq --arg u "file://$2" --arg ref "$3" \
        '.skills += [{name:"ext",owner:"acme",tier:"optional","force":true,source:{repo:$u,path:"skills/ext",ref:$ref}}]' \
        "$1/skills.json" > "$1/skills.json.t" && mv "$1/skills.json.t" "$1/skills.json"
}

test_fetcher_branch_ref_follows_branch() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    local src; src="$(make_skill_source)"; declare_external "$r" "$src" main
    local fetch=(bash scripts/fetch-external-skills.sh "$TEST_DIR/sk" --agent claude --leaves people/alice/hosts/h1)
    local skill="$TEST_DIR/skills-optional/ext.acme/SKILL.md"
    (cd "$r" && "${fetch[@]}" >/dev/null 2>&1)
    assert_eq "v1" "$(cat "$skill")" "branch ref installs" || return 1
    local o; o="$(cd "$r" && "${fetch[@]}" 2>&1)"
    assert_contains "$o" "already at main" "unchanged branch is not re-fetched" || return 1
    echo "v2" > "$src/skills/ext/SKILL.md"
    git -C "$src" -c user.email=t@t -c user.name=t commit -qam v2
    (cd "$r" && "${fetch[@]}" >/dev/null 2>&1)
    assert_eq "v2" "$(cat "$skill")" "moved branch is re-fetched"
}

test_an_external_skill_goes_with_its_last_declaration() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1
    local src; src="$(make_skill_source)"; cp "$r/skills.json" "$TEST_DIR/before.json"; declare_external "$r" "$src" v1
    connect_flags "$r" claude >/dev/null 2>&1 || return 1
    assert_eq 1 "$(find "$r/.claude" "$TEST_DIR/home" -name .source-ref | wc -l | tr -d ' ')" "installed" || return 1
    cp "$TEST_DIR/before.json" "$r/skills.json"
    relink "$r" claude >/dev/null 2>&1 || return 1
    assert_eq "" "$(find "$r/.claude" "$TEST_DIR/home" -name .source-ref)" "removed with its declaration"
}

test_fetcher_tag_ref_stays_pinned() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    local src; src="$(make_skill_source)"; declare_external "$r" "$src" v1
    local fetch=(bash scripts/fetch-external-skills.sh "$TEST_DIR/sk" --agent claude --leaves people/alice/hosts/h1)
    (cd "$r" && "${fetch[@]}" >/dev/null 2>&1)
    echo "v2" > "$src/skills/ext/SKILL.md"
    git -C "$src" -c user.email=t@t -c user.name=t commit -qam v2
    local o; o="$(cd "$r" && "${fetch[@]}" 2>&1)"
    assert_contains "$o" "already at v1" "tag ref is not re-fetched" || return 1
    assert_eq "v1" "$(cat "$TEST_DIR/skills-optional/ext.acme/SKILL.md")" "tag ref keeps its content"
}

# ---------------------------------------------------------------------------
# Tests — flag-driven (non-interactive) identity resolution
# ---------------------------------------------------------------------------

test_flags_connect_existing_host() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    wire_sandbox_flags "$r" claude --handle alice --host h1 >/dev/null 2>&1 || return 1
    assert_eq "alice" "$(jq -r '.person' "$r/.exobrain.json")" "person stored from --handle" || return 1
    assert_eq "true" "$(jq '(.connected_scopes // []) | index("people/alice/hosts/h1") != null' "$r/.exobrain.json")" "existing host leaf connected"
}

test_flags_person_only_when_host_missing() {
    local r; r="$(setup_fake_exobrain)"
    mkdir -p "$r/people/carol"; printf '# person scope\n' > "$r/people/carol/AGENTS.md"
    wire_sandbox_flags "$r" claude --handle carol --host h9 >/dev/null 2>&1 || return 1
    assert_eq "true" "$(jq '(.connected_scopes // []) | index("people/carol") != null' "$r/.exobrain.json")" "falls back to the person scope" || return 1
    assert_no_file "$r/people/carol/hosts/h9/AGENTS.md" "missing host dir not scaffolded"
}

test_flags_no_scaffold_unknown_handle() {
    local r; r="$(setup_fake_exobrain)"
    wire_sandbox_flags "$r" claude --handle bob --host h9 >/dev/null 2>&1 || return 1
    assert_eq "[]" "$(jq -c '.connected_scopes' "$r/.exobrain.json")" "unknown handle connects nothing" || return 1
    assert_eq "null" "$(jq -r '.person // "null"' "$r/.exobrain.json")" "no person stored without a scope" || return 1
    assert_no_file "$r/people/bob/AGENTS.md" "flags never scaffold"
}

test_flags_guest() {
    local r; r="$(setup_fake_exobrain)"
    wire_sandbox_flags "$r" claude --guest >/dev/null 2>&1 || return 1
    assert_eq "[]" "$(jq -c '.connected_scopes' "$r/.exobrain.json")" "guest connects nothing" || return 1
    assert_eq "null" "$(jq -r '.person // "null"' "$r/.exobrain.json")" "guest stores no person"
}

test_flags_extra_scope() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    mkdir -p "$r/lab"; printf '# lab scope\n' > "$r/lab/AGENTS.md"
    wire_sandbox_flags "$r" claude --handle alice --host h1 --scope lab >/dev/null 2>&1 || return 1
    assert_eq "true" "$(jq '(.connected_scopes // []) | index("lab") != null' "$r/.exobrain.json")" "standalone --scope connected"
}

test_flags_name_match_nested() {
    local r; r="$(setup_fake_exobrain)"; add_group "$r" acme; add_person "$r" groups/acme/people/alice
    wire_sandbox_flags "$r" claude --handle alice --host h1 >/dev/null 2>&1 || return 1
    assert_eq "true" "$(jq '(.connected_scopes // []) | index("groups/acme/people/alice/hosts/h1") != null' "$r/.exobrain.json")" "name-match found the nested person/host" || return 1
    assert_no_file "$r/people/alice/AGENTS.md" "did not scaffold a duplicate top-level person"
}

# ---------------------------------------------------------------------------
# Tests — the canonical seed's own seed/ scope auto-joins the chain
# ---------------------------------------------------------------------------

test_seed_scope_auto_joins_chain() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    mkdir -p "$r/seed"; printf '# seed scope\n' > "$r/seed/AGENTS.md"
    local chain; chain="$(build_scope_chain "$r" people/alice/hosts/h1 | tr '\n' ' ')"
    assert_eq "global seed people/alice people/alice/hosts/h1 " "$chain" "seed/ auto-joins the chain at depth 1"
}

test_no_seed_scope_without_seed_dir() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice   # no seed/
    local chain; chain="$(build_scope_chain "$r" people/alice/hosts/h1 | tr '\n' ' ')"
    assert_not_contains "$chain" "seed" "no seed scope when seed/AGENTS.md is absent (wired instance)"
}

test_local_scope_auto_joins_chain() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    local chain; chain="$(build_scope_chain "$r" people/alice/hosts/h1 | tr '\n' ' ')"
    assert_not_contains "$chain" "local" "no local scope without local/AGENTS.md" || return 1
    mkdir -p "$r/local"; printf '# local scope\n' > "$r/local/AGENTS.md"
    chain="$(build_scope_chain "$r" people/alice/hosts/h1 | tr '\n' ' ')"
    assert_eq "global local people/alice people/alice/hosts/h1 " "$chain" "local/ auto-joins the chain at depth 1" || return 1
    chain="$(build_scope_chain "$r" | tr '\n' ' ')"
    assert_eq "global local " "$chain" "even with nothing connected"
}

test_seed_scope_in_manifest() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    mkdir -p "$r/seed"; printf '# seed scope\n' > "$r/seed/AGENTS.md"
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    assert_contains "$(claude_manifest "$r")" "@../seed/AGENTS.md" "seed scope wired into the Claude manifest"
}


# ---------------------------------------------------------------------------
# Tests — OpenClaw runtime config
# ---------------------------------------------------------------------------

# A real openclaw connect reconciles openclaw.json: every linked skill's real
# parent dir joins the trusted symlink roots, skill_workshop joins tools.deny,
# Workshop autonomy is off — and what the human already had there stays.
test_openclaw_runtime_config_reconciled() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global g-skill always force
    declare_skill "$r" people/alice a-skill always force
    write_config "$r" people/alice/hosts/h1 openclaw
    fake_openclaw
    echo '{"skills":{"load":{"allowSymlinkTargets":["/kept/root"]}},"tools":{"deny":["browser"]},"agents":{"defaults":{"bootstrapTotalMaxChars":200000,"skills":["weather"]}},"plugins":{"entries":{"openai":{"enabled":true}}}}' > "$TEST_DIR/oc-config.json"
    connect_flags "$r" openclaw >/dev/null 2>&1 || return 1
    local real; real="$(cd "$r" && pwd -P)"
    assert_eq "$(jq -nc --arg a "$real/skills" --arg b "$real/people/alice/skills" '[$a, $b, "/kept/root"] | sort')" \
              "$(oc_config '.skills.load.allowSymlinkTargets | sort')" "linked roots unioned with the kept one" || return 1
    assert_eq '["browser","skill_workshop"]' "$(oc_config '.tools.deny | sort')" "skill_workshop denied beside the kept entry" || return 1
    assert_eq '"off"' "$(oc_config '.plugins.entries["skill-workshop"].config.autonomous.mode')" "Workshop autonomy off even when the plugin entry was absent" || return 1
    assert_not_contains "$(grep '^config set ' "$TEST_DIR/oc-calls.txt")" 'skills.workshop' "the obsolete Workshop path is never written" || return 1
    assert_eq '80000' "$(oc_config '.agents.defaults.bootstrapMaxChars')" "per-file bootstrap budget raised to its floor" || return 1
    assert_eq '200000' "$(oc_config '.agents.defaults.bootstrapTotalMaxChars')" "a larger human-set total budget stays" || return 1
    # The thin-runtime keys: runtime-written memory off, only the linked skills (plus
    # what the human listed) in the prompt, the OpenAI plugin's tone layer off.
    assert_eq 'false' "$(oc_config '.plugins.entries["memory-core"].config.dreaming.enabled')" "dreaming off" || return 1
    assert_eq 'false' "$(oc_config '.agents.defaults.compaction.memoryFlush.enabled')" "pre-compaction memory flush off" || return 1
    assert_eq '["a-skill","g-skill","weather"]' "$(oc_config '.agents.defaults.skills')" "linked skill names unioned with the human's list" || return 1
    assert_eq '"off"' "$(oc_config '.plugins.entries.openai.config.personality')" "OpenAI tone layer off"
}

# This checkout's scripts/ directories lead OpenClaw's PATH, the root's first; another
# checkout's go, a person's own entry stays, and a current list is not written again.
test_openclaw_path_prepend() {
    local r real n; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    mkdir -p "$r/people/alice/scripts" "$TEST_DIR/other/scripts"; touch "$TEST_DIR/other/scripts/connect-agent.sh"
    write_config "$r" people/alice/hosts/h1 openclaw
    fake_openclaw
    jq -nc --arg o "$TEST_DIR/other/scripts" '{tools:{exec:{pathPrepend:[$o,"~/bin"]}}}' > "$TEST_DIR/oc-config.json"
    connect_flags "$r" openclaw >/dev/null 2>&1 || return 1
    real="$(cd "$r" && pwd)"
    assert_eq "$(jq -nc --arg r "$real" '[$r + "/scripts", $r + "/people/alice/scripts", "~/bin"]')" \
              "$(oc_config '.tools.exec.pathPrepend')" "own scripts/ first, the person's entry kept" || return 1
    n="$(oc_set_calls)"
    relink "$r" openclaw >/dev/null 2>&1 || return 1
    assert_eq "$n" "$(oc_set_calls)" "a current list is not written again"
}

# Without an OpenAI plugin entry no personality key is written, and without a human
# skills list the allowlist is exactly the linked skills' frontmatter names.
test_openclaw_thin_keys_only_where_they_apply() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" people/alice a-skill always force
    write_config "$r" people/alice/hosts/h1 openclaw
    connect_flags "$r" openclaw >/dev/null 2>&1 || return 1
    assert_eq 'null' "$(oc_config '.plugins.entries.openai')" "no OpenAI entry created" || return 1
    assert_eq '["a-skill"]' "$(oc_config '.agents.defaults.skills')" "allowlist is the linked skill" || return 1
    assert_eq 'false' "$(oc_config '.plugins.entries["memory-core"].config.dreaming.enabled')" "dreaming written false even when unset"
}

# A model routed through the Claude CLI runtime runs inside Claude Code; its user
# settings get auto-memory off, other settings untouched. No routing, no write.
test_openclaw_claude_auto_memory_off_for_cli_runtime() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    fake_openclaw
    echo '{"agents":{"defaults":{"models":{"anthropic/claude-x":{"agentRuntime":{"id":"claude-cli"}}}}}}' > "$TEST_DIR/oc-config.json"
    mkdir -p "$TEST_DIR/home/.claude"; echo '{"model":"opus","theme":"dark"}' > "$TEST_DIR/home/.claude/settings.json"
    local out; out="$(connect_flags "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_eq 'false' "$(jq -c '.autoMemoryEnabled' "$TEST_DIR/home/.claude/settings.json")" "auto-memory off" || return 1
    assert_eq '"opus"' "$(jq -c '.model' "$TEST_DIR/home/.claude/settings.json")" "other settings kept" || return 1
    assert_contains "$out" "Claude auto-memory off" || return 1
    # No Claude CLI routing: the settings are not touched.
    echo '{"agents":{"defaults":{}}}' > "$TEST_DIR/oc-config.json"
    echo '{"model":"opus"}' > "$TEST_DIR/home/.claude/settings.json"
    relink "$r" openclaw >/dev/null 2>&1 || return 1
    assert_eq '{"model":"opus"}' "$(jq -c . "$TEST_DIR/home/.claude/settings.json")" "settings untouched without the routing"
}

# Settings with a typo still hold what the person set: connect leaves the file and says so.
test_openclaw_leaves_unreadable_claude_settings() {
    local r out bad f="$TEST_DIR/home/.claude/settings.json"; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    fake_openclaw; mkdir -p "$TEST_DIR/home/.claude"
    for bad in '{"permissions":{"deny":["Bash(rm:*)"]},}' '["x"]'; do
        echo '{"agents":{"defaults":{"models":{"anthropic/claude-x":{"agentRuntime":{"id":"claude-cli"}}}}}}' > "$TEST_DIR/oc-config.json"
        printf '%s' "$bad" > "$f"
        out="$(connect_flags "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
        assert_eq "$bad" "$(cat "$f")" "the file is left as it is" || return 1
        assert_contains "$out" "cannot be read as settings" || return 1
    done
}

test_openclaw_indexes_knowledge_domains() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$r/knowledge/health/_raw"
    fake_openclaw
    echo '{"memory":{"search":{"extraPaths":[{"path":"runbooks","pattern":"**/*.md"}]}}}' > "$TEST_DIR/oc-config.json"
    connect_flags "$r" openclaw >/dev/null 2>&1 || return 1
    assert_eq "4" "$(oc_config '[.memory.search.extraPaths[] | select(.path | endswith("/knowledge"))] | length')" \
              "one entry per directory depth" || return 1
    assert_eq "1" "$(oc_config '[.memory.search.extraPaths[] | select(.path == "runbooks")] | length')" \
              "a human-added extra path survives the union" || return 1
    # Every pattern must reject a path segment starting with "_": _raw holds source
    # captures and _meta open questions, neither of which is current truth.
    assert_eq "0" "$(oc_config '[.memory.search.extraPaths[] | select(.pattern | test("(^|/)\\[!_\\]\\*/") | not) | select(.path | endswith("knowledge"))] | length')" \
              "every knowledge pattern guards its first segment against _"
}

# A repo with no knowledge/ contributes no extra paths at all.
test_openclaw_no_knowledge_no_extra_paths() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    connect_flags "$r" openclaw >/dev/null 2>&1 || return 1
    assert_eq "null" "$(oc_config '.memory.search.extraPaths // "null"' | tr -d '"')" \
              "no extraPaths key written without a knowledge dir"
}

# The union must compare equal on a second run, or every relink rewrites the config.
test_openclaw_knowledge_paths_idempotent() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$r/knowledge/home"
    connect_flags "$r" openclaw >/dev/null 2>&1 || return 1
    assert_eq "1" "$(oc_set_calls)" "first connect wrote once" || return 1
    local out; out="$(relink "$r" openclaw 2>&1)" || return 1
    assert_eq "1" "$(oc_set_calls)" "relink wrote nothing" || return 1
    assert_contains "$out" "already reconciled"
}

# A second run with nothing to change writes nothing.
test_openclaw_runtime_config_idempotent() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" people/alice a-skill always force
    write_config "$r" people/alice/hosts/h1 openclaw
    connect_flags "$r" openclaw >/dev/null 2>&1 || return 1
    assert_eq "1" "$(oc_set_calls)" "first connect wrote once" || return 1
    local out; out="$(relink "$r" openclaw 2>&1)" || return 1
    assert_eq "1" "$(oc_set_calls)" "relink wrote nothing" || return 1
    assert_contains "$out" "already reconciled"
}

# The current values come from one read of the config file, not a CLI call per key:
# one `config file`, no `config get`, and the same result.
test_openclaw_runtime_config_reads_the_file_once() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" people/alice a-skill always force
    write_config "$r" people/alice/hosts/h1 openclaw
    fake_openclaw
    echo '{"tools":{"deny":["browser"]}}' > "$TEST_DIR/oc-config.json"
    connect_flags "$r" openclaw >/dev/null 2>&1 || return 1
    assert_eq "1" "$(grep -c '^config file' "$TEST_DIR/oc-calls.txt")" "the config file was named once" || return 1
    assert_eq "0" "$(grep -c '^config get' "$TEST_DIR/oc-calls.txt" || true)" "no per-key read" || return 1
    assert_eq '["browser","skill_workshop"]' "$(oc_config '.tools.deny | sort')" "reconciled from the file's values" || return 1
    assert_eq "1" "$(oc_set_calls)" "one write"
}

# A CLI without `config file` (or a config that does not parse) falls back to one
# `config get` per key and reconciles the same.
test_openclaw_runtime_config_falls_back_to_per_key_reads() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" people/alice a-skill always force
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/home" "$TEST_DIR/codex" "$TEST_DIR/ocw"; fake_openclaw
    echo '{"tools":{"deny":["browser"]}}' > "$TEST_DIR/oc-config.json"
    (cd "$r" && env "HOME=$TEST_DIR/home" "CODEX_HOME=$TEST_DIR/codex" "OPENCLAW_WORKSPACE=$TEST_DIR/ocw" \
        "OPENCLAW_BIN=$TEST_DIR/bin/openclaw" FAKE_NO_CONFIG_FILE=1 bash scripts/connect-agent.sh openclaw 2>&1) > "$TEST_DIR/fallback.out" || { cat "$TEST_DIR/fallback.out"; return 1; }
    assert_eq "1" "$(grep -c '^config file' "$TEST_DIR/oc-calls.txt")" "config file was tried" || return 1
    [[ "$(grep -c '^config get' "$TEST_DIR/oc-calls.txt")" -ge 5 ]] || { echo "expected per-key reads, got: $(grep -c '^config get' "$TEST_DIR/oc-calls.txt")"; return 1; }
    assert_eq '["browser","skill_workshop"]' "$(oc_config '.tools.deny | sort')" "reconciled the same" || return 1
    assert_eq "1" "$(oc_set_calls)"
}

# Without the CLI the connect still completes — reported, not fatal.
test_openclaw_runtime_config_degrades_without_cli() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/home" "$TEST_DIR/ocw"
    local out
    out="$(cd "$r" && env "HOME=$TEST_DIR/home" "OPENCLAW_WORKSPACE=$TEST_DIR/ocw" \
        "OPENCLAW_BIN=$TEST_DIR/none/openclaw" bash scripts/connect-agent.sh openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "openclaw CLI not found" || return 1
    assert_file "$r/.openclaw" "connect completed"
}

# A sandbox wiring promises no out-of-dir writes: the runtime config is untouched.
# stub_cron_sync <repo> [exit] — a cron sync in the fake repo that records its argv to
# cron-sync.txt; the real script has its own suite, so these tests cover only when and
# how the connector calls it.
stub_cron_sync() {
    cat > "$1/scripts/openclaw-cron-sync.py" <<EOF
#!/usr/bin/env bash
echo "\$*" >> "$TEST_DIR/cron-sync.txt"
echo "add  exobrain.some-job  (people/alice/crons.json)"
exit ${2:-0}
EOF
    chmod +x "$1/scripts/openclaw-cron-sync.py"
}

# A registry change that arrives with a pull reaches the scheduler through the relink
# the pull hook runs — no separate command.
test_openclaw_connect_syncs_the_chains_crons() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    echo '{"jobs": []}' > "$r/people/alice/crons.json"
    stub_cron_sync "$r"
    local out; out="$(connect_flags "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_contains "$out" "Scheduled jobs:" || return 1
    assert_contains "$out" "✓ add  exobrain.some-job" "the sync's actions are shown" || return 1
    assert_eq "--scopes people/alice,people/alice/hosts/h1" "$(cat "$TEST_DIR/cron-sync.txt")" "called once, with the connected chain" || return 1
    : > "$TEST_DIR/cron-sync.txt"
    connect_flags "$r" openclaw --relink >/dev/null 2>&1 || return 1
    assert_eq 1 "$(wc -l < "$TEST_DIR/cron-sync.txt" | tr -d ' ')" "a relink syncs too"
}

# No registry in the chain: the scheduler is left alone, so a relink that resolved no
# scopes can never empty it.
test_openclaw_connect_without_a_registry_leaves_the_scheduler() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice; add_person "$r" people/bob
    write_config "$r" people/alice/hosts/h1 openclaw
    echo '{"jobs": []}' > "$r/people/bob/crons.json"
    stub_cron_sync "$r"
    local out; out="$(connect_flags "$r" openclaw 2>&1)" || { echo "$out"; return 1; }
    assert_not_contains "$out" "Scheduled jobs:" || return 1
    assert_no_file "$TEST_DIR/cron-sync.txt" "another scope's registry does not trigger a sync"
}

test_cron_sync_only_for_openclaw_and_never_in_a_sandbox() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    echo '{"jobs": []}' > "$r/people/alice/crons.json"
    stub_cron_sync "$r"
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    assert_no_file "$TEST_DIR/cron-sync.txt" "a sandbox wiring never touches the scheduler" || return 1
    connect_flags "$r" claude >/dev/null 2>&1 || return 1
    assert_no_file "$TEST_DIR/cron-sync.txt" "another agent's connect does not sync"
}

test_cron_sync_failure_does_not_fail_the_connect() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    echo '{"jobs": []}' > "$r/people/alice/crons.json"
    stub_cron_sync "$r" 1
    local out; out="$(connect_flags "$r" openclaw 2>&1)" || { echo "connect failed: $out"; return 1; }
    assert_contains "$out" "cron sync failed — connect continues"
}

test_openclaw_runtime_config_skipped_on_wire_sandbox() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" people/alice a-skill always force
    write_config "$r" people/alice/hosts/h1 openclaw
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    assert_no_file "$TEST_DIR/oc-calls.txt" "no openclaw call from a sandbox wiring"
}

test_openclaw_gitignore_block_written() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/ocw"; git -C "$TEST_DIR/ocw" init -q
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    assert_file "$TEST_DIR/ocw/.gitignore" "workspace .gitignore written" || return 1
    local body; body="$(cat "$TEST_DIR/ocw/.gitignore")"
    assert_contains "$body" 'memory/????-??-??-*.md' "session-summary pattern ignored" || return 1
    assert_contains "$body" 'memory/.dreams/' "dreaming corpus ignored" || return 1
    assert_contains "$body" 'memory/dreaming/' "dreaming phase logs ignored" || return 1
    assert_contains "$body" "# BEGIN exobrain" "block fenced with a gitignore comment"
}

test_openclaw_gitignore_idempotent() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/ocw"; git -C "$TEST_DIR/ocw" init -q
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    local n; n="$(grep -c '^# BEGIN exobrain$' "$TEST_DIR/ocw/.gitignore")"
    assert_eq "1" "$(printf '%s' "$n" | tr -d ' ')" "one block after a second run"
}

test_openclaw_gitignore_preserves_human_rules() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/ocw"; git -C "$TEST_DIR/ocw" init -q
    printf 'secrets.env\n' > "$TEST_DIR/ocw/.gitignore"
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    assert_contains "$(cat "$TEST_DIR/ocw/.gitignore")" "secrets.env" "human rule survives the append"
}

test_openclaw_gitignore_skipped_without_git() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    wire_sandbox "$r" openclaw >/dev/null 2>&1 || return 1
    assert_no_file "$TEST_DIR/ocw/.gitignore" "no ignore file for a workspace that is not a repo"
}

test_openclaw_gitignore_reports_tracked_summaries() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 openclaw
    mkdir -p "$TEST_DIR/ocw/memory/.dreams"; git -C "$TEST_DIR/ocw" init -q
    : > "$TEST_DIR/ocw/memory/2026-01-01-1200.md"
    : > "$TEST_DIR/ocw/memory/.dreams/corpus.txt"
    git -C "$TEST_DIR/ocw" add -A >/dev/null 2>&1
    git -C "$TEST_DIR/ocw" -c user.email=t@t -c user.name=t commit -qm seed >/dev/null 2>&1
    local out; out="$(wire_sandbox "$r" openclaw 2>&1)" || return 1
    assert_contains "$out" "still tracked" "an already-committed summary is reported"
}

# ---------------------------------------------------------------------------


# Codex wiring must leave both existing and absent personal configuration alone.
test_codex_preserves_home_links() {
    local r mode; r="$(setup_fake_exobrain)"
    mkdir -p "$TEST_DIR/codex"
    printf 'personal rules\n' > "$TEST_DIR/personal.md"
    ln -s "$TEST_DIR/personal.md" "$TEST_DIR/codex/AGENTS.override.md"
    ln -s "$TEST_DIR/personal.md" "$TEST_DIR/codex/CODEX.personal.md"
    for mode in sandbox connect; do
        if [[ "$mode" == sandbox ]]; then
            wire_sandbox "$r" codex >/dev/null 2>&1 || return 1
        else
            connect_flags "$r" codex --guest >/dev/null 2>&1 || return 1
        fi
        assert_symlink "$TEST_DIR/codex/AGENTS.override.md" "$mode preserves personal override" || return 1
        assert_symlink "$TEST_DIR/codex/CODEX.personal.md" "$mode preserves personal sidecar" || return 1
    done
}

test_codex_does_not_create_home() {
    local r; r="$(setup_fake_exobrain)"
    (cd "$r" && env "HOME=$TEST_DIR/home" CODEX_HOME= \
        bash scripts/connect-agent.sh codex --wire-sandbox --guest) >/dev/null 2>&1 || return 1
    assert_no_file "$TEST_DIR/home/.codex" "default home untouched without an override" || return 1
    (cd "$r" && env "CODEX_HOME=$TEST_DIR/absent-codex-home" \
        bash scripts/connect-agent.sh codex --guest) >/dev/null 2>&1 || return 1
    assert_no_file "$TEST_DIR/absent-codex-home" "normal connect leaves absent home alone"
}

# A Codex connect leaves the .codex/ directory with the generated project config;
# --wire-sandbox writes neither.
test_codex_connect_writes_project_config() {
    local r c; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    mkdir -p "$r/people/alice/scripts"
    write_config "$r" people/alice/hosts/h1 codex
    wire_sandbox "$r" codex >/dev/null 2>&1 || return 1
    assert_no_file "$r/.codex" "--wire-sandbox writes no marker" || return 1
    connect_flags "$r" codex >/dev/null 2>&1 || return 1
    [[ -d "$r/.codex" ]] || { echo ".codex is not a directory"; return 1; }
    c="$(cat "$r/.codex/config.toml" 2>/dev/null)"
    assert_contains "$c" "[shell_environment_policy]" "project config written" || return 1
    assert_contains "$c" "PATH = \"$r/scripts:$r/people/alice/scripts:" "the checkout's scripts/: the root's, then the scope's"
}

# COMPAT 0003 (remove after 2027-01-31) — the zero-byte .codex marker file becomes the .codex/ directory on relink.
test_codex_marker_file_becomes_config_dir() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    write_config "$r" people/alice/hosts/h1 codex
    : > "$r/.codex"
    relink "$r" codex >/dev/null 2>&1 || return 1
    [[ -d "$r/.codex" ]] || { echo ".codex is not a directory"; return 1; }
    assert_contains "$(cat "$r/.codex/config.toml" 2>/dev/null)" "PATH = \"$r/scripts:" "project config written"
}

# A connected fake main checkout plus a real sibling worktree.
make_codex_worktree() {
    local r; r="$(setup_fake_exobrain)"
    declare_skill "$r" global core always force
    write_config "$r" "" codex
    wire_sandbox "$r" codex >/dev/null 2>&1 || return 1
    codex_marker "$r"
    git -C "$r" config core.hooksPath /dev/null
    git -C "$r" add -A
    git -C "$r" -c user.email=t@t -c user.name=t commit -qm fixture || return 1
    (cd "$r" && HOME="$TEST_DIR/home" bash scripts/create-worktree.sh feature 2>/dev/null)
}

# codex_marker <repo> — Codex's connect marker as the connector leaves it: the
# .codex/ directory holding the generated project config (--wire-sandbox writes none).
codex_marker() {
    mkdir -p "$TEST_DIR/home" "$1/.codex"
    HOME="$TEST_DIR/home" bash "$1/scripts/session-path.sh" codex
}

test_codex_worktree_skills() {
    local wt; wt="$(make_codex_worktree)" || return 1
    assert_file "$wt/.agents/skills/core/SKILL.md" "skill discoverable in worktree" || return 1
    [[ ! -L "$wt/.agents/skills" ]] || { echo 'skills parent must be a real directory'; return 1; }
    printf '\nWorktree-only instructions\n' >> "$wt/skills/core/SKILL.md"
    assert_contains "$(cat "$wt/.agents/skills/core/SKILL.md")" 'Worktree-only instructions' "link uses branch-local source" || return 1
    assert_not_contains "$(cat "$TEST_DIR/exobrain/skills/core/SKILL.md")" 'Worktree-only instructions' "main source unchanged"
}

test_codex_worktree_rewire_preserves_main() {
    local wt before; wt="$(make_codex_worktree)" || return 1
    before="$(cat "$TEST_DIR/exobrain/AGENTS.override.md")"
    printf '\nWorktree-only context\n' >> "$wt/AGENTS.md"
    wire_sandbox "$wt" codex >/dev/null 2>&1 || return 1
    assert_eq "$before" "$(cat "$TEST_DIR/exobrain/AGENTS.override.md")" "rewire must not follow the inherited link" || return 1
    assert_contains "$(cat "$wt/AGENTS.override.md")" 'Worktree-only context' "worktree gets its own composition"
}

test_codex_worktree_linker_preserves_owned_files() {
    local wt; wt="$(make_codex_worktree)" || return 1
    rm "$wt/AGENTS.override.md" "$wt/.agents/skills/core"
    printf 'owned context\n' > "$wt/AGENTS.override.md"
    mkdir "$wt/.agents/skills/core"
    printf 'owned skill\n' > "$wt/.agents/skills/core/SKILL.md"
    bash "$wt/scripts/link-worktree.sh" "$TEST_DIR/exobrain" "$wt" >/dev/null 2>&1 || return 1
    assert_eq 'owned context' "$(cat "$wt/AGENTS.override.md")" || return 1
    assert_eq 'owned skill' "$(cat "$wt/.agents/skills/core/SKILL.md")"
}

# Claude's per-machine settings (permission allowlists, gitignored) follow the
# worktree, or every session there starts with a bare permission set.
test_worktree_links_claude_local_settings() {
    local r; r="$(setup_fake_exobrain)"
    mkdir -p "$r/.claude"; printf '{"permissions":{}}\n' > "$r/.claude/settings.local.json"
    git -C "$r" config core.hooksPath /dev/null
    git -C "$r" add -A
    git -C "$r" -c user.email=t@t -c user.name=t commit -qm fixture || return 1
    local wt; wt="$(cd "$r" && bash scripts/create-worktree.sh feature 2>/dev/null)" || return 1
    [[ -L "$wt/.claude/settings.local.json" ]] || { echo "settings.local.json not linked"; return 1; }
    assert_eq '{"permissions":{}}' "$(cat "$wt/.claude/settings.local.json")"
}

# A connected fake main checkout (claude) plus a real sibling worktree.
make_claude_worktree() {
    local r; r="$(setup_fake_exobrain)"
    declare_skill "$r" global core always force
    write_config "$r" "" claude
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    git -C "$r" config core.hooksPath /dev/null
    git -C "$r" add -A
    git -C "$r" -c user.email=t@t -c user.name=t commit -qm fixture || return 1
    (cd "$r" && bash scripts/create-worktree.sh feature 2>/dev/null)
}

# Claude loads always-tier skills from .claude/skills: a worktree without one runs
# with none of them.
test_claude_worktree_skills() {
    local wt; wt="$(make_claude_worktree)" || return 1
    assert_file "$wt/.claude/skills/core/SKILL.md" "skill discoverable in worktree" || return 1
    [[ -d "$wt/.claude/skills" && ! -L "$wt/.claude/skills" ]] || { echo 'skills parent must be a real directory'; return 1; }
    assert_eq "$(cd "$wt/skills/core" && pwd -P)" "$(readlink "$wt/.claude/skills/core")" "link uses branch-local source"
}

# The connector's Codex marker is the .codex/ directory holding the generated project
# config: a worktree gets a config of its own, its PATH starting at its own scripts/.
test_worktree_gets_its_own_codex_config() {
    local wt c main="$TEST_DIR/exobrain"; wt="$(make_codex_worktree)" || return 1
    [[ -d "$wt/.codex" && ! -L "$wt/.codex" ]] || { echo "the marker directory is missing, or a link"; return 1; }
    c="$(cat "$wt/.codex/config.toml" 2>/dev/null)"
    assert_contains "$c" "PATH = \"$wt/scripts:" "the worktree's PATH starts at its own scripts/" || return 1
    assert_not_contains "$c" "$main/scripts" "the main checkout's scripts/ stay off the worktree's PATH"
}

# An A/B sandbox's .codex/ is its Codex home, with no generated config: a worktree
# of it gets the bare directory. COMPAT 0003 (remove after 2027-01-31) — and a main
# checkout still holding the zero-byte marker file gives its worktree a file.
test_worktree_carries_a_bare_codex_marker_in_its_form() {
    local wt main="$TEST_DIR/exobrain"; wt="$(make_codex_worktree)" || return 1
    rm -rf "$wt/.codex" "$main/.codex"; mkdir "$main/.codex"
    bash "$wt/scripts/link-worktree.sh" "$main" "$wt" >/dev/null 2>&1 || return 1
    [[ -d "$wt/.codex" && ! -L "$wt/.codex" ]] || { echo "the directory marker is missing, or not a directory"; return 1; }
    assert_no_file "$wt/.codex/config.toml" "no config written beside a Codex home" || return 1
    rm -rf "$wt/.codex" "$main/.codex"; : > "$main/.codex"
    bash "$wt/scripts/link-worktree.sh" "$main" "$wt" >/dev/null 2>&1 || return 1
    [[ -f "$wt/.codex" && ! -L "$wt/.codex" ]] || { echo "the file marker is missing, or not a file"; return 1; }
    # … and that worktree's file gives way once the main checkout has the generated config.
    rm "$main/.codex"; codex_marker "$main"
    HOME="$TEST_DIR/home" bash "$wt/scripts/link-worktree.sh" "$main" "$wt" >/dev/null 2>&1 || return 1
    assert_contains "$(cat "$wt/.codex/config.toml" 2>/dev/null)" "PATH = \"$wt/scripts:" "the old file marker became the worktree's own config"
}

# On a branch whose .gitignore lacks a rule, a link there would sit untracked, one
# `git add -A` from a commit: the linker names it and leaves it out.
test_worktree_linker_skips_what_the_branch_does_not_ignore() {
    local wt out; wt="$(make_codex_worktree)" || return 1
    rm -rf "$wt/AGENTS.override.md" "$wt/.codex"
    grep -vx 'AGENTS.override.md' "$wt/.gitignore" > "$wt/.gitignore.new"; mv "$wt/.gitignore.new" "$wt/.gitignore"
    out="$(bash "$wt/scripts/link-worktree.sh" "$TEST_DIR/exobrain" "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_no_file "$wt/AGENTS.override.md" "not linked where the branch does not ignore it" || return 1
    assert_contains "$out" "skipped AGENTS.override.md" "the skip is named" || return 1
    assert_file "$wt/.codex" "an ignored path is still written" || return 1
    assert_eq " M .gitignore" "$(git -C "$wt" status --short --untracked-files=all)" "nothing linked is untracked"
}

# A branch that renames an always-tier skill: the connection check fails and names
# the worktree linker, not the connector; the linker drops the dead link, links the
# new name from the branch's own registry, and leaves the main checkout alone.
rename_core_skill() {
    git -C "$1" mv skills/core skills/renamed || return 1
    jq '(.skills[] | select(.name == "core") | .name) = "renamed"' "$1/skills.json" > "$1/skills.json.t" && mv "$1/skills.json.t" "$1/skills.json"
}

test_codex_worktree_relinks_a_renamed_skill() {
    local wt out main="$TEST_DIR/exobrain"; wt="$(make_codex_worktree)" || return 1
    rename_core_skill "$wt" || return 1
    out="$(bash "$wt/scripts/exobrain-healthcheck.sh" --connection 2>&1)" && { echo "the check passed before the relink"; return 1; }
    assert_contains "$out" 'link-worktree.sh' "the worktree linker is the repair named" || return 1
    assert_not_contains "$out" 'connect-agent.sh' "the connector is not named for a worktree's links" || return 1
    out="$(bash "$wt/scripts/link-worktree.sh" "$main" "$wt" 2>&1)" || { echo "$out"; return 1; }
    assert_eq "$(cd "$wt/skills/renamed" && pwd -P)" "$(readlink "$wt/.agents/skills/renamed")" "the new name links to the branch's copy" || return 1
    [[ ! -e "$wt/.agents/skills/core" && ! -L "$wt/.agents/skills/core" ]] || { echo "the old name is still linked"; return 1; }
    assert_contains "$out" 'skipped .agents/skills/core: not on this branch' "the skip is named" || return 1
    assert_file "$main/.agents/skills/core/SKILL.md" "the main checkout keeps its link" || return 1
    out="$(bash "$wt/scripts/exobrain-healthcheck.sh" --connection 2>&1)" || { echo "still failing: $out"; return 1; }
}

# git_pair — a repository with env files at the root and one level down, and a worktree
# of it made with plain git: PAIR_MAIN and PAIR_WT.
git_pair() {
    local root; root="$(cd "$TEST_DIR" && pwd -P)"; PAIR_MAIN="$root/pair"; PAIR_WT="$root/pair-wt"
    mkdir -p "$PAIR_MAIN/api" "$PAIR_MAIN/node_modules"; printf 'tracked\n' | tee "$PAIR_MAIN/.env.example" > "$PAIR_MAIN/api/keep"
    git -C "$PAIR_MAIN" init -q; git -C "$PAIR_MAIN" config core.hooksPath /dev/null; git -C "$PAIR_MAIN" add -A
    git -C "$PAIR_MAIN" -c user.name=t -c user.email=t@t.test commit -q --no-gpg-sign -m base || return 1
    printf 'A=1\n' | tee "$PAIR_MAIN/.env" "$PAIR_MAIN/node_modules/.env" > "$PAIR_MAIN/api/.env.development"
    printf '{"connected_scopes": []}\n' > "$PAIR_MAIN/.exobrain.json"
    git -C "$PAIR_MAIN" worktree add -q --detach "$PAIR_WT"
}

# With no arguments the linker connects the worktree it is run in, from any directory
# of it: env files at the root and one level down, a tracked one left alone,
# node_modules not walked, and a second run a no-op.
test_worktree_linker_with_no_arguments() {
    git_pair || return 1; local f
    (cd "$PAIR_WT/api" && bash "$SCRIPTS_DIR/link-worktree.sh") >/dev/null 2>&1 || { echo "the linker failed"; return 1; }
    for f in .env .exobrain.json api/.env.development; do
        assert_eq "$PAIR_MAIN/$f" "$(readlink "$PAIR_WT/$f")" "$f links to the main checkout's" || return 1
    done
    [[ -f "$PAIR_WT/.env.example" && ! -L "$PAIR_WT/.env.example" ]] || { echo "a tracked env file was replaced"; return 1; }
    [[ ! -e "$PAIR_WT/node_modules" ]] || { echo "node_modules was touched"; return 1; }
    (cd "$PAIR_WT" && bash "$SCRIPTS_DIR/link-worktree.sh") >/dev/null 2>&1 || { echo "a second run failed"; return 1; }
}

test_worktree_linker_refuses_the_main_checkout() {
    git_pair || return 1; local out
    out="$(cd "$PAIR_MAIN" && bash "$SCRIPTS_DIR/link-worktree.sh" 2>&1)" && { echo "ran on the main checkout"; return 1; }
    assert_contains "$out" "is the main checkout" || return 1
    [[ ! -L "$PAIR_MAIN/.env" ]] || { echo "the main checkout's .env was replaced"; return 1; }
}

# A worktree without the main checkout's .env or .exobrain.json is named at session
# start with the one command that brings them, and holds up no land.
test_health_names_a_worktree_missing_its_env() {
    local wt out main="$TEST_DIR/exobrain"; wt="$(make_codex_worktree)" || return 1
    printf 'A=1\n' > "$main/.env"; rm -f "$wt/.exobrain.json"
    out="$(bash "$wt/scripts/exobrain-healthcheck.sh" codex 2>&1)" || return 1
    assert_contains "$out" "worktree: missing in $wt: .env, .exobrain.json" || return 1
    assert_contains "$out" "cd \"$wt\" && scripts/link-worktree.sh" "the short command is the repair named" || return 1
    out="$(bash "$wt/scripts/exobrain-healthcheck.sh" --connection codex 2>&1)" || { echo "a missing .env held up the connection check: $out"; return 1; }
    (cd "$wt" && HOME="$TEST_DIR/home" bash scripts/link-worktree.sh) >/dev/null 2>&1 || { echo "the named repair failed"; return 1; }
    out="$(bash "$wt/scripts/exobrain-healthcheck.sh" codex 2>&1)" || return 1
    assert_not_contains "$out" "missing in" "one run of the command leaves nothing out"
}

test_claude_worktree_relinks_a_renamed_skill() {
    local wt main="$TEST_DIR/exobrain"; wt="$(make_claude_worktree)" || return 1
    rename_core_skill "$wt" || return 1
    bash "$wt/scripts/link-worktree.sh" "$main" "$wt" >/dev/null 2>&1 || return 1
    assert_eq "$(cd "$wt/skills/renamed" && pwd -P)" "$(readlink "$wt/.claude/skills/renamed")" "the new name links to the branch's copy" || return 1
    [[ ! -e "$wt/.claude/skills/core" && ! -L "$wt/.claude/skills/core" ]] || { echo "the old name is still linked"; return 1; }
    assert_file "$main/.claude/skills/core/SKILL.md" "the main checkout keeps its link"
}

test_codex_health_missing_surfaces() {
    local r out; r="$(setup_fake_exobrain)"
    write_config "$r" "" codex; touch "$r/.codex"
    out="$(bash "$r/scripts/exobrain-healthcheck.sh" codex -v)" || return 1
    assert_contains "$out" 'AGENTS.override.md, .agents/skills/' || return 1
    assert_not_contains "$out" 'connected and linked' "missing surfaces cannot report healthy"
}

test_codex_health_checks_worktree() {
    local wt out; wt="$(make_codex_worktree)" || return 1
    out="$(bash "$wt/scripts/exobrain-healthcheck.sh" codex -v)" || return 1
    assert_contains "$out" 'connected and linked' "valid worktree passes" || return 1
    assert_not_contains "$out" 'Agent: tell the person' "a healthy run carries no instruction for the agent" || return 1
    rm -f "$wt/.agents/skills/core"
    out="$(bash "$wt/scripts/exobrain-healthcheck.sh" codex -v)" || return 1
    assert_contains "$out" ': skill core — ' || return 1
    assert_contains "$(tail -1 <<<"$out")" 'Agent: tell the person what this reports' "a report closes with the agent's line" || return 1
    assert_contains "$out" "$wt" "warning identifies active checkout" || return 1
    assert_not_contains "$out" 'connected and linked' || return 1
    out="$(bash "$TEST_DIR/exobrain/scripts/exobrain-healthcheck.sh" codex -v)" || return 1
    assert_contains "$out" 'connected and linked' "main remains healthy"
}

test_codex_health_ignores_personal_home() {
    local wt out; wt="$(make_codex_worktree)" || return 1
    ln -s "$TEST_DIR/nonexistent-personal-rules" "$TEST_DIR/codex/AGENTS.personal.md"
    out="$(CODEX_HOME="$TEST_DIR/codex" bash "$wt/scripts/exobrain-healthcheck.sh" codex -v)" || return 1
    assert_contains "$out" 'connected and linked' "unrelated personal links do not affect repo wiring"
}

test_description_block_scalars() {
    local r marker desc; r="$(setup_fake_exobrain)"
    for marker in '>' '>-' '>+' '|' '|-' '|+'; do
        printf -- '---\nname: example\ndescription: %s\n  First line\n  second line.\n\n  Next paragraph.\nmetadata:\n  ignored: value\n---\nBody ignored.\n' "$marker" > "$r/description.md"
        desc="$(skills_extract_description "$r/description.md")"
        assert_eq 'First line second line. Next paragraph.' "$desc" "$marker flattened for table" || return 1
    done
    printf -- '---\ndescription: "Single line."\n---\n' > "$r/description.md"
    assert_eq 'Single line.' "$(skills_extract_description "$r/description.md")" "quoted inline description stays intact"
}

test_description_block_in_index() {
    local r; r="$(setup_fake_exobrain)"
    declare_skill "$r" global optional-skill optional force
    printf -- '---\nname: optional-skill\ndescription: >\n  Discover this skill\n  from both lines.\n---\n' > "$r/skills/optional-skill/SKILL.md"
    wire_sandbox "$r" codex >/dev/null 2>&1 || return 1
    assert_contains "$(cat "$r/AGENTS.override.md")" '- optional-skill: Discover this skill from both lines.' "complete summary in generated index"
}

# ---------------------------------------------------------------------------
# Tests — index rows (capped one-liners, rendered under a shared path)
# ---------------------------------------------------------------------------

# long_sentence <n> — one sentence of n words.
long_sentence() { local i out="Starts"; for ((i = 2; i <= $1; i++)); do out+=" word"; done; printf '%s.' "$out"; }

test_index_one_liner_cap() {
    assert_eq "First sentence." "$(index_one_liner "First sentence. Second sentence.")" "cut after the first sentence" || return 1
    assert_eq "Folded across lines." "$(index_one_liner "$(printf 'Folded\n  across   lines.')")" "whitespace joined" || return 1
    assert_eq "Uses e.g. lowercase after a period." "$(index_one_liner "Uses e.g. lowercase after a period.")" "a period before lowercase is no sentence end" || return 1
    assert_eq "$(long_sentence $INDEX_ROW_WORDS)" "$(index_one_liner "$(long_sentence $INDEX_ROW_WORDS)")" "a row at the cap is whole" || return 1
    local cut; cut="$(index_one_liner "$(long_sentence $((INDEX_ROW_WORDS + 5)))")"
    assert_eq "$((INDEX_ROW_WORDS + 1))" "$(wc -w <<< "$cut" | tr -d ' ')" "cap words plus the ellipsis" || return 1
    assert_contains "$cut" " …" "a cut is marked" || return 1
    assert_eq "a b …" "$(INDEX_ROW_WORDS=2 index_cap "a b, c")" "a dangling comma is dropped at the cut" || return 1
    assert_eq "" "$(index_row_overflow "$(long_sentence $INDEX_ROW_WORDS)")" "no overflow at the cap" || return 1
    assert_eq "$((INDEX_ROW_WORDS + 1))" "$(index_row_overflow "$(long_sentence $((INDEX_ROW_WORDS + 1)))")" "overflow names the count"
}

# A skill's `summary:` is its row as written; without one the row is the first
# sentence of its description. A tool's row is its opening paragraph's first
# sentence, a domain's the first sentence of its `summary:`, each capped.
test_index_rows_are_capped_one_liners() {
    local r; r="$(setup_fake_exobrain)"; add_person "$r" people/alice
    declare_skill "$r" global longdesc optional force
    declare_skill "$r" global summarized optional force
    write_desc "$r/skills/longdesc/SKILL.md" 'description: "Review a pull request and post the review. Triggers on review this PR."'
    printf -- '---\nname: summarized\nsummary: "The short row: chosen by the author."\ndescription: "%s"\n---\n' "$(long_sentence 40)" > "$r/skills/summarized/SKILL.md"
    add_tool "$r" global longtool "$(long_sentence 30) More detail."
    add_domain "$r" verbose "Money and accounts. Where savings live, and more."
    write_config "$r" people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    local s t d; s="$(claude_index "$r")"; t="$(claude_tools "$r")"; d="$(claude_knowledge "$r")"
    assert_contains "$s" $'\n- longdesc: Review a pull request and post the review.\n' "first sentence only" || return 1
    assert_not_contains "$s" "Triggers on" "the trigger prose stays in SKILL.md" || return 1
    assert_contains "$s" "- summarized: The short row: chosen by the author." "summary frontmatter wins" || return 1
    assert_contains "$t" "- longtool: $(index_cap "$(long_sentence 30)")" "capped with an ellipsis" || return 1
    assert_contains "$t" " …" "the cut is marked" || return 1
    assert_not_contains "$t" "More detail" "the second sentence stays in the doc" || return 1
    assert_contains "$d" "- verbose: Money and accounts." "domain summary cut at the first sentence" || return 1
    assert_not_contains "$d" "savings" "the rest of the summary stays in the README"
}

# index_render groups rows under the path they share, written once with <name> in
# the row name's place: a whole component, or its stem before an extension or an
# owner suffix. A row whose path does not hold its name keeps the path and comes
# first; groups keep the order of their first row.
test_index_render_groups_by_shared_path() {
    local out want
    out="$(printf '%s\t%s\t%s\n' \
        alpha groups/acme/skills/alpha/SKILL.md "First." \
        beta  skills/beta/SKILL.md "Second, with a | pipe." \
        gamma groups/acme/skills/gamma/SKILL.md "" \
        delta tools/delta.md "A tool." \
        ext   .claude/skills-optional/ext.acme/SKILL.md "Fetched." \
        renamed knowledge/other-dir/README.md "Named apart from its folder." | index_render)"
    want='- renamed (`knowledge/other-dir/README.md`): Named apart from its folder.

`groups/acme/skills/<name>/SKILL.md`
- alpha: First.
- gamma

`skills/<name>/SKILL.md`
- beta: Second, with a | pipe.

`tools/<name>.md`
- delta: A tool.

`.claude/skills-optional/<name>.acme/SKILL.md`
- ext: Fetched.'
    assert_eq "$want" "$out" "grouped, loose row first" || return 1
    assert_eq "" "$(printf '' | index_render)" "no rows, no output"
}

# End to end: rows from two scopes land in two groups, each path written once.
test_index_groups_rows_by_scope() {
    local r; r="$(setup_fake_exobrain)"; add_group "$r" acme; add_person "$r" groups/acme/people/alice
    declare_skill "$r" global gskill optional force
    declare_skill "$r" groups/acme askill optional force
    add_tool "$r" global gtool "Global tool."
    add_tool "$r" groups/acme atool "Group tool."
    write_config "$r" groups/acme/people/alice/hosts/h1
    wire_sandbox "$r" claude >/dev/null 2>&1 || return 1
    local s t; s="$(claude_index "$r")"; t="$(claude_tools "$r")"
    assert_contains "$s" $'`groups/acme/skills/<name>/SKILL.md`\n- askill: desc for askill' "group skill under its path" || return 1
    assert_contains "$s" $'`skills/<name>/SKILL.md`\n- gskill: desc for gskill' "global skill under its path" || return 1
    assert_not_contains "$s" "skills/gskill/SKILL.md" "no path per row" || return 1
    assert_contains "$t" $'`groups/acme/tools/<name>.md`\n- atool: Group tool.' "group tool under its path" || return 1
    assert_contains "$t" $'`tools/<name>.md`\n- gtool: Global tool.' "global tool under its path"
}

run_test "scope chain shallow->deep"          test_scope_chain_shallow_to_deep
run_test "person scope ids list people only"   test_person_scope_ids_lists_people_only
run_test "unused handle is free"               test_handle_free_when_unused
run_test "handle taken by a person"            test_handle_taken_by_person
run_test "handle taken by a non-person scope"  test_handle_taken_by_non_person_scope
run_test "generic handles flagged"             test_generic_handles_flagged
run_test "scope hook runs with scope args"     test_scope_hook_runs_with_scope_args
run_test "scope hooks run shallow->deep"       test_scope_hooks_run_shallow_to_deep
run_test "scope hook agent-specific filtered"  test_scope_hook_agent_specific_is_filtered
run_test "scope hook both variants run"        test_scope_hook_both_variants_run
run_test "scope hook failure not fatal"        test_scope_hook_failure_is_reported_not_fatal
run_test "silent hook failure not fatal"       test_scope_hook_silent_failure_is_not_fatal
run_test "scope hooks skipped on sandbox"     test_scope_hooks_skipped_on_wire_sandbox
run_test "global connector is not a hook"      test_global_connector_is_not_a_scope_hook
run_test "wizard gates generic + taken ids"    test_wizard_gates_generic_and_taken_handles
run_test "wizard withholds generic default"    test_wizard_withholds_generic_default
run_test "wizard completes, last row unchecked" test_wizard_completes_with_unchecked_last_row
run_test "force reaches non-owner"             test_force_reaches_nonowner
run_test "owner-gated off for others"          test_owner_gated_off_for_others
run_test "owner-match enables for owner"       test_owner_match_enables_for_owner
run_test "stored person wins over type"        test_stored_person_overrides_type
run_test "override opts in"                    test_override_opts_in
run_test "override off shadows force"          test_override_off_shadows_force
run_test "deepest override wins"               test_deepest_override_wins
run_test "unlisted resolves"                   test_unlisted_resolves
run_test "tools resolve deepest wins"          test_tools_resolve_deepest_wins
run_test "tools resolve excludes template"     test_tools_resolve_excludes_template
run_test "claude manifest relative + resolves" test_claude_manifest_relative_and_resolves
run_test "wiring no-sidecar exits 0"          test_wire_no_sidecar_exit0
run_test "always linked, unlisted not"         test_always_skill_linked_unlisted_not
run_test "claude index imports resolve"        test_claude_index_imports_resolve
run_test "codex preserves personal home links" test_codex_preserves_home_links
run_test "codex does not create home"          test_codex_does_not_create_home
run_test "codex connect writes project config"   test_codex_connect_writes_project_config
run_test "codex marker file becomes config dir"  test_codex_marker_file_becomes_config_dir
run_test "codex worktree discovers local skills" test_codex_worktree_skills
run_test "codex worktree rewire preserves main" test_codex_worktree_rewire_preserves_main
run_test "codex worktree keeps owned files"     test_codex_worktree_linker_preserves_owned_files
run_test "worktree links claude local settings" test_worktree_links_claude_local_settings
run_test "claude worktree discovers local skills" test_claude_worktree_skills
run_test "worktree gets its own codex config"     test_worktree_gets_its_own_codex_config
run_test "worktree carries a bare codex marker"   test_worktree_carries_a_bare_codex_marker_in_its_form
run_test "worktree linker skips unignored paths" test_worktree_linker_skips_what_the_branch_does_not_ignore
run_test "codex worktree relinks a renamed skill" test_codex_worktree_relinks_a_renamed_skill
run_test "claude worktree relinks a renamed skill" test_claude_worktree_relinks_a_renamed_skill
run_test "worktree linker: no arguments"         test_worktree_linker_with_no_arguments
run_test "worktree linker refuses the main checkout" test_worktree_linker_refuses_the_main_checkout
run_test "health names a worktree missing its env" test_health_names_a_worktree_missing_its_env
run_test "codex health catches missing surfaces" test_codex_health_missing_surfaces
run_test "codex health checks active worktree"  test_codex_health_checks_worktree
run_test "codex health ignores personal home"  test_codex_health_ignores_personal_home
run_test "description block scalars"           test_description_block_scalars
run_test "description block reaches index"     test_description_block_in_index
run_test "index one-liner cap and overflow"     test_index_one_liner_cap
run_test "index rows are capped one-liners"     test_index_rows_are_capped_one_liners
run_test "index rows grouped by shared path"    test_index_render_groups_by_shared_path
run_test "index groups rows by scope"           test_index_groups_rows_by_scope
run_test "codex inlines specs"                 test_codex_inlines_specs
run_test "codex indexes inlined, not in home"  test_codex_indexes_inlined_not_in_home
run_test "openclaw indexes inlined, not home"  test_openclaw_indexes_inlined_not_in_home
run_test "openclaw AGENTS.md owned whole" test_openclaw_agents_md_owned_whole
run_test "openclaw AGENTS.md regeneration is quiet" test_openclaw_agents_md_regeneration_is_quiet
run_test "openclaw USER.md block removed, text kept" test_openclaw_user_md_block_removed_text_kept
run_test "openclaw USER.md of only the block removed" test_openclaw_user_md_of_only_the_block_is_removed
run_test "openclaw SOUL.md stub; hand-written kept" test_openclaw_soul_stub_and_hand_written_soul
run_test "openclaw MEMORY.md warned, not deleted"  test_openclaw_memory_md_warned_not_deleted
run_test "openclaw oversize surface warned"     test_openclaw_oversize_surface_warned
run_test "tools index (claude)"                test_tools_index_claude
run_test "tools index empty -> skip"           test_tools_index_empty_skip
run_test "tools index joins a wrapped purpose"  test_tools_index_joins_wrapped_purpose
run_test "knowledge index (claude)"              test_knowledge_index_claude
run_test "knowledge index empty -> skip"         test_knowledge_index_empty_skip
run_test "stale claude index cleared"          test_claude_index_removed_when_source_goes
run_test "relink skips unconnected claude"     test_relink_skips_unconnected_claude
run_test "relink skips unconnected codex/oc"   test_relink_skips_unconnected_file_marker_agents
run_test "relink refreshes connected claude"   test_relink_refreshes_connected_claude
run_test "an unreadable config changes nothing"           test_unreadable_config_changes_nothing
run_test "relink, no agent: every connected"    test_relink_all_connected_agents
run_test "relink, no agent: none connected"     test_relink_all_nothing_connected
run_test "relink, no agent: refuses flags"      test_relink_all_refuses_other_flags
run_test "hooks install into repo, other cwd"  test_hooks_install_into_repo_from_other_cwd
run_test "a hooks path that hides the hooks is named"   test_connect_names_a_hooks_path_that_hides_the_hooks
run_test "a hook connect did not write is kept"         test_connect_keeps_a_hook_it_did_not_write
run_test "commit-msg hook strips attribution"  test_commit_msg_hook_strips_agent_attribution
run_test "relink hooks skip a linked worktree"   test_relink_hooks_skip_a_linked_worktree
run_test "validate flags bash 4 constructs"    test_validate_flags_bash4_constructs
run_test "validate honors bash 4 opt-out"      test_validate_bash4_optout_honored
run_test "validate flags unguarded arrays"     test_validate_flags_unguarded_array_expansion
run_test "validate passes guarded arrays"      test_validate_guarded_array_expansion_passes
run_test "validate spares never-empty arrays"  test_validate_ignores_never_empty_array
run_test "validate clean"                      test_validate_clean
run_test "validate dangling override"          test_validate_dangling_override
run_test "fetcher accepts --leaves"            test_fetcher_accepts_leaves_no_external
run_test "description single-line forms"      test_description_single_line_forms
run_test "description folded block"           test_description_folded_block
run_test "description block boundaries"       test_description_block_stops_at_boundaries
run_test "description absent"                 test_description_absent_or_body_only
run_test "index carries folded description"   test_optional_index_carries_folded_description
run_test "external resolve plan"               test_external_resolve_plan
run_test "fetcher follows a branch ref"        test_fetcher_branch_ref_follows_branch
run_test "fetcher keeps a tag ref pinned"      test_fetcher_tag_ref_stays_pinned
run_test "an external skill goes with its last declaration" test_an_external_skill_goes_with_its_last_declaration
run_test "flags connect existing host"         test_flags_connect_existing_host
run_test "flags person-only when host missing" test_flags_person_only_when_host_missing
run_test "flags never scaffold"                test_flags_no_scaffold_unknown_handle
run_test "flags guest connects nothing"        test_flags_guest
run_test "flags extra --scope"                 test_flags_extra_scope
run_test "flags name-match nested"             test_flags_name_match_nested
run_test "wire openclaw refuses without workspace" test_wire_openclaw_refuses_without_workspace
run_test "openclaw runtime config reconciled"   test_openclaw_runtime_config_reconciled
run_test "openclaw: own scripts/ lead its PATH" test_openclaw_path_prepend
run_test "openclaw thin keys only where they apply" test_openclaw_thin_keys_only_where_they_apply
run_test "openclaw claude auto-memory off for cli runtime" test_openclaw_claude_auto_memory_off_for_cli_runtime
run_test "openclaw leaves unreadable claude settings"   test_openclaw_leaves_unreadable_claude_settings
run_test "openclaw connect syncs the chain's crons" test_openclaw_connect_syncs_the_chains_crons
run_test "no registry in the chain: scheduler untouched" test_openclaw_connect_without_a_registry_leaves_the_scheduler
run_test "cron sync: openclaw only, never in a sandbox" test_cron_sync_only_for_openclaw_and_never_in_a_sandbox
run_test "cron sync failure does not fail the connect" test_cron_sync_failure_does_not_fail_the_connect
run_test "openclaw indexes knowledge domains" test_openclaw_indexes_knowledge_domains
run_test "openclaw no knowledge no extrapaths" test_openclaw_no_knowledge_no_extra_paths
run_test "openclaw knowledge paths idempotent" test_openclaw_knowledge_paths_idempotent
run_test "openclaw runtime config idempotent"   test_openclaw_runtime_config_idempotent
run_test "openclaw runtime config: one read of the file"  test_openclaw_runtime_config_reads_the_file_once
run_test "openclaw runtime config: per-key fallback"      test_openclaw_runtime_config_falls_back_to_per_key_reads
run_test "openclaw runtime config without cli"  test_openclaw_runtime_config_degrades_without_cli
run_test "openclaw runtime config skipped in sandbox" test_openclaw_runtime_config_skipped_on_wire_sandbox
run_test "openclaw gitignore block written"   test_openclaw_gitignore_block_written
run_test "openclaw gitignore idempotent"      test_openclaw_gitignore_idempotent
run_test "openclaw gitignore keeps human rules" test_openclaw_gitignore_preserves_human_rules
run_test "openclaw gitignore skipped without git" test_openclaw_gitignore_skipped_without_git
run_test "openclaw gitignore reports tracked"  test_openclaw_gitignore_reports_tracked_summaries
run_test "seed scope auto-joins chain"         test_seed_scope_auto_joins_chain
run_test "local scope auto-joins chain"        test_local_scope_auto_joins_chain
run_test "no seed scope without seed/"         test_no_seed_scope_without_seed_dir
run_test "seed scope in manifest"              test_seed_scope_in_manifest
run_test "pre-push refuses a gated hand push"   test_pre_push_refuses_a_gated_change_pushed_by_hand
run_test "pre-push validates the pushed branch"  test_pre_push_validates_the_branch_that_is_pushed
run_test "pre-push passes other changes"      test_pre_push_lets_other_changes_through_to_the_validator
run_test "rule text hash: whitespace, links"   test_rule_text_hash_ignores_only_whitespace_and_link_targets
run_test "skill tiers from every scope"       test_skill_tiers_reads_every_scope

echo ""
printf "Ran %d  ${GREEN}passed %d${RESET}  ${RED}failed %d${RESET}\n" "$TESTS_RUN" "$TESTS_PASSED" "$TESTS_FAILED"
if [[ $TESTS_FAILED -gt 0 ]]; then printf 'Failures: %s\n' ${FAILURES[*]+"${FAILURES[*]}"}; exit 1; fi
exit 0
