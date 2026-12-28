#!/usr/bin/env bash
# validate-exobrain.sh — deterministic checks against the conventions in
# AGENTS.md. Offline and free, and seconds rather than minutes while three rules
# hold: a whole-tree check greps through grep_files, never a process per file;
# a check that must spend a process per file (bash -n) stays diff-scoped; and a
# bulk directory .gitignore excludes gets pruned in find_repo. Runs from the
# pre-push hook installed by connect-agent.sh and is also runnable manually.
#
# Catches:
#   - AGENTS.md inside a content tree (knowledge/, workspaces/) — any other dir is
#     a valid scope, so only content-tree placement is rejected.
#   - Custom UPPERCASE.md filenames (allowed: standard open-source +
#     AI/tool entry-point conventions).
#   - JSON syntax errors in skills.json, scopes.json, and mounts.json files.
#   - scopes.json shape (type + collection; reserved/kebab-case rules; the
#     optional `budgets` block's keys and word counts).
#   - models.json shape (root, optional): valid JSON; per agent the harnesses run
#     (claude, codex) a non-empty production model and, when present, a non-empty
#     fast one; no other keys.
#   - software.json shape (any scope, optional): per program exactly one source
#     (npm, npx, brew) and either a version or a minimum, a plain number.
#   - mounts.json shape: each mount's charter (kebab-case unique name, repo,
#     audience as person ids, purpose, held domains with a description each,
#     an optional never block); no name colliding with a local knowledge domain.
#     The main checkout's gitignored local/mounts.json the same way: its overlays'
#     never lists, and each local mount's full charter.
#   - <mount>:<path> citations in changed markdown that name a file the enabled
#     mount's checkout does not have. A mount not enabled here is skipped and said so.
#   - Relative markdown links escaping the repository in changed files — they
#     break in every other clone, and from a mounted checkout they reach into the
#     instance that mounts it. Diff-scoped like the path check below.
#   - A Markdown link from a file outside workspaces/ into a dated workspace, in
#     the lines a branch adds (TIMELINE.md and feed cards exempt).
#   - A line a branch adds to an open-questions.md outside workspaces/, or such a
#     file it creates; deleting an item passes.
#   - A relative Markdown link, anywhere in the tree, whose target is no file of
#     the repository (scripts/broken-links.py). Whole-tree.
#   - A path or a name the branch deletes or renames that the tree still mentions
#     (scripts/dangling-names.py). Diff-scoped to the branch's removals.
#   - A statement ID that two statements of the knowledge domains carry, or a pointer to
#     an ID that no statement carries (scripts/statement-ids.py). Whole-tree.
#   - A changed AGENTS.md or agent sidecar past its word budget (scopes.json's
#     `budgets`, else the defaults in the check).
#   - In the lines a branch adds to markdown: a `§` reference after a file's name
#     that names no heading of it (scripts/section-refs.py), a knob's numeric
#     default beside its EXOBRAIN_* name, a TIMELINE.md row carrying a
#     merge commit's subject.
#   - More distinct email addresses added to one file than
#     EXOBRAIN_OUTSIDE_ADDRESS_MAX allows — reserved example domains, role
#     mailboxes and EXOBRAIN_OWN_MAIL_DOMAINS not counted.
#   - An index row a branch writes that the index would cut: an optional skill's
#     `summary:` or first description sentence, a tool doc's first sentence, a
#     domain README's or a mount hold's first summary sentence, past the word cap
#     (INDEX_ROW_WORDS in skills-registry.sh). Diff-scoped to rows that changed.
#   - Raw-format files (photos, PDFs, office documents, email and bank exports,
#     archives, audio, video) newly added under knowledge/ or workspaces/ — raw
#     data stays in its own system or the person's file store. Diff-scoped, added
#     files only.
#   - A workspace the branch creates, or whose README.md it changes, without a
#     README.md whose frontmatter names one of the statuses of
#     workspaces/README.md § Lifecycle.
#   - A data file (json, jsonl, ndjson, csv, tsv, txt, log, xml) newly added to a
#     workspace and larger than EXOBRAIN_WORKSPACE_DATA_MAX_KB allows, unless that
#     workspace's README.md names it. Diff-scoped, added files only.
#   - Domain-profile authoring (deterministic subset of authoring.md): file:line
#     citations in profiles; "(verified <date>)" temporal markers. Excludes _raw/
#     and the exobrain meta-domain.
#   - A unit harness (test-*.sh in skills/exobrain-tests/unit/ or any tests/unit/)
#     without a "# covers:" line among its first five.
#   - Shell scripts that do not parse (`bash -n`) — a `*.sh` or any file with a
#     bash or sh shebang, in changed files only.
#   - Python that does not compile — a `*.py` or any file with a python shebang,
#     in changed files only, under this machine's python3.
#   - Skills registry integrity (delegated to skills-validate.sh).
#   - Cron registry shape — every per-scope crons.json (delegated to
#     openclaw-cron-sync.py --check; no gateway access).
#   - Security findings — no security.json is tracked anywhere (the ledger is the
#     gitignored local/security.json), and that file's shape (delegated to
#     security-findings.py --check, when present).
#   - Duplicate feed-card IDs (canonical seed only) — the NNNN filename prefix is
#     a never-reused provenance key; concurrent PRs can collide on one.
#   - Compatibility-shim ledger: every `COMPAT <id>` marker in the tree has a row in
#     knowledge/exobrain/compat.md, every row's files carry its marker, and the marker
#     and row agree on the removal date. The date itself never fails the gate.
#   - Secrets in outgoing commits — gitleaks over the commits added against the
#     default branch, when installed; a redacted violation per hit.
#   - Agent attribution in outgoing commit messages (CLAUDE.md § Git history
#     hygiene): "Co-Authored-By: Claude" trailers, "Generated with" footers.
#   - Machine-specific absolute paths in changed files, at any scope: they break on
#     every other machine and name a local account. Diff-scoped, so existing paths are grandfathered.
#   - Bash-4-only constructs in *.sh (`declare -A`, `mapfile`, `readarray`); a script
#     opts out with `# exobrain-allow-bash4`.
#   - Unguarded expansion of an array some script assigns empty: bash 3.2 errors on it
#     under `set -u`. Write ${name[@]+"${name[@]}"}.
#   - Scope validator hooks: every connected scope (plus ancestors and the
#     auto-joined seed scope) may carry a same-named hook at
#     <scope>/scripts/validate-exobrain.sh; each runs with the checkout under
#     validation as $1, and a non-zero exit records its output as violations.
#     Gitignored scopes (local/) exist only in the main checkout, so hooks
#     resolve there when a worktree doesn't carry them. No config or no hooks
#     → skipped (degrades open).
#
# Tools need no schema check: a tool is a self-contained doc under tools/, and
# its presence at a scope is its registration (see knowledge/exobrain/tools.md).
#
# Exits 0 if clean, 1 with a violation list if anything fails.
#
# Usage:
#   scripts/validate-exobrain.sh                 # full validation
#   scripts/validate-exobrain.sh --quiet         # exit code only, no output
#   scripts/validate-exobrain.sh --repo <dir>    # validate another checkout — a mount's
#                                                # worktree, which has no scripts of its own
#
# With --repo the content checks run against that checkout and the checks that
# need this instance's registries or scripts (skills, crons, security findings, scope
# hooks, the compat ledger) self-skip when the checkout lacks them.

set -uo pipefail

INSTANCE_DIR="$(cd "$(dirname "$0")/.." && pwd)"
REPO_DIR="$INSTANCE_DIR"
QUIET=false
while [[ $# -gt 0 ]]; do
    case "$1" in
        --quiet)  QUIET=true ;;
        --repo)   [[ -n "${2:-}" && -d "$2" ]] || { echo "validate-exobrain: --repo needs a directory" >&2; exit 2; }
                  REPO_DIR="$(cd "$2" && pwd)"; shift ;;
        --repo=*) [[ -d "${1#*=}" ]] || { echo "validate-exobrain: --repo needs a directory" >&2; exit 2; }
                  REPO_DIR="$(cd "${1#*=}" && pwd)" ;;
        *)        echo "validate-exobrain: unknown argument: $1" >&2; exit 2 ;;
    esac
    shift
done

VIOLATIONS=()
record() { VIOLATIONS+=("$1"); }

# hits_of <what it checks> <command...> — run a helper script and print its hits, then a
# last line "!<what> <status>" when it ended in an error: no hits is then no answer.
hits_of() {
    local what="$1" out rc; shift
    out="$("$@" 2>/dev/null)"; rc=$?
    [[ -z "$out" ]] || printf '%s\n' "$out"
    # A helper may exit 1 to say it has hits.
    (( rc == 0 )) || [[ $rc -eq 1 && -n "$out" ]] || printf '!%s\n' "$what did not run: its script ended with status $rc"
}
# record_hits <prefix> — each line of hits_of on stdin, as a violation.
record_hits() {
    local hit
    while IFS= read -r hit; do
        case "$hit" in "") ;; '!'*) record "${hit#!}" ;; *) record "$1$hit" ;; esac
    done
}

# find_repo <find-expr...> — list repo files matching the expression, PRUNING
# clone/generated/vendor/cache dirs so find never descends into them. A plain
# `-not -path` only filters output while find still walks the whole tree, and
# every check that calls this walks it again — on a checkout carrying large
# src/ clones, agent worktrees, or workspace `_cache/` exports, that makes the
# validator and the pre-push hook that runs it take minutes. `_cache` and the
# name-matched dirs are pruned at any depth, as .gitignore ignores them.
find_repo() {
    find "$REPO_DIR" \
        \( -path "$REPO_DIR/.git" -o -path "$REPO_DIR/.claude" -o -path "$REPO_DIR/src" \
           -o -path "$REPO_DIR/.src" -o -path "$REPO_DIR/.worktrees" \
           -o -path "$REPO_DIR/.agent-worktrees" -o -path "$REPO_DIR/.agent-runs" \
           -o -path "$REPO_DIR/.agent-control" -o -path "$REPO_DIR/.agents" \
           -o -path "$REPO_DIR/tmp" -o -name node_modules -o -name __pycache__ \
           -o -name _cache \) -prune \
        -o "$@" -print 2>/dev/null
}

# grep_files <grep-args...> — grep the newline-separated file list on stdin,
# batched through xargs. A loop that greps one file at a time starts a process
# per file, which across a repo is most of the validator's runtime; one call
# per batch lists files and matches in the same order the loop would have.
grep_files() { tr '\n' '\0' | xargs -0 -r grep "$@" 2>/dev/null; }

# ---------------------------------------------------------------------------
# AGENTS.md placement — the scope flag. Any dir may carry one (it becomes a scope);
# forbidden only inside content trees (knowledge/, workspaces/), where the entry point
# is README.md. Path segments may not contain the reserved scope-suffix separator
# "__".
# ---------------------------------------------------------------------------

while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    rel="${f#"$REPO_DIR"/}"
    [[ "$rel" == "AGENTS.md" ]] && continue   # root scope — always fine
    dir="${rel%/AGENTS.md}"
    case "$dir" in
        knowledge|knowledge/*|workspaces|workspaces/*)
            record "AGENTS.md inside a content tree (use README.md as the entry point): $rel" ;;
    esac
    [[ "$dir" == *__* ]] && record "scope path contains reserved separator '__': $rel"
done < <(find_repo -name 'AGENTS.md')

# ---------------------------------------------------------------------------
# Custom UPPERCASE.md filenames
# ---------------------------------------------------------------------------

# Recognized UPPERCASE filenames (open-source conventions + AI/tool entry-points).
ALLOWED_UPPERCASE=$'AGENTS\nREADME\nCLAUDE\nCODEX\nOPENCLAW\nSKILL\nMEMORY\nTIMELINE\nCONTRIBUTING\nLICENSE\nCHANGELOG\nCODE_OF_CONDUCT\nMAINTAINERS\nSECURITY\nNOTICE\nAUTHORS\nGOVERNANCE\nROADMAP\nUPGRADING'

while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    base="${f##*/}"; base="${base%.md}"
    # Lowercase-or-mixed-case files are fine here; only flag ALL-UPPERCASE
    # (or UPPER_WITH_UNDERSCORES / UPPER-WITH-DASHES) names.
    if [[ "$base" =~ ^[A-Z][A-Z0-9_-]*$ ]]; then
        if [[ $'\n'"$ALLOWED_UPPERCASE"$'\n' != *$'\n'"$base"$'\n'* ]]; then
            record "Custom UPPERCASE filename: ${f#"$REPO_DIR"/} (use lowercase kebab-case unless it's a standard convention)"
        fi
    fi
done < <(find_repo -name '*.md' -not -path '*/_raw/*')

# ---------------------------------------------------------------------------
# JSON syntax — skills.json, scopes.json, and mounts.json files
# ---------------------------------------------------------------------------

while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    if ! jq -e . "$f" >/dev/null 2>&1; then
        record "Invalid JSON: ${f#"$REPO_DIR"/}"
    fi
done < <(find_repo \( -name 'skills.json' -o -name 'scopes.json' -o -name 'mounts.json' \))

# ---------------------------------------------------------------------------
# software.json shape (optional, any scope) — one source and one version per program
# (scripts/software.py reads it).
# ---------------------------------------------------------------------------

while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    if ! jq -e . "$f" >/dev/null 2>&1; then
        record "Invalid JSON: ${f#"$REPO_DIR"/}"
        continue
    fi
    while IFS= read -r _sp; do
        [[ -n "$_sp" ]] && record "${f#"$REPO_DIR"/}: $_sp"
    done < <(jq -r '
        def number: type == "string" and test("^[0-9]+(\\.[0-9]+)*$");
        def one($keys): . as $e | [$keys[] | select(. as $k | $e | has($k))] | length == 1;
        if (type != "object") or ((.software | type) != "object") then "must be an object with a \"software\" object"
        else .software | to_entries[] | .key as $n | .value
            | if type != "object" then "\($n) must be an object"
              else
                  (if one(["npm", "npx", "brew"]) then empty else "\($n) needs exactly one of npm, npx, brew" end),
                  (if one(["version", "minimum"]) and ((.version // .minimum) | number) then empty
                   else "\($n) needs either a version or a minimum, a plain number such as 1.2.3" end)
              end
        end' "$f" 2>/dev/null)
done < <(find_repo -name 'software.json')

# ---------------------------------------------------------------------------
# models.json shape (optional file, repo root) — the model each agent's behavior and
# A/B runs use (scripts/models.sh reads it; schema: models.schema.json).
# ---------------------------------------------------------------------------

if [[ -f "$REPO_DIR/models.json" ]]; then
    if ! jq -e . "$REPO_DIR/models.json" >/dev/null 2>&1; then
        record "Invalid JSON: models.json"
    else
        while IFS= read -r _mp; do
            [[ -n "$_mp" ]] && record "models.json: $_mp"
        done < <(jq -r '
            def model: type == "string" and length > 0;
            if type != "object" then "must be an object keyed by agent"
            else to_entries[] | select(.key != "$schema") | .key as $a | .value as $v
                | if ($a != "claude" and $a != "codex") then "\($a) is not an agent the harnesses run (claude, codex)"
                  elif ($v | type) != "object" then "\($a) must be an object with a production model"
                  else
                      (if ($v.production | model) then empty else "\($a) needs a non-empty production model" end),
                      (if ($v | has("fast")) and (($v.fast | model) | not) then "\($a) has an empty fast model (omit the key instead)" else empty end),
                      (if ($v | has("judge")) and (($v.judge | model) | not) then "\($a) has an empty judge model (omit the key instead)" else empty end),
                      ($v | keys[] | select(. != "production" and . != "fast" and . != "judge") | "\($a) has an unknown key \(.)")
                  end
            end' "$REPO_DIR/models.json" 2>/dev/null)
    fi
fi

# ---------------------------------------------------------------------------
# scopes.json shape (optional file) — each entry needs type + collection; no
# collection may be named "global"; collection names must be simple segments.
# ---------------------------------------------------------------------------

if [[ -f "$REPO_DIR/scopes.json" ]] && jq -e . "$REPO_DIR/scopes.json" >/dev/null 2>&1; then
    while IFS=$'\t' read -r type collection; do
        [[ -z "$type" || "$type" == "null" ]] && record "scopes.json: entry missing 'type'"
        if [[ -z "$collection" || "$collection" == "null" ]]; then
            record "scopes.json: entry '$type' missing 'collection'"
        elif [[ "$collection" == "global" ]]; then
            record "scopes.json: collection 'global' is reserved"
        elif ! [[ "$collection" =~ ^[a-z0-9][a-z0-9-]*$ ]]; then
            record "scopes.json: collection '$collection' is not a simple kebab-case segment"
        fi
    done < <(jq -r '(.scopes // [])[] | [(.type // ""), (.collection // "")] | @tsv' "$REPO_DIR/scopes.json" 2>/dev/null)
    # `budgets`, when present (knowledge/exobrain/scopes.md § Budgets): spec_words_root,
    # spec_words and context_words are positive whole numbers; spec_words_for maps a
    # spec path to one. An unknown key is refused, since a misspelt budget would
    # otherwise silently leave the default in force.
    while IFS= read -r bad; do
        [[ -n "$bad" ]] && record "scopes.json: budgets.$bad — spec_words_root, spec_words and context_words take a positive whole number; spec_words_for maps a spec path to one"
    done < <(jq -r '
        def count: type == "number" and . > 0 and . == floor;
        if has("budgets") | not then empty
        elif (.budgets | type) != "object" then "(the block) is not an object"
        else .budgets | to_entries[]
            | if .key == "spec_words_for" then
                  (if (.value | type) == "object" then (.value | to_entries[] | select(.value | count | not) | "spec_words_for.\(.key) is not a word count")
                   else "spec_words_for is not an object" end)
              elif (.key | IN("spec_words_root", "spec_words", "context_words")) then
                  (if (.value | count) then empty else "\(.key) is not a word count" end)
              else "\(.key) is not a budget" end
        end' "$REPO_DIR/scopes.json" 2>/dev/null)
fi

# ---------------------------------------------------------------------------
# mounts.json shape (optional file) — see knowledge/exobrain/mounts.md. Each mount
# carries its charter. The name becomes a path (src/<name>/) and the heading of its
# index section, so it is a unique kebab-case segment that no local domain already
# uses. The audience (person ids), the purpose, and the held domains are required:
# the gate decides by them which repository may hold a fact, and the index shows
# them. A held domain's description is the one line that reaches an auto-loaded
# surface, so it must be present. `never`, when present, is an object of string
# arrays (topics, terms, patterns) plus an optional `policy`: a relative path that
# stays inside the root's checkout. The top-level `instance` block, when present,
# carries the instance's own audience and never list in the same shapes.
#
# The main checkout's gitignored local/mounts.json has the same shape. An entry
# naming a tracked mount overlays its never list, so only that list is checked; an
# entry naming none is a local mount and is checked as a full charter. An entry that
# names no tracked mount and carries no repo is neither, and is reported.
# ---------------------------------------------------------------------------

_ids_re='^[a-z0-9][a-z0-9._-]*$'
# shellcheck disable=SC2016
_never_ok_jq='def strarr: type == "array" and all(type == "string");
    def never_ok: (. == null) or (type == "object"
        and (keys - ["topics","terms","patterns","policy"] | length == 0)
        and all(to_entries[]; if .key == "policy"
            then (.value | type == "string" and length > 0 and ((test("^/") or test("(^|/)[.][.](/|$)")) | not))
            else (.value | strarr) end));'
_never_msg="must be an object of string arrays (topics, terms, patterns) and an optional policy path inside the root's checkout"

# check_charters <file> <label> <tracked-names> — the mount entries of one charter
# file. <tracked-names> is empty for the tracked file; for local/mounts.json it lists
# the tracked mount names, one per line, whose entries are overlays.
check_charters() {
    local file="$1" label="$2" tracked="$3" dup
    if ! jq -e '(.mounts // []) | type == "array"' "$file" >/dev/null 2>&1; then
        record "$label: 'mounts' must be an array"; return
    fi
    # The list below ends at an entry it cannot take apart, with the ones after it unread.
    if ! jq -e '(.mounts // []) | all(.[]; type == "object")' "$file" >/dev/null 2>&1; then
        record "$label: every entry of 'mounts' must be an object — the entries were not checked"; return
    fi
    while IFS=$'\x1f' read -r m_name m_repo m_aud_ok m_audience m_purpose m_holds_ok m_holds m_never_ok m_legacy; do
        if [[ -z "$m_name" ]]; then record "$label: entry missing 'name'"; continue; fi
        if [[ -n "$tracked" && $'\n'"$tracked"$'\n' == *$'\n'"$m_name"$'\n'* ]]; then
            [[ "$m_never_ok" == true ]] || record "$label: overlay for '$m_name' 'never' $_never_msg"
            continue
        fi
        if [[ "$label" != mounts.json && -z "$m_repo" ]]; then
            record "$label: '$m_name' names no tracked mount and carries no 'repo' — neither an overlay of a tracked mount nor a local mount's full charter"
            continue
        fi
        [[ "$m_name" =~ ^[a-z0-9][a-z0-9-]*$ ]] || record "$label: name '$m_name' is not a kebab-case segment"
        [[ -n "$m_repo" ]] || record "$label: mount '$m_name' missing 'repo'"
        if [[ "$m_aud_ok" != true || -z "$m_audience" ]]; then
            record "$label: mount '$m_name' 'audience' must be a non-empty array of person ids (who can read that repository)"
        else
            for _id in ${m_audience//,/ }; do
                [[ "$_id" =~ $_ids_re ]] || record "$label: mount '$m_name' audience id '$_id' is not a kebab-case id"
            done
        fi
        [[ -n "$m_purpose" ]] || record "$label: mount '$m_name' missing 'purpose' (one line: what the repository is for)"
        if [[ "$m_holds_ok" != true || -z "$m_holds" ]]; then
            record "$label: mount '$m_name' 'holds' must be a non-empty object of <domain>: <one-line description> (the domains it carries)"
        else
            for _d in ${m_holds//,/ }; do
                [[ "$_d" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || record "$label: mount '$m_name' holds '$_d', which is not a kebab-case domain name"
            done
        fi
        [[ "$m_never_ok" == true ]] || record "$label: mount '$m_name' 'never' $_never_msg"
        [[ "$m_legacy" == false ]] || record "$label: mount '$m_name' uses 'skip_domains', which 'holds' replaces (list the domains it carries)"
        [[ -d "$REPO_DIR/knowledge/$m_name" ]] && record "$label: mount '$m_name' collides with the local domain knowledge/$m_name"
    done < <(jq -r "$_never_ok_jq"'
        def holds_ok: type == "object" and all(.[]; type == "string" and length > 0);
        .mounts // [] | .[] | [
            (.name // "" | tostring), (.repo // "" | tostring),
            ((.audience // null) | (strarr and length > 0) | tostring),
            ((.audience // []) | if strarr then join(",") else "" end),
            (.purpose // "" | tostring),
            ((.holds // null) | holds_ok | tostring),
            ((.holds // {}) | if type == "object" then keys_unsorted | join(",") else "" end),
            (.never | never_ok | tostring),
            (has("skip_domains") | tostring)
        ] | join("\u001f")' "$file" 2>/dev/null)
    while IFS= read -r dup; do
        [[ -n "$dup" ]] && record "$label: duplicate mount name '$dup'"
    done < <(jq -r '(.mounts // [])[] | .name // empty' "$file" 2>/dev/null | sort | uniq -d)
    if jq -e 'has("instance")' "$file" >/dev/null 2>&1; then
        if [[ "$label" == mounts.json ]] || jq -e '.instance | has("audience")' "$file" >/dev/null 2>&1; then
            jq -e '.instance | type == "object" and ((.audience // null) | type == "array" and all(type == "string") and length > 0)' \
                "$file" >/dev/null 2>&1 \
                || record "$label: 'instance.audience' must be a non-empty array of person ids"
        fi
        jq -e "$_never_ok_jq"' .instance.never | never_ok' "$file" >/dev/null 2>&1 \
            || record "$label: 'instance.never' $_never_msg"
    fi
}

_tracked_mounts=""
if [[ -f "$REPO_DIR/mounts.json" ]] && jq -e . "$REPO_DIR/mounts.json" >/dev/null 2>&1; then
    check_charters "$REPO_DIR/mounts.json" mounts.json ""
    _tracked_mounts="$(jq -r '(.mounts // [])[] | objects | .name // empty' "$REPO_DIR/mounts.json" 2>/dev/null)"
fi
# The local charter belongs to the main checkout of this instance; a mount's own
# checkout (--repo) has none that counts.
_main_dir="$(git -C "$REPO_DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; _main_dir="${_main_dir%/.git}"
_inst_main="$(git -C "$INSTANCE_DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; _inst_main="${_inst_main%/.git}"
if [[ -n "$_main_dir" && "$_main_dir" == "$_inst_main" && -f "$_main_dir/local/mounts.json" ]]; then
    if jq -e . "$_main_dir/local/mounts.json" >/dev/null 2>&1; then
        check_charters "$_main_dir/local/mounts.json" local/mounts.json "$_tracked_mounts"
    elif [[ "$REPO_DIR" != "$_main_dir" ]]; then
        record "Invalid JSON: local/mounts.json"   # in the main checkout the JSON syntax check names it
    fi
fi

# ---------------------------------------------------------------------------
# Domain-profile authoring (deterministic subset of authoring.md) — code-
# discoverable transcription rots when the code moves. Excludes _raw/ (source
# captures keep their original form) and the exobrain meta-domain (it documents
# these rules with illustrative examples).
# ---------------------------------------------------------------------------

# file:line citations — cite the file, not the line (authoring.md § cut line).
while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    record "file:line citation in a knowledge-domain profile — cite the file, not the line (authoring.md): ${hit#"$REPO_DIR"/}"
done < <(grep -rnE '[A-Za-z0-9_./-]+\.(go|php|ts|tsx|js|jsx|py|rb|rs|java|sql):[0-9]' \
    "$REPO_DIR/knowledge" --include='*.md' 2>/dev/null \
    | grep -v '/_raw/' | grep -v '/knowledge/exobrain/')

# "(verified <date>)" temporal markers — a citation records provenance, not a
# freshness stamp; specs are written standalone, not as deltas (authoring.md).
while IFS= read -r hit; do
    [[ -z "$hit" ]] && continue
    record "temporal '(verified …)' marker — specs are standalone, not deltas (authoring.md): ${hit#"$REPO_DIR"/}"
done < <(grep -rnE '\(verified [0-9]{4}-[0-9]{2}-[0-9]{2}' \
    "$REPO_DIR/knowledge" "$REPO_DIR/AGENTS.md" --include='*.md' 2>/dev/null \
    | grep -v '/_raw/')

# ---------------------------------------------------------------------------
# Feed card IDs (canonical seed only) — the NNNN filename prefix is a never-reused
# provenance key (see seed/feed/README.md); two cards sharing one breaks adoption
# tracking. Concurrent PRs branched off the same trunk can each grab the next ID.
# Self-skips in a rendered instance, which carries no seed/feed.
# ---------------------------------------------------------------------------

if [[ -d "$REPO_DIR/seed/feed" ]]; then
    while IFS= read -r id; do
        [[ -z "$id" ]] && continue
        record "duplicate feed card id $id (seed/feed/$id-*.md): IDs are never-reused provenance keys"
    done < <(
        for f in "$REPO_DIR"/seed/feed/[0-9]*.md; do
            [[ -e "$f" ]] || continue
            base="$(basename "$f")"
            printf '%s\n' "${base%%-*}"
        done | sort | uniq -d
    )
fi

# ---------------------------------------------------------------------------
# Shell portability — a script here runs under whatever `#!/usr/bin/env bash`
# resolves to, which on macOS is the stock 3.2 at /bin/bash whenever a newer
# Homebrew bash isn't first on PATH. Three bash-4-only constructs recur; a
# written rule alone did not keep them out, so they are checked. Comment lines
# are exempt (the rule is discussed in prose), as is a script that opts out with
# `# exobrain-allow-bash4` and says why.
# ---------------------------------------------------------------------------

_sh_files="$(find_repo -type f -name '*.sh' -not -path '*/_raw/*')"
_bash4_optout=$'\n'"$(printf '%s\n' "$_sh_files" | grep_files -lF 'exobrain-allow-bash4')"$'\n'
while IFS= read -r hit; do
    [[ -n "$hit" ]] || continue
    f="${hit%%:*}"; rest="${hit#*:}"
    [[ "$_bash4_optout" == *$'\n'"$f"$'\n'* ]] && continue
    record "bash 4 construct in ${f#"$REPO_DIR"/}:${rest%%:*} — macOS ships bash 3.2 at /bin/bash"
done < <(printf '%s\n' "$_sh_files" \
         | grep_files -HnE '(^|[;&|(`]|[[:space:]])(mapfile|readarray)[[:space:]]|declare[[:space:]]+-A' \
         | grep -vE '^[^:]*:[0-9]+:[[:space:]]*#')

# ---------------------------------------------------------------------------
# Unit harness headers — the unit runner discovers a harness (a test-<name>.sh in
# skills/exobrain-tests/unit/ or in any tests/unit/) and prints what it tests from
# its "# covers:" line, among its first five; a harness without one is refused.
# ---------------------------------------------------------------------------

while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    case "$f" in */tests/unit/test-*.sh|*/skills/exobrain-tests/unit/test-*.sh) ;; *) continue ;; esac
    head -n 5 "$f" | grep -q '^# covers: .' \
        || record "unit harness without a '# covers: <what it tests>' line among its first five: ${f#"$REPO_DIR"/}"
done <<< "$_sh_files"

# ---------------------------------------------------------------------------
# Empty-array expansion — the same bash 3.2, which treats an empty array as
# unset: a bare `"${arr[@]}"` aborts the script under `set -u`. The guarded form
# `${arr[@]+"${arr[@]}"}` is correct whether or not the array is empty, so it is
# required of every array some script assigns an empty literal. Names are
# collected across the whole repo because the array that is empty most often is
# assigned in one file and expanded in another (a sourced lib and its caller).
# Comment lines are exempt.
# ---------------------------------------------------------------------------

_empty_arrays="$(
    printf '%s\n' "$_sh_files" | grep_files -ohE '[A-Za-z_][A-Za-z0-9_]*=\(\)' | sed 's/=()$//' | sort -u
)"

if [[ -n "$_empty_arrays" ]]; then
    # NAME|NAME|… — every array seen assigned empty anywhere in the repo.
    _array_re="$(printf '%s' "$_empty_arrays" | tr '\n' '|' | sed 's/|$//')"
    _bare_re="\"\\\$\{!?($_array_re)\[[@*]\]\}\""
    # A guarded expansion contains the bare form as a substring, so strip the
    # guards from the line before looking for what is left.
    _guard_re='\$\{[A-Za-z_][A-Za-z0-9_]*\[[@*]\]\+"\$\{!?[A-Za-z_][A-Za-z0-9_]*\[[@*]\]\}"\}'
    while IFS= read -r hit; do
        [[ -n "$hit" ]] || continue
        f="${hit%%:*}"; rest="${hit#*:}"
        record "unguarded array expansion in ${f#"$REPO_DIR"/}:${rest%%:*} — write \${name[@]+\"\${name[@]}\"}; bash 3.2 errors on an empty array under set -u"
    done < <(printf '%s\n' "$_sh_files" \
             | grep_files -HnE "$_bare_re" \
             | sed -E "s/$_guard_re//g" \
             | grep -E "$_bare_re" \
             | grep -vE '^[^:]*:[0-9]+:[[:space:]]*#')
fi

# ---------------------------------------------------------------------------
# Compatibility-shim ledger — transitional code carries a `COMPAT <id> (remove
# after <date>)` marker at the code site and a row in knowledge/exobrain/compat.md.
# Checked both ways: a row's files must carry its marker, and every marked file must
# have a row that lists it — so a shim can neither lose its removal date nor leave a
# site off the checklist that retires it (the row is that checklist). The date
# itself is advisory here — exobrain-healthcheck.sh nags once it passes, and the
# calendar never blocks a push. No ledger (an instance that dropped it) → skipped.
# ---------------------------------------------------------------------------

COMPAT_LEDGER="$REPO_DIR/knowledge/exobrain/compat.md"
if [[ -f "$COMPAT_LEDGER" ]]; then
    compat_trim() { local s="$1"; s="${s#"${s%%[![:space:]]*}"}"; printf '%s' "${s%"${s##*[![:space:]]}"}"; }
    # Newline-delimited tables, membership-tested by pattern, rather than
    # associative arrays: bash 3.2 — the interpreter macOS ships at /bin/bash — has
    # no `declare -A`. The ids seen, then "<id> <remove-date>" and "<id> <file>" rows.
    COMPAT_IDS=$'\n'; COMPAT_DUE=$'\n'; COMPAT_FILES=$'\n'
    compat_has_id()    { case "$COMPAT_IDS"   in *$'\n'"$1"$'\n'*)    return 0 ;; esac; return 1; }
    compat_row_lists() { case "$COMPAT_FILES" in *$'\n'"$1 $2"$'\n'*) return 0 ;; esac; return 1; }
    compat_due_for()   { printf '%s' "$COMPAT_DUE" | awk -v i="$1" '$1==i{print $2; exit}'; }

    while IFS='|' read -r _lead id _heals files added remove _rest; do
        id="$(compat_trim "$id")"
        compat_has_id "$id" && { record "compat.md: duplicate shim id $id (ids are never reused)"; continue; }
        COMPAT_IDS="${COMPAT_IDS}${id}"$'\n'
        added="$(compat_trim "$added")"; remove="$(compat_trim "$remove")"
        [[ "$added"  =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || record "compat.md: shim $id has a malformed 'Added' date: '$added'"
        [[ "$remove" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || record "compat.md: shim $id has a malformed 'Remove after' date: '$remove'"
        COMPAT_DUE="${COMPAT_DUE}${id} ${remove}"$'\n'

        files="$(compat_trim "$files")"; files="${files//\`/}"
        IFS=',' read -ra _shim_files <<< "$files"
        for cf in ${_shim_files[@]+"${_shim_files[@]}"}; do
            cf="$(compat_trim "$cf")"; [[ -z "$cf" ]] && continue
            COMPAT_FILES="${COMPAT_FILES}${id} ${cf}"$'\n'
            if [[ ! -f "$REPO_DIR/$cf" ]]; then
                record "compat.md: shim $id lists a file that doesn't exist: $cf"
            elif ! grep -qF "COMPAT $id" "$REPO_DIR/$cf" 2>/dev/null; then
                record "compat.md: shim $id lists $cf, which carries no 'COMPAT $id' marker"
            fi
        done
    done < <(grep -E '^\|[[:space:]]*[0-9]{4}[[:space:]]*\|' "$COMPAT_LEDGER")

    # The reverse direction. A marker is a *comment line* — the block's opening
    # comment, in any language — so a doc or a test that merely quotes the string
    # "COMPAT 0001" isn't mistaken for live transitional code. The ledger is skipped
    # because its convention section shows an example marker.
    _compat_marker_re='^[[:space:]]*(#|//|--|/\*|\*|<!--)[[:space:]]*COMPAT [0-9]{4}'
    while IFS= read -r f; do
        [[ -z "$f" || "$f" == "$COMPAT_LEDGER" ]] && continue
        while IFS= read -r marker; do
            [[ "$marker" =~ COMPAT[[:space:]]+([0-9]{4}) ]] || continue
            mid="${BASH_REMATCH[1]}"
            rel="${f#"$REPO_DIR"/}"
            if ! compat_has_id "$mid"; then
                record "COMPAT $mid marker with no row in knowledge/exobrain/compat.md: $rel"
            else
                due="$(compat_due_for "$mid")"
                if [[ "$marker" =~ \(remove\ after\ ([0-9]{4}-[0-9]{2}-[0-9]{2})\) ]]; then
                    [[ "${BASH_REMATCH[1]}" == "$due" ]] || \
                        record "COMPAT $mid marker date ${BASH_REMATCH[1]} disagrees with the ledger ($due): $rel"
                else
                    record "COMPAT $mid marker missing its '(remove after YYYY-MM-DD)' date: $rel"
                fi
                # A marked site the row doesn't name is a site the retirement misses —
                # the shim's tests are the ones that go missing most easily.
                compat_row_lists "$mid" "$rel" || \
                    record "COMPAT $mid marker in a file its ledger row doesn't list: $rel"
            fi
        done < <(grep -IhE "$_compat_marker_re" "$f" 2>/dev/null)
    done < <(find_repo -type f -not -path '*/_raw/*' | grep_files -IlE "$_compat_marker_re")
fi

# ---------------------------------------------------------------------------
# Outgoing-history hygiene — the checks below look only at commits not yet on
# the remote default branch, so adopting them never flags history
# retroactively. Both need a remote default branch to diff against; without
# one (fresh clone, no remote) they're skipped. From a worktree, the main
# checkout is resolved via the shared git common dir so the gitignored local/
# scope (which worktrees don't carry) is still found.
# ---------------------------------------------------------------------------

if [[ -e "$REPO_DIR/.git" ]] && ! git -C "$REPO_DIR" rev-parse --git-dir >/dev/null 2>&1; then
    record "git cannot read this checkout — the checks on what the branch changes did not run"
fi
common="$(git -C "$REPO_DIR" rev-parse --git-common-dir 2>/dev/null || true)"
MAIN_ROOT="$REPO_DIR"
if [[ -n "$common" ]]; then
    case "$common" in /*) : ;; *) common="$REPO_DIR/$common" ;; esac
    MAIN_ROOT="$(cd "$(dirname "$common")" 2>/dev/null && pwd || echo "$REPO_DIR")"
fi

default_ref="$(git -C "$REPO_DIR" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null || true)"
if [[ -z "$default_ref" ]]; then
    for cand in origin/main origin/trunk origin/master; do
        if git -C "$REPO_DIR" rev-parse --verify --quiet "$cand" >/dev/null 2>&1; then
            default_ref="$cand"; break
        fi
    done
fi

# changed_files [--added] — the paths the branch's commits change against the default
# branch, one per line, through scripts/changed-paths.sh so a non-ASCII name arrives
# verbatim: git's quoted form ("\320\272…") names no file in the tree, and every
# diff-scoped check below would skip it. The helper missing is a violation, not a
# skip — without it those checks would pass vacuously.
changed_files() {
    local p
    while IFS= read -r -d '' p; do printf '%s\n' "$p"; done \
        < <(bash "$INSTANCE_DIR/scripts/changed-paths.sh" --committed "$@" "$REPO_DIR" "$default_ref")
}
if [[ -n "$default_ref" && ! -f "$INSTANCE_DIR/scripts/changed-paths.sh" ]]; then
    record "missing scripts/changed-paths.sh — the diff-scoped checks read the changed paths through it"
    default_ref=""
fi
if [[ -n "$default_ref" ]] && ! paths_err="$(bash "$INSTANCE_DIR/scripts/changed-paths.sh" --committed "$REPO_DIR" "$default_ref" 2>&1 >/dev/null)"; then
    record "the checks on what the branch changes did not run — $paths_err"
    default_ref=""
fi

# added_lines <path> — the lines the branch's commits add to <path>, each as
# "<line number>:<text>", read off a zero-context diff against the default branch.
# A check reading these refuses only what a branch writes: a line already on the
# default branch is grandfathered even when the branch edits its file. Git's own diff,
# whatever external tool or textconv filter the reader's git config names.
added_lines() {
    git -C "$REPO_DIR" -c core.quotePath=false diff --no-color --no-ext-diff --no-textconv -U0 "$default_ref...HEAD" -- ":(literal)$1" 2>/dev/null \
    | awk '/^@@ /              { n = $3; sub(/^\+/, "", n); sub(/,.*/, "", n); n += 0; hunk = 1; next }
           /^\+\+\+ / && !hunk { next }
           /^\+/               { printf "%d:%s\n", n, substr($0, 2); n++; next }'
}

# ---------------------------------------------------------------------------
# Portability — machine-specific absolute paths, at any scope. A /Users/<someone>/ or
# /home/<someone>/ path breaks on every other machine and names a local account;
# `~/…` or an env var says the same thing portably (AGENTS.md § Conventions). Every
# scope is held to this alike — a scope's type matters only to the connector. Scoped
# to files changed against the default branch: pre-existing paths are grandfathered,
# and only newly introduced ones block the push. Exempt: _raw/ source captures, and
# any directory holding a Dockerfile — a path inside a
# container image is fixed by the image, not by the machine. Placeholder forms like
# /Users/<name>/ don't match, since "<" is not a path character.
#
# The leading boundary keeps the pattern off the tail of a RELATIVE path whose
# second-to-last segment is literally "home" or "Users" — an ordinary directory
# name, as in `src/components/home/sidebar.tsx`.
# ---------------------------------------------------------------------------

if [[ -n "$default_ref" ]]; then
    while IFS= read -r f; do
        [[ -z "$f" ]] && continue
        case "$f" in */_raw/*|tmp/*) continue ;; esac
        [[ -f "$REPO_DIR/$f" ]] || continue
        [[ -f "$REPO_DIR/$(dirname "$f")/Dockerfile" ]] && continue
        while IFS= read -r hit; do
            [[ -z "$hit" ]] && continue
            record "machine-specific absolute path — write ~/…, a relative path, or an env var (AGENTS.md § Conventions): $f:${hit%%:*}"
        done < <(grep -InE '(^|[^A-Za-z0-9._/~-])/(Users|home)/[A-Za-z0-9._-]+/' "$REPO_DIR/$f" 2>/dev/null | head -5)
    done < <(changed_files)
fi

# ---------------------------------------------------------------------------
# Shell syntax — a script that does not parse fails only when something runs it,
# which for a rarely-run script or a test stub can be long after the change that
# broke it. `bash -n` parses without executing. Diff-scoped like the path check
# above: a script's syntax changes only when it is edited, and parsing costs a
# process per script. A script is recognised by its shebang as well as its
# extension, so an extensionless command stub is covered, and a file whose
# shebang names another shell is left alone rather than misjudged.
# ---------------------------------------------------------------------------

if [[ -n "$default_ref" ]]; then
    _shell_shebang='^#!.*[/[:space:]](ba)?sh([[:space:]]|$)'
    while IFS= read -r f; do
        [[ -z "$f" ]] && continue
        case "$f" in */_raw/*|tmp/*) continue ;; esac
        [[ -f "$REPO_DIR/$f" && ! -L "$REPO_DIR/$f" ]] || continue
        shebang="$(head -n 1 "$REPO_DIR/$f" 2>/dev/null)"
        if [[ "$shebang" == '#!'* ]]; then
            [[ "$shebang" =~ $_shell_shebang ]] || continue
        else
            [[ "$f" == *.sh ]] || continue    # no shebang: only a .sh is known to be shell
        fi
        err="$(bash -n "$REPO_DIR/$f" 2>&1)" && continue
        first="$(printf '%s\n' "$err" | head -n 1)"
        line="$(sed -nE 's/^.*: line ([0-9]+): .*$/\1/p' <<<"$first")"
        record "shell syntax error in $f:${line:-?} — ${first#*: line *: }"
    done < <(changed_files)
fi

# ---------------------------------------------------------------------------
# Python syntax — the same gap as shell, closed the same way and diff-scoped
# alike. Changed files are compiled in one python3 process with compile(), which
# also catches what a parse alone lets through (a `return` outside a function)
# and writes no bytecode. A file is Python by its .py or its shebang. It compiles
# under this machine's python3, so syntax newer than that fails here — as the
# script would when run here.
# ---------------------------------------------------------------------------

_py_compile_all() {   # compile each path; print "path:line — message" per failure
    python3 - "$@" <<'PY'
import sys
for path in sys.argv[1:]:
    try:
        with open(path, "rb") as fh:
            compile(fh.read(), path, "exec", dont_inherit=True)
    except SyntaxError as e:
        print(f"{path}:{e.lineno or '?'} — {e.msg}")
    except (OSError, ValueError) as e:
        print(f"{path}:? — {e}")
PY
}

if [[ -n "$default_ref" ]] && command -v python3 >/dev/null 2>&1; then
    _py_shebang='^#!.*[/[:space:]]python[0-9.]*([[:space:]]|$)'
    _py_changed=()
    while IFS= read -r f; do
        [[ -z "$f" ]] && continue
        case "$f" in */_raw/*|tmp/*) continue ;; esac
        [[ -f "$REPO_DIR/$f" && ! -L "$REPO_DIR/$f" ]] || continue
        if [[ "$f" != *.py ]]; then
            [[ "$(head -n 1 "$REPO_DIR/$f" 2>/dev/null)" =~ $_py_shebang ]] || continue
        fi
        _py_changed+=("$f")
    done < <(changed_files)
    if [[ ${#_py_changed[@]} -gt 0 ]]; then
        while IFS= read -r hit; do
            [[ -n "$hit" ]] && record "python syntax error in $hit"
        done < <(cd "$REPO_DIR" && _py_compile_all ${_py_changed[@]+"${_py_changed[@]}"})
    fi
fi

# ---------------------------------------------------------------------------
# Links escaping the repository — a relative markdown link whose target climbs
# above the repo root breaks in every other clone, and from a checkout mounted in
# another instance (its src/<name>/) it reaches into that instance, which a mount
# never references (knowledge/exobrain/mounts.md). Diff-scoped like the path
# check above; _raw/ exempt.
#
# Links into a workspace — a workspace is point-in-time, so a surface that must
# stay current (a knowledge domain, a skill, a spec, a tool doc) cites one in prose
# as provenance, never by link (AGENTS.md § Content; knowledge/exobrain/entities.md
# § Promote, don't link). A link from a file outside workspaces/ into a dated
# workspace (workspaces/YYYY/…) is refused in the lines a branch adds; a link to
# workspaces/README.md, the guide, passes. A record cites a workspace by design, so
# TIMELINE.md and a feed card are exempt.
# ---------------------------------------------------------------------------

# link_escapes <repo-relative-file> <relative-target> — true when the target,
# resolved from the file's directory, climbs above the repository root.
link_escapes() {
    local dir depth=0 seg
    dir="$(dirname "$1")"
    [[ "$dir" == "." ]] || depth="$(awk -F/ '{print NF}' <<< "$dir")"
    local IFS=/
    for seg in $2; do
        case "$seg" in
            ""|.) ;;
            ..)   depth=$((depth - 1)); (( depth >= 0 )) || return 0 ;;
            *)    depth=$((depth + 1)) ;;
        esac
    done
    return 1
}

# link_into_workspace <repo-relative-file> <relative-target> — true when a file
# outside workspaces/ links into a dated workspace, the target resolved from the
# file's directory.
link_into_workspace() {
    case "$1" in workspaces/*|tmp/*) return 1 ;; esac
    local dir resolved="" seg
    dir="$(dirname "$1")"; [[ "$dir" == "." ]] && dir=""
    local IFS=/
    for seg in $dir $2; do
        case "$seg" in
            ""|.) ;;
            ..)   if [[ "$resolved" == */* ]]; then resolved="${resolved%/*}"; else resolved=""; fi ;;
            *)    resolved="${resolved:+$resolved/}$seg" ;;
        esac
    done
    [[ "$resolved" =~ ^workspaces/[0-9]{4}/ ]]
}

if [[ -n "$default_ref" ]]; then
    while IFS= read -r f; do
        [[ "$f" == *.md ]] || continue
        case "$f" in _raw/*|*/_raw/*|tmp/*) continue ;; esac
        [[ -f "$REPO_DIR/$f" ]] || continue
        while IFS= read -r hit; do
            [[ -n "$hit" ]] || continue
            target="${hit#*:](}"; target="${target%%#*}"
            case "$target" in ""|*://*|mailto:*|/*|"~"*) continue ;; esac
            if link_escapes "$f" "$target"; then
                record "relative link escapes the repository — link inside it, or name the other repository (knowledge/exobrain/mounts.md): $f:${hit%%:*}"
            fi
        done < <(grep -noE '\]\([^)[:space:]]+' "$REPO_DIR/$f" 2>/dev/null)
        case "$f" in TIMELINE.md|*/TIMELINE.md|seed/feed/*) continue ;; esac
        while IFS= read -r hit; do
            [[ -n "$hit" ]] || continue
            while IFS= read -r target; do
                target="${target#](}"; target="${target%%#*}"
                case "$target" in ""|*://*|mailto:*|/*|"~"*) continue ;; esac
                if link_into_workspace "$f" "$target"; then
                    record "link into a workspace from a surface that must stay current — promote what is durable, and cite the workspace in prose as provenance (AGENTS.md § Content; knowledge/exobrain/entities.md § Promote, don't link): $f:${hit%%:*}"
                fi
            done < <(grep -oE '\]\([^)[:space:]]+' <<< "${hit#*:}")
        done < <(added_lines "$f")
    done < <(changed_files)
fi

# ---------------------------------------------------------------------------
# Mount citations — a file in a mount is cited as <mount>:<path> (never linked, since
# the checkout's location differs per machine), so nothing else keeps such a
# citation resolving. In changed markdown, each citation of a declared mount is
# resolved in that mount's checkout when this machine enables it; otherwise the
# citation is left unchecked and the count is noted. Diff-scoped; _raw/ exempt.
# ---------------------------------------------------------------------------

if [[ -n "$default_ref" && -f "$INSTANCE_DIR/scripts/skills-registry.sh" ]] \
   && ( source "$INSTANCE_DIR/scripts/skills-registry.sh" && mounts_declared "$REPO_DIR" ); then
    # shellcheck source=skills-registry.sh
    source "$INSTANCE_DIR/scripts/skills-registry.sh"
    _cite_unchecked=0
    _changed_md="$(changed_files | grep -E '\.md$' | grep -vE '(^|/)_raw/|^tmp/' || true)"
    while IFS=$'\x1f' read -r m_name _; do
        [[ -n "$m_name" ]] && mount_name_ok "$m_name" || continue
        m_dir=""
        if mount_enabled "$REPO_DIR" "$m_name"; then
            m_dir="$(mount_dir "$REPO_DIR" "$m_name")"
            [[ -d "$m_dir" ]] || m_dir=""
        fi
        while IFS= read -r f; do
            [[ -n "$f" && -f "$REPO_DIR/$f" ]] || continue
            while IFS= read -r hit; do
                [[ -n "$hit" ]] || continue
                target="${hit#*:}"; target="${target#*"$m_name":}"
                target="${target%.}"
                if [[ -z "$m_dir" ]]; then _cite_unchecked=$((_cite_unchecked + 1)); continue; fi
                [[ -e "$m_dir/$target" ]] || \
                    record "mount citation names a file the mount's checkout does not have (knowledge/exobrain/mounts.md): $f:${hit%%:*} — $m_name:$target"
            done < <(grep -noE "(^|[^A-Za-z0-9_/.-])${m_name}:(knowledge|workspaces|README\.md)[A-Za-z0-9_./-]*" "$REPO_DIR/$f" 2>/dev/null \
                     | sed -E "s/^([0-9]+):[^A-Za-z0-9_\/.-]?/\1:/")
        done <<< "$_changed_md"
    done < <(mounts_list "$REPO_DIR")
    if (( _cite_unchecked > 0 )) && ! $QUIET; then
        echo "note: $_cite_unchecked mount citation(s) not checked — the mount is not enabled on this machine"
    fi
fi

# ---------------------------------------------------------------------------
# Open questions — a knowledge domain keeps no list of what is unknown or disputed
# (knowledge/exobrain/authoring.md § Gaps and conflicts): a branch adds no line to
# an open-questions.md outside workspaces/, and creates none. Deleting an item
# passes, and a blank line added counts for nothing.
# ---------------------------------------------------------------------------
if [[ -n "$default_ref" ]]; then
    while IFS= read -r f; do
        [[ "${f##*/}" == "open-questions.md" ]] || continue
        case "$f" in workspaces/*|tmp/*|_raw/*|*/_raw/*) continue ;; esac
        [[ -f "$REPO_DIR/$f" ]] || continue
        n_parked="$(added_lines "$f" | grep -cvE '^[0-9]+:[[:space:]]*$' || true)"
        if (( n_parked > 0 )); then
            record "$n_parked line(s) added to an open-questions file — settle it in the pages (knowledge/exobrain/authoring.md § Gaps and conflicts): $f"
        fi
    done < <(changed_files)
fi

# ---------------------------------------------------------------------------
# Broken links — a relative Markdown link whose target is no file of the
# repository, read over the whole tree in one process by scripts/broken-links.py:
# a link breaks most often when its target moves or goes, in a file the branch
# never touched. Its header says what it does not read and what it does not judge.
# Skipped without the script (a --repo checkout validated from an instance that lacks
# it). Without python3 this check and every other one it runs is reported as not run.
# ---------------------------------------------------------------------------
if ! python3 -c '' >/dev/null 2>&1; then
    record "python3 does not run here — the checks on links, statement IDs, removed names, section references, Python syntax, scheduled jobs and the security ledger did not run; install it"
elif [[ -f "$INSTANCE_DIR/scripts/broken-links.py" ]]; then
    record_hits "broken link — its target is no file of the repository; correct the path, or drop the link when the target is gone: " \
        < <(hits_of "the broken-link check" python3 -I "$INSTANCE_DIR/scripts/broken-links.py" "$REPO_DIR")
fi

# ---------------------------------------------------------------------------
# Statement IDs — an ID that two statements of the knowledge domains carry, or a
# pointer to an ID that no statement carries, read over every domain in one process by
# scripts/statement-ids.py, whose header says what it reads. Skipped without the
# script.
# ---------------------------------------------------------------------------
if command -v python3 >/dev/null 2>&1 && [[ -f "$INSTANCE_DIR/scripts/statement-ids.py" && -d "$REPO_DIR/knowledge" ]]; then
    record_hits "statement ID — " < <(hits_of "the statement ID check" python3 -I "$INSTANCE_DIR/scripts/statement-ids.py" check "$REPO_DIR")
fi

# ---------------------------------------------------------------------------
# Names left behind — a path or a name the branch's commits delete or rename, still
# mentioned somewhere in the tree: a skill that says to run the removed one, a
# test's cover list, a registry row. A link check sees links, not mentions.
# scripts/dangling-names.py's header says which names it looks for, what it does not
# read, and how a line records a removal on purpose. Skipped without the script.
# ---------------------------------------------------------------------------
if [[ -n "$default_ref" ]] && command -v python3 >/dev/null 2>&1 && [[ -f "$INSTANCE_DIR/scripts/dangling-names.py" ]]; then
    record_hits "still names what this branch deletes or renames — update the mention, drop it, or say on that line that the thing is gone: " \
        < <(hits_of "the check for names left behind" python3 -I "$INSTANCE_DIR/scripts/dangling-names.py" "$REPO_DIR" "$default_ref")
fi

# ---------------------------------------------------------------------------
# Auto-loaded spec budget — every word of an AGENTS.md or agent sidecar (CLAUDE.md,
# CODEX.md, OPENCLAW.md) loads into every session of its scope, so a changed one is
# held to a word budget (knowledge/exobrain/writing.md § Specs).
# The budget is scopes.json's `budgets` block (knowledge/exobrain/scopes.md §
# Budgets): spec_words_for.<path> for one file, else spec_words_root at the repo
# root and spec_words at any other scope, else the defaults below. The refusal
# names the budget and what set it. Diff-scoped: a file already over its budget is
# refused only when a branch changes it.
# ---------------------------------------------------------------------------

SPEC_WORDS_ROOT_DEFAULT=1500
SPEC_WORDS_DEFAULT=400

# budget_setting <key> [<path>] — scopes.json's .budgets.<key>, or the entry for
# <path> under it, when that is a number; nothing otherwise.
budget_setting() {
    [[ -f "$REPO_DIR/scopes.json" ]] || return 0
    jq -r --arg k "$1" --arg p "${2:-}" \
        '.budgets[$k] // empty | if $p != "" then (objects | .[$p]) else . end | numbers' \
        "$REPO_DIR/scopes.json" 2>/dev/null
}

if [[ -n "$default_ref" ]]; then
    while IFS= read -r f; do
        case "${f##*/}" in AGENTS.md|CLAUDE.md|CODEX.md|OPENCLAW.md) ;; *) continue ;; esac
        case "$f" in knowledge/*|workspaces/*|tmp/*|*/_raw/*) continue ;; esac
        [[ -f "$REPO_DIR/$f" ]] || continue
        if [[ "$f" == */* ]]; then spec_key=spec_words; spec_budget=$SPEC_WORDS_DEFAULT
        else spec_key=spec_words_root; spec_budget=$SPEC_WORDS_ROOT_DEFAULT; fi
        spec_set="$(budget_setting spec_words_for "$f")"
        if [[ -n "$spec_set" ]]; then
            spec_budget="$spec_set"; spec_where="budgets.spec_words_for in scopes.json"
        else
            spec_set="$(budget_setting "$spec_key")"
            if [[ -n "$spec_set" ]]; then
                spec_budget="$spec_set"; spec_where="budgets.$spec_key in scopes.json"
            else
                spec_where="the default; scopes.json's budgets.$spec_key, or budgets.spec_words_for for this file, sets another"
            fi
        fi
        spec_words="$(wc -w < "$REPO_DIR/$f" | tr -d ' ')"
        (( spec_words > ${spec_budget%.*} )) && \
            record "auto-loaded spec over budget: $f is $spec_words words, budget $spec_budget ($spec_where) — keep the rule, move the depth to a doc read on demand (knowledge/exobrain/writing.md § Specs)"
    done < <(changed_files)
fi

# ---------------------------------------------------------------------------
# Cross-references, knobs and timeline rows — three slips a hand review keeps
# finding, refused in the lines a branch adds to a markdown file:
#   - a `§ Heading` right after a file's name that names no heading or bold label
#     of that file (scripts/section-refs.py reads the forms and resolves the path;
#     one that resolves to no file is left unchecked);
#   - a knob's numeric default beside its EXOBRAIN_* name — the script
#     that reads the variable owns the number, and a copy in a doc drifts from it
#     (knowledge/exobrain/authoring.md § Don't duplicate drift-prone facts);
#     NAME=value, a usage, passes;
#   - a TIMELINE.md row carrying a merge commit's subject — the row summarizes the
#     change (knowledge/exobrain/domains.md § Timeline tracking).
# Exempt: _raw/, tmp/, test fixtures; for the first two also what records what was —
# workspaces/, feed cards, an instance's adopted-feed.md.
# ---------------------------------------------------------------------------

if [[ -n "$default_ref" ]]; then
    _section_refs=0
    command -v python3 >/dev/null 2>&1 && [[ -f "$INSTANCE_DIR/scripts/section-refs.py" ]] && _section_refs=1
    _knob_re='EXOBRAIN_[A-Z0-9_]+`? ?(\( ?(defaults?:? (to |of |is )?)?[0-9]+|, [0-9]+[,) ]|,? defaults? (to |of |is )?[0-9]+)'
    _merge_row_re='^[0-9]+:\| [0-9]{4}-[0-9]{2}-[0-9]{2} \| [^|]* \| Merge (branch|pull request|remote-tracking branch) '
    while IFS= read -r f; do
        [[ "$f" == *.md ]] || continue
        case "$f" in _raw/*|*/_raw/*|tmp/*|tests/*|*/tests/*|*/fixtures/*) continue ;; esac
        [[ -f "$REPO_DIR/$f" ]] || continue
        if [[ "${f##*/}" == TIMELINE.md ]]; then
            while IFS= read -r hit; do
                [[ -n "$hit" ]] && record "timeline row carries a merge commit's subject — the row summarizes the change (knowledge/exobrain/domains.md § Timeline tracking): $f:${hit%%:*}"
            done < <(added_lines "$f" | grep -E "$_merge_row_re")
            continue
        fi
        case "$f" in workspaces/*|seed/feed/*|adopted-feed.md) continue ;; esac
        while IFS= read -r hit; do
            [[ -n "$hit" ]] && record "a knob's default beside its name — the script reading the variable owns the number; name the knob, not its value (knowledge/exobrain/authoring.md § Don't duplicate drift-prone facts): $f:${hit%%:*}"
        done < <(added_lines "$f" | grep -E "$_knob_re")
        (( _section_refs )) || continue
        while IFS= read -r hit; do
            [[ -n "$hit" ]] && record "section reference names no heading of its file — repoint the § at a heading or bold label of that file, or drop it: $f:$hit"
        done < <(added_lines "$f" | python3 "$INSTANCE_DIR/scripts/section-refs.py" "$REPO_DIR" "$f")
    done < <(changed_files)
fi

# ---------------------------------------------------------------------------
# Email addresses — a list of people is raw data: it stays in the system that
# holds it, and the exobrain names a person by an ID or the record that holds
# their case (knowledge/exobrain/entities.md § Synthesized, not raw). A branch that
# adds more than EXOBRAIN_OUTSIDE_ADDRESS_MAX distinct addresses to one file is
# refused, counted on the lines it adds. Not counted: the domains reserved for
# examples and tests (example.com/.org/.net, .example, .test, .invalid, localhost)
# — what a fixture uses — role mailboxes (noreply@, postmaster@, …), look-alikes
# that are no address (icon@2x.png), and the exobrain's own domains and their
# subdomains, listed space-separated in EXOBRAIN_OWN_MAIL_DOMAINS (empty unless
# set). Diff-scoped, so a file already holding addresses is grandfathered; no tree
# is exempt, _raw/ and workspaces/ included.
# ---------------------------------------------------------------------------

OUTSIDE_ADDRESS_MAX="${EXOBRAIN_OUTSIDE_ADDRESS_MAX:-5}"
_own_mail_re='^$'
_own_mail_domains="${EXOBRAIN_OWN_MAIL_DOMAINS:-}"
if [[ -n "${_own_mail_domains// /}" ]]; then
    _own_mail_re="@([a-z0-9-]+\\.)*($(tr '[:upper:]' '[:lower:]' <<< "$_own_mail_domains" \
        | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/[[:space:]]\{1,\}/|/g' -e 's/\./\\./g'))\$"
fi

# outside_addresses — the distinct counted addresses in the text on stdin, lowercased.
outside_addresses() {
    grep -oE '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}' \
        | tr '[:upper:]' '[:lower:]' | sort -u \
        | grep -vE '@(example\.(com|org|net)|([a-z0-9-]+\.)*(example|test|invalid|localhost))$' \
        | grep -vE '\.(png|jpe?g|gif|svg|webp|ico|css|js|ts|json|md|py|sh|html?)$' \
        | grep -vE '^(noreply|no-reply|donotreply|do-not-reply|mailer-daemon|postmaster|hostmaster|webmaster|abuse|security|privacy|support|help|info|hello|admin|git|notifications?)@' \
        | grep -vE "$_own_mail_re"
}

if [[ -n "$default_ref" ]]; then
    if ! [[ "$OUTSIDE_ADDRESS_MAX" =~ ^[0-9]+$ ]]; then
        record "EXOBRAIN_OUTSIDE_ADDRESS_MAX is '$OUTSIDE_ADDRESS_MAX', not a whole number"
    else
        while IFS= read -r f; do
            [[ -n "$f" && -f "$REPO_DIR/$f" ]] || continue
            n_addr="$(added_lines "$f" | outside_addresses | wc -l | tr -d ' ')"
            if (( n_addr > OUTSIDE_ADDRESS_MAX )); then
                record "$n_addr email addresses added to one file (more than $OUTSIDE_ADDRESS_MAX) — a list of people is raw data: keep it in its own system and name a person by ID or record (knowledge/exobrain/entities.md § Synthesized, not raw): $f"
            fi
        done < <(changed_files)
    fi
fi

# ---------------------------------------------------------------------------
# Index rows — each optional skill, tool doc, and domain gets one row in the
# auto-loaded indexes, cut at INDEX_ROW_WORDS (skills-registry.sh § Index rows),
# and a cut drops whatever stood past it. So a row a branch writes fits whole: a
# skill's `summary:` (counted whole) or else the first sentence of its
# description, for a skill any skills.json lists as optional; the first sentence
# of a tool doc's opening paragraph; the first sentence of a domain README's
# `summary:` or of a held domain's description in mounts.json. Scoped to rows the
# branch changes, so a row that already overflowed is refused only once
# rewritten. Skipped under --repo: a mount's own READMEs reach no index.
# ---------------------------------------------------------------------------

if [[ -n "$default_ref" && "$REPO_DIR" == "$INSTANCE_DIR" && -f "$INSTANCE_DIR/scripts/skills-registry.sh" ]]; then
    # shellcheck source=skills-registry.sh
    source "$INSTANCE_DIR/scripts/skills-registry.sh"
    _row_base="$(git -C "$REPO_DIR" merge-base "$default_ref" HEAD 2>/dev/null || true)"
    _row_tmp="$(mktemp)"
    # Every "<home-scope>\t<name>" some skills.json makes optional: a declaration by
    # the scope it sits in, an override by its `from`.
    _row_optional="$(cd "$REPO_DIR" && git ls-files -- 'skills.json' '*/skills.json' 2>/dev/null | while IFS= read -r _sj; do
        _sc="$(dirname "$_sj")"; [[ "$_sc" == "." ]] && _sc=global
        jq -r --arg sc "$_sc" '.skills[]? | select(.tier == "optional")
            | [(if has("from") and .from != null then .from else $sc end), .name] | @tsv' "$_sj" 2>/dev/null
    done)"
    while IFS= read -r f; do
        [[ -n "$f" && -f "$REPO_DIR/$f" ]] || continue
        case "$f" in workspaces/*|tmp/*|*/_raw/*) continue ;; esac
        _row_kind=""
        if [[ "$f" =~ ^knowledge/[^/]+/README\.md$ ]]; then
            _row_kind=domain; _row_fix="shorten the first sentence of the README's \`summary:\`"
        elif [[ "$f" =~ ^(.*/)?tools/([^/]+)\.md$ ]]; then
            [[ "${BASH_REMATCH[2]}" == README || "${BASH_REMATCH[2]}" == example-tool ]] && continue
            _row_kind=tool; _row_fix="shorten the doc's first sentence and carry the detail in the next one"
        elif [[ "$f" =~ ^(.*/)?skills/([^/]+)/SKILL\.md$ ]]; then
            _sc="${BASH_REMATCH[1]%/}"; [[ -n "$_sc" ]] || _sc=global
            grep -qxF "$_sc"$'\t'"${BASH_REMATCH[2]}" <<< "$_row_optional" || continue
            _row_kind=skill; _row_fix="give the skill a \`summary:\` frontmatter line that fits"
        else
            continue
        fi
        _row_now="$(index_row_text "$_row_kind" "$REPO_DIR/$f")"
        _row_old=""
        if [[ -n "$_row_base" ]] && git -C "$REPO_DIR" show "$_row_base:$f" > "$_row_tmp" 2>/dev/null; then
            _row_old="$(index_row_text "$_row_kind" "$_row_tmp")"
        fi
        [[ "$_row_now" == "$_row_old" ]] && continue
        _row_over="$(index_row_overflow "$_row_now")"
        [[ -z "$_row_over" ]] || record "index row would be cut: $f — it runs $_row_over words and the index holds $INDEX_ROW_WORDS; $_row_fix (knowledge/exobrain/skills.md § Index rows)"
    done < <(changed_files)
    if [[ -f "$REPO_DIR/mounts.json" ]] && changed_files | grep -qx 'mounts.json'; then
        _holds_jq='(.mounts // [])[]? | .name as $m | (.holds // {}) | objects | to_entries[] | [$m, .key, (.value | tostring)] | @tsv'
        _holds_old=""
        if [[ -n "$_row_base" ]] && git -C "$REPO_DIR" show "$_row_base:mounts.json" > "$_row_tmp" 2>/dev/null; then
            _holds_old="$(jq -r "$_holds_jq" "$_row_tmp" 2>/dev/null || true)"
        fi
        while IFS=$'\t' read -r _m _d _desc; do
            [[ -n "$_m" ]] || continue
            grep -qxF "$_m"$'\t'"$_d"$'\t'"$_desc" <<< "$_holds_old" && continue
            _row_over="$(index_row_overflow "$(index_first_sentence "$_desc")")"
            [[ -z "$_row_over" ]] || record "index row would be cut: mounts.json — mount '$_m' holds '$_d' with a description that runs $_row_over words and the index holds $INDEX_ROW_WORDS; shorten its first sentence (knowledge/exobrain/skills.md § Index rows)"
        done < <(jq -r "$_holds_jq" "$REPO_DIR/mounts.json" 2>/dev/null || true)
    fi
    rm -f "$_row_tmp"
fi

# ---------------------------------------------------------------------------
# Raw data — the exobrain holds what was made from data; the data stays in its own
# system or the person's file store (knowledge/exobrain/entities.md § Synthesized, not raw). A file
# in an unambiguously raw format newly ADDED under knowledge/ or workspaces/ is
# blocked; files already tracked are left alone. Text formats (CSV, JSON, …) pass,
# being as often derived as raw, and so do PNG, SVG, and GIF, the formats charts
# and recordings of the work itself come in.
# ---------------------------------------------------------------------------

RAW_FORMAT_RE='\.(jpe?g|heic|heif|tiff?|bmp|webp|pdf|docx?|xlsx?|xlsm|pptx?|odt|ods|numbers|pages|key|eml|mbox|msg|ofx|qfx|qbo|ged|zip|7z|rar|tar|gz|tgz|mp3|m4a|wav|flac|ogg|mov|mp4|m4v|avi|mkv)$'
if [[ -n "$default_ref" ]]; then
    while IFS= read -r f; do
        [[ -n "$f" ]] || continue
        case "$f" in knowledge/*|workspaces/*) ;; *) continue ;; esac
        if grep -qiE "$RAW_FORMAT_RE" <<< "$f"; then
            record "raw-format file added — keep raw data in its own system or the person's file store, and link it (knowledge/exobrain/entities.md § Synthesized, not raw): $f"
        fi
    done < <(changed_files --added)
fi

# ---------------------------------------------------------------------------
# Workspaces — two rules of workspaces/README.md, on what a branch adds or changes:
# a workspace it creates, or whose README.md it changes, has a README.md whose
# frontmatter names one of the statuses (§ Lifecycle); and a data file it adds
# stays under EXOBRAIN_WORKSPACE_DATA_MAX_KB unless the workspace's README.md names
# the file, which is how a page says its argument rests on it (knowledge/exobrain/entities.md
# § Synthesized, not raw). Workspaces already on the default branch are left alone until
# their README.md is edited.
# ---------------------------------------------------------------------------

WORKSPACE_DATA_MAX_KB="${EXOBRAIN_WORKSPACE_DATA_MAX_KB:-200}"
WORKSPACE_DATA_RE='\.(json|jsonl|ndjson|csv|tsv|txt|log|xml)$'
WORKSPACE_DIR_RE='^(workspaces/[0-9]{4}/[0-9]{2}/[^/]+)/(.+)$'

# workspace_status <README path> — the frontmatter's status value, or nothing.
workspace_status() {
    awk 'NR == 1 { if ($0 != "---") exit; next }
         /^---[[:space:]]*$/ { exit }
         /^status:/ { v = $0; sub(/^status:[[:space:]]*/, "", v); sub(/[[:space:]]*(#.*)?$/, "", v); print v; exit }' "$1" 2>/dev/null
}

if [[ -n "$default_ref" ]]; then
    ws_seen=$'\n'
    while IFS= read -r f; do
        [[ "$f" =~ $WORKSPACE_DIR_RE ]] || continue
        ws="${BASH_REMATCH[1]}"; rest="${BASH_REMATCH[2]}"
        [[ -d "$REPO_DIR/$ws" ]] || continue
        check=0
        [[ "$rest" == "README.md" ]] && check=1
        if (( ! check )) && [[ "$ws_seen" != *$'\n'"$ws"$'\n'* ]]; then
            git -C "$REPO_DIR" cat-file -e "$default_ref:$ws" 2>/dev/null || check=1
        fi
        [[ "$ws_seen" == *$'\n'"$ws"$'\n'* ]] && (( ! check )) && continue
        if (( check )) && [[ "$ws_seen" != *$'\n'"$ws:checked"$'\n'* ]]; then
            ws_seen+="$ws:checked"$'\n'
            if [[ ! -f "$REPO_DIR/$ws/README.md" ]]; then
                record "workspace without a README.md — every workspace opens with one (workspaces/README.md § The \`README.md\`): $ws"
            else
                st="$(workspace_status "$REPO_DIR/$ws/README.md")"
                case "$st" in
                    active|paused|resolved|auto-closed|archived) ;;
                    "") record "workspace README.md names no status — open it with frontmatter whose status is active, paused, resolved, auto-closed or archived (workspaces/README.md § Lifecycle): $ws/README.md" ;;
                    *)  record "workspace status is not one of active, paused, resolved, auto-closed, archived (workspaces/README.md § Lifecycle): $ws/README.md says '$st'" ;;
                esac
            fi
        fi
        ws_seen+="$ws"$'\n'
    done < <(changed_files)

    while IFS= read -r f; do
        [[ "$f" =~ $WORKSPACE_DIR_RE ]] || continue
        ws="${BASH_REMATCH[1]}"; rest="${BASH_REMATCH[2]}"
        grep -qiE "$WORKSPACE_DATA_RE" <<< "$f" || continue
        [[ -f "$REPO_DIR/$f" ]] || continue
        kb=$(( ( $(wc -c < "$REPO_DIR/$f") + 1023 ) / 1024 ))
        (( kb > WORKSPACE_DATA_MAX_KB )) || continue
        if [[ -f "$REPO_DIR/$ws/README.md" ]] && { grep -qF -- "$rest" "$REPO_DIR/$ws/README.md" || grep -qF -- "${f##*/}" "$REPO_DIR/$ws/README.md"; }; then
            continue
        fi
        record "large data file added to a workspace (${kb} KB) — keep the query or script and the conclusion, not the output; when a page rests on the file itself, name it in the workspace's README.md (knowledge/exobrain/entities.md § Synthesized, not raw): $f"
    done < <(changed_files --added)
fi

# ---------------------------------------------------------------------------
# Secrets — gitleaks over the commits the branch adds against the default branch
# (AGENTS.md § Security: never commit secrets), with the checkout's .gitleaks.toml,
# else this instance's (a mount's worktree has none). Diff-scoped like the checks
# above, so the history is grandfathered; a line that is secret-shaped by design
# carries an inline `gitleaks:allow`. A violation names the rule, file, line and
# commit — never the match. Not installed → a note, no violation (`brew install
# gitleaks`); installed but failing → a violation, since a scan that silently did
# not happen is the gap this check closes.
# ---------------------------------------------------------------------------

if [[ -n "$default_ref" ]]; then
    if ! command -v gitleaks >/dev/null 2>&1; then
        $QUIET || echo "note: gitleaks not installed — commits not scanned for secrets (brew install gitleaks)"
    else
        _gl_cfg="$REPO_DIR/.gitleaks.toml"; [[ -f "$_gl_cfg" ]] || _gl_cfg="$INSTANCE_DIR/.gitleaks.toml"
        _gl_cfg_args=(); [[ -f "$_gl_cfg" ]] && _gl_cfg_args=(--config "$_gl_cfg")
        _gl_report="$(mktemp)"
        gitleaks git ${_gl_cfg_args[@]+"${_gl_cfg_args[@]}"} --log-opts="$default_ref..HEAD" --redact --no-banner \
            --report-format json --report-path "$_gl_report" "$REPO_DIR" >/dev/null 2>&1
        _gl_rc=$?
        if (( _gl_rc == 0 )); then
            :
        elif (( _gl_rc == 1 )) && [[ -s "$_gl_report" ]] && command -v python3 >/dev/null 2>&1; then
            while IFS= read -r hit; do
                [[ -n "$hit" ]] && record "possible secret in an outgoing commit — rotate it and rewrite the unpushed commit, or mark a value that is secret-shaped by design with an inline gitleaks:allow (AGENTS.md § Security): $hit"
            done < <(python3 - "$_gl_report" <<'PY'
import json, sys
for f in json.load(open(sys.argv[1])):
    print(f"{f.get('File')}:{f.get('StartLine')} — {f.get('Description') or f.get('RuleID')} ({f.get('RuleID')}), commit {str(f.get('Commit'))[:8]}")
PY
)
        elif (( _gl_rc == 1 )); then
            record "possible secret in an outgoing commit — run: gitleaks git --log-opts=\"$default_ref..HEAD\" --redact"
        else
            record "gitleaks could not scan the outgoing commits (exit $_gl_rc) — fix the install, or run it by hand: gitleaks git --log-opts=\"$default_ref..HEAD\" --redact"
        fi
        rm -f "$_gl_report"
    fi
fi

# ---------------------------------------------------------------------------
# Agent-neutral history (CLAUDE.md § Git history hygiene, feed card 0024) —
# outgoing commit messages carry no agent attribution. The commit-msg hook strips
# it at commit time; this catches a commit that bypassed the hook. Line-anchored
# so a rule *describing* the forbidden footer inline doesn't false-positive.
# ---------------------------------------------------------------------------

# Kept identical to the one in strip-agent-attribution.sh (the unit suite checks).
AGENT_ATTRIBUTION_RE='^(co-authored-by:[[:space:]]*(claude|codex|openclaw)|(🤖[[:space:]]*)?generated with[[:space:]]+\[?(claude|codex|openclaw))'
if [[ -n "$default_ref" ]]; then
    while IFS= read -r hit; do
        [[ -z "$hit" ]] && continue
        record "agent attribution in outgoing commit message: $hit"
    done < <(git -C "$REPO_DIR" log --format='%s%n%b' "$default_ref..HEAD" 2>/dev/null \
             | grep -i -E "$AGENT_ATTRIBUTION_RE" | head -10)
fi

# ---------------------------------------------------------------------------
# Scope validator hooks — a connected scope extends validation by carrying a
# same-named hook at <scope>/scripts/validate-exobrain.sh. The chain is the
# connected leaves (.exobrain.json) plus their AGENTS.md-bearing ancestors and
# the auto-joined seed scope, resolved by the registry's build_scope_chain;
# the global scope is this script itself and is skipped. Each hook runs with
# the checkout under validation as $1; a non-zero exit records its output as
# violations. Gitignored scopes (local/) exist only in the main checkout —
# a worktree carries neither their AGENTS.md (so the chain is the union of
# both roots' chains) nor their hook (so hook paths fall back to the main
# checkout). No registry, no config, or no hooks → nothing runs (degrades
# open).
# ---------------------------------------------------------------------------

if [[ -f "$REPO_DIR/scripts/skills-registry.sh" ]]; then
    # shellcheck source=skills-registry.sh
    source "$REPO_DIR/scripts/skills-registry.sh"

    leaves=()
    for cfg in "$REPO_DIR/.exobrain.json" "$MAIN_ROOT/.exobrain.json"; do
        if [[ -f "$cfg" ]]; then
            while IFS= read -r l; do
                [[ -n "$l" ]] && leaves+=("$l")
            done < <(jq -r '(.connected_scopes // []) | .[]' "$cfg" 2>/dev/null)
            break
        fi
    done

    while IFS= read -r scope; do
        [[ -z "$scope" || "$scope" == "global" ]] && continue
        hook=""
        for cand in "$REPO_DIR/$scope/scripts/validate-exobrain.sh" \
                    "$MAIN_ROOT/$scope/scripts/validate-exobrain.sh"; do
            [[ -e "$cand" ]] && { hook="$cand"; break; }
        done
        if [[ -n "$hook" && ! -x "$hook" ]]; then
            record "scope hook ($scope) did not run — it is not executable: chmod +x ${hook#"$MAIN_ROOT"/}"
            continue
        fi
        [[ -z "$hook" ]] && continue
        hook_output="$("$hook" "$REPO_DIR" 2>&1)"
        hook_status=$?
        if [[ $hook_status -ne 0 ]]; then
            record "scope hook ($scope) reported:"
            while IFS= read -r line; do
                [[ -n "$line" ]] && record "  $line"
            done <<<"$hook_output"
        fi
    done < <(
        {
            build_scope_chain "$REPO_DIR" ${leaves[@]+"${leaves[@]}"}
            if [[ "$MAIN_ROOT" != "$REPO_DIR" ]]; then
                build_scope_chain "$MAIN_ROOT" ${leaves[@]+"${leaves[@]}"}
            fi
        } | sort -u
    )
fi

# ---------------------------------------------------------------------------
# Skills registry — delegate to existing scripts/skills-validate.sh
# ---------------------------------------------------------------------------

if [[ -x "$REPO_DIR/scripts/skills-validate.sh" ]]; then
    skills_output="$("$REPO_DIR/scripts/skills-validate.sh" 2>&1)"
    skills_status=$?
    if [[ $skills_status -ne 0 ]]; then
        record "skills-validate.sh failed:"
        while IFS= read -r line; do
            record "  $line"
        done <<<"$skills_output"
    fi
fi

# ---------------------------------------------------------------------------
# Cron registries — delegate to openclaw-cron-sync.py --check (no gateway)
# ---------------------------------------------------------------------------

if [[ -x "$REPO_DIR/scripts/openclaw-cron-sync.py" ]] && command -v python3 >/dev/null 2>&1; then
    crons_output="$("$REPO_DIR/scripts/openclaw-cron-sync.py" --check 2>&1)"
    crons_status=$?
    if [[ $crons_status -ne 0 ]]; then
        record "openclaw-cron-sync.py --check failed:"
        while IFS= read -r line; do
            record "  $line"
        done <<<"$crons_output"
    fi
fi

# ---------------------------------------------------------------------------
# Security findings — the ledger is local: no tracked security.json is allowed;
# the local file's shape is delegated to security-findings.py --check
# ---------------------------------------------------------------------------

while IFS= read -r tracked; do
    [[ -n "$tracked" ]] && record "tracked security findings registry: $tracked — the ledger is the gitignored local/security.json (knowledge/exobrain/security.md § The ledger); move its findings there and remove the file from git"
done < <(git -C "$REPO_DIR" ls-files -- security.json '*/security.json' 2>/dev/null)

if [[ -x "$REPO_DIR/scripts/security-findings.py" ]] && command -v python3 >/dev/null 2>&1; then
    security_output="$("$REPO_DIR/scripts/security-findings.py" --check 2>&1)"
    security_status=$?
    if [[ $security_status -ne 0 ]]; then
        record "security-findings.py --check failed:"
        while IFS= read -r line; do
            record "  $line"
        done <<<"$security_output"
    fi
fi

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------

if [[ ${#VIOLATIONS[@]} -eq 0 ]]; then
    $QUIET || echo "exobrain validation: clean (0 violations)"
    exit 0
fi

if ! $QUIET; then
    echo "exobrain validation: ${#VIOLATIONS[@]} violation(s):"
    for v in ${VIOLATIONS[@]+"${VIOLATIONS[@]}"}; do
        echo "  - $v"
    done
    echo ""
    echo "See AGENTS.md § Conventions and knowledge/exobrain/writing.md § Names for the naming and scope rules."
fi
exit 1
