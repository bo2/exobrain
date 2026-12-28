#!/usr/bin/env bash
# connect-agent.sh — wire exobrain scope content into an AI agent's surface.
#
#   connect-agent.sh <claude|codex|openclaw> [--relink] [--configure] [--wire-sandbox]
#                     [--handle <id>] [--host <name>] [--scope <path>]... [--guest]
#   connect-agent.sh --relink      # every agent connected in this checkout
#
# A scope is any directory containing an AGENTS.md. The connected scopes (recorded
# in .exobrain.json `connected_scopes`) plus each one's AGENTS.md-bearing ancestors
# are unioned and resolved innermost-wins — skills, specs, the optional-skills
# index. See knowledge/exobrain/ for the model.
#
# Identity is resolved from one of four sources, in precedence order:
#   explicit flags (--handle/--host/--scope/--guest)  >  existing/parent config  >
#   interactive prompts (first-time setup)             >  guest (global only).
# --handle/--host name-match a person/host scope and connect the deepest EXISTING
# one (host leaf, else person) — flags never scaffold; only the interactive wizard
# does. --scope adds any standalone scope; --guest connects nothing.
# The connecting person's id is stored as `person` for skill owner-match.
#
# Agent surfaces — each agent gets its OWN surface; no two agents ever write the
# same generated file (the composed content is agent-specific — filtered skills
# index, per-agent paths — so a shared file would let the last writer clobber it):
#   claude   → .claude/CLAUDE.md @-imports .claude/connected-scopes.md (a manifest of
#              live source specs) + .claude/optional-skills.md + .claude/tools-index.md
#              + .claude/knowledge-index.md
#   codex    → in-repo AGENTS.override.md (read natively; outranks AGENTS.md at the
#              same dir level); skills in repo-local .agents/skills/
#   openclaw → ~/.openclaw/workspace/AGENTS.md, written whole: a fixed header and the
#              composition in a marker block (never USER.md, of which OpenClaw
#              injects at most 4000 chars whatever its bootstrap budget); SOUL.md
#              as a stub that defers to the block
#
# --wire-sandbox builds the in-repo context surface (scope specs, skills,
# optional-skills index, per-agent injection) and stops before any write outside
# the target dir — no shell-profile edits, no sibling clones, no git hooks, no
# connect marker, no scope hooks. It lets a throwaway copy (a test sandbox, a CI
# checkout) be wired exactly like a real checkout with zero global side effects.
# Codex's surface lands entirely in the checkout (AGENTS.override.md,
# .agents/skills); openclaw's AGENTS.md and SOUL.md land in the OPENCLAW_WORKSPACE
# copy dir, which the mode requires to be set — it refuses rather than default to
# the real home config.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=skills-registry.sh
source "$SCRIPT_DIR/skills-registry.sh"

# --------------------------------------------------------------------------
# Linking helpers
# --------------------------------------------------------------------------

link_path() {
    local src="${1%/}" dst="$2" label="$3"
    [[ -e "$src" || -d "$src" ]] || return 0
    if [[ -L "$dst" ]]; then
        local existing; existing="$(readlink "$dst")"
        if [[ "${existing%/}" == "$src" ]]; then echo "  ✓ $label"; return; fi
        rm "$dst"
    elif [[ -e "$dst" ]]; then
        echo "  SKIP $label (real path exists, remove manually)"; return
    fi
    ln -s "$src" "$dst"
    echo "  + $label"
}

clean_stale() {
    local dir="$1"
    [[ -d "$dir" ]] || return 0
    find "$dir" -maxdepth 1 -type l ! -exec test -e {} \; -delete 2>/dev/null || true
}

# inject_block <file> <block_id> <content_file> <label>
inject_block() {
    local file="$1" block_id="$2" content_file="$3" label="$4"
    # Fences default to an HTML comment; a caller writing into a file with a
    # different comment syntax (a .gitignore) passes its own pair.
    local begin="${5:-<!-- BEGIN $block_id -->}" end="${6:-<!-- END $block_id -->}"
    if [[ ! -f "$file" ]]; then
        { echo "$begin"; cat "$content_file"; echo "$end"; } > "$file"
        echo "  + $label (created)"
    elif grep -qF "$begin" "$file" && grep -qF "$end" "$file"; then
        awk -v begin="$begin" -v end="$end" -v cfile="$content_file" '
            $0 == begin { print; while ((getline line < cfile) > 0) print line; skip=1; next }
            $0 == end   { skip=0; print; next }
            !skip { print }
        ' "$file" > "${file}.tmp" && mv "${file}.tmp" "$file"
        echo "  ✓ $label (updated)"
    else
        { echo ""; echo "$begin"; cat "$content_file"; echo "$end"; } >> "$file"
        echo "  + $label (block appended)"
    fi
}

# COMPAT 0002 (remove after 2027-03-13) — the OpenClaw surface moved from USER.md to AGENTS.md; a workspace wired before that carries the block in USER.md until one relink removes it.
# remove_block <file> <block_id> <label> — drop a marker block an earlier run put
# in a file that is no longer a target, leaving the rest of the file as it was. A
# file the block was all of goes with it.
remove_block() {
    local file="$1" block_id="$2" label="$3"
    local begin="<!-- BEGIN $block_id -->" end="<!-- END $block_id -->"
    [[ -f "$file" ]] && grep -qF "$begin" "$file" && grep -qF "$end" "$file" || return 0
    awk -v begin="$begin" -v end="$end" '
        $0 == begin { skip=1; next }
        $0 == end   { skip=0; next }
        !skip { print }
    ' "$file" > "${file}.tmp" && mv "${file}.tmp" "$file"
    if grep -q '[^[:space:]]' "$file"; then
        echo "  - $label (stale $block_id block removed; the text around it kept)"
    else
        rm -f "$file"
        echo "  - $label (removed: it held only the stale $block_id block)"
    fi
}

# OpenClaw injects each workspace bootstrap file up to a per-file budget:
# agents.defaults.bootstrapMaxChars, which configure_openclaw_runtime floors at
# OPENCLAW_BOOTSTRAP_MAX_CHARS. Past its budget a file is injected as a head and a
# tail with the middle dropped, and nothing in the session says so. The check runs
# after the surface is written, against the floor rather than the live config, so a
# sandbox without the runtime measures the same as the agent's host; bytes stand in
# for chars, which only over-counts. A warning line, never a failed connect.
OPENCLAW_BOOTSTRAP_MAX_CHARS=80000
OPENCLAW_BOOTSTRAP_TOTAL_MAX_CHARS=160000
check_openclaw_bootstrap_size() {
    local file="$1" size
    size="$(wc -c < "$file" | tr -d ' ')"
    if (( size > OPENCLAW_BOOTSTRAP_MAX_CHARS )); then
        echo "  ! $(basename "$file") is $size bytes, over the $OPENCLAW_BOOTSTRAP_MAX_CHARS-char per-file bootstrap budget —"
        echo "    OpenClaw injects a head and a tail and drops the rest. Trim the surface."
        return 0
    fi
    echo "  ✓ $(basename "$file") is $size bytes of the $OPENCLAW_BOOTSTRAP_MAX_CHARS-char bootstrap budget"
}

# OpenClaw injects every workspace bootstrap file into the system prompt and tells
# the model to follow SOUL.md as its persona, USER.md as profile directives and
# MEMORY.md as durable decisions. The exobrain is the one instruction source, so the
# connector owns AGENTS.md whole and SOUL.md as a stub that points at the block, and
# names USER.md and MEMORY.md while they exist — their content belongs in a scope
# spec or a knowledge domain, where it is reviewed and tested (OPENCLAW.md § Thin
# runtime).
OPENCLAW_GENERATED_MARK="<!-- Auto-generated by connect-agent.sh — do not edit; regenerated on relink. -->"
openclaw_agents_header() {
    echo "$OPENCLAW_GENERATED_MARK"
    echo "# AGENTS.md"
    echo ""
    echo "The exobrain block below is this agent's whole instruction set. Persona and conduct are exobrain scope specs inside it; memory is read on demand through memory search; this workspace holds runtime state only."
}
# write_openclaw_agents_md <dest> <content_file> — the whole file, every run. Text an
# earlier version of the file carried outside the block (the runtime's seeded
# template, a human's notes) is kept once beside it as AGENTS.pre-exobrain.md, so
# nothing is lost and nothing keeps riding into the prompt untested.
write_openclaw_agents_md() {
    local dest="$1" content="$2" begin="<!-- BEGIN exobrain -->" end="<!-- END exobrain -->"
    local kept aside; aside="$(dirname "$dest")/AGENTS.pre-exobrain.md"
    if [[ -f "$dest" ]]; then
        kept="$(awk -v b="$begin" -v e="$end" '$0 == b { s = 1; next } $0 == e { s = 0; next } !s' "$dest" \
               | grep -v '^[[:space:]]*$' || true)"
        if [[ -n "$kept" && "$kept" != "$(openclaw_agents_header | grep -v '^[[:space:]]*$')" ]]; then
            if [[ ! -f "$aside" ]]; then
                awk -v b="$begin" -v e="$end" '$0 == b { s = 1; next } $0 == e { s = 0; next } !s' "$dest" > "$aside"
                echo "  ! AGENTS.md carried text outside the exobrain block — kept as $(basename "$aside"); move what matters into a scope spec, then delete it"
            else
                echo "  ! AGENTS.md carried text outside the exobrain block — dropped ($(basename "$aside") holds an earlier copy)"
            fi
        fi
    fi
    { openclaw_agents_header; echo ""; echo "$begin"; cat "$content"; echo "$end"; } > "${dest}.tmp" && mv "${dest}.tmp" "$dest"
    echo "  ✓ AGENTS.md (generated)"
}
OPENCLAW_SOUL_MARK="<!-- Auto-generated by connect-agent.sh — persona and conduct are exobrain scope specs; do not edit. -->"
write_openclaw_soul_stub() {  # <workspace>
    local f="$1/SOUL.md"
    if [[ -f "$f" ]] && ! grep -qF "$OPENCLAW_SOUL_MARK" "$f"; then
        echo "  ! SOUL.md is hand-written — OpenClaw injects it as the persona to follow. Move its lines into a scope spec"
        echo "    (the person scope's AGENTS.md for conduct, an OPENCLAW.md sidecar for runtime-only rules), delete the file, and relink."
        return 0
    fi
    {
        echo "$OPENCLAW_SOUL_MARK"
        echo "# SOUL.md"
        echo ""
        echo "Persona, tone and conduct: follow the exobrain block in this workspace's AGENTS.md."
    } > "${f}.tmp" && mv "${f}.tmp" "$f"
    echo "  ✓ SOUL.md (stub)"
}
warn_openclaw_injected_files() {  # <workspace>
    local ws="$1"
    if [[ -f "$ws/USER.md" ]]; then
        echo "  ! USER.md exists — OpenClaw injects it as profile directives to follow. Move its content into the person scope and delete the file."
    fi
    if [[ -f "$ws/MEMORY.md" ]]; then
        echo "  ! MEMORY.md exists — OpenClaw injects it into every direct chat. Sweep what is durable into the exobrain and delete the file;"
        echo "    with dreaming off nothing recreates it, and memory/ stays searchable on demand."
    fi
    return 0
}

# The OpenClaw workspace ships as a git repo, and pushing it anywhere — a backup
# remote, say — sends every file in it there permanently. Three things under
# memory/ are raw runtime capture, a cache whose durable content has already been
# promoted (OPENCLAW.md § Exobrain versus OpenClaw memory): the near-verbatim summary written at
# each session reset, the dreaming sweep's transcript corpus and recall state, and
# its per-phase candidate logs, which quote the other two. Keep all three out of
# the repo so retention is a local matter, not a rewrite of published history.
# Curated notes are named YYYY-MM-DD.md exactly and stay tracked.
OPENCLAW_RAW_MEMORY='memory/????-??-??-*.md memory/.dreams/ memory/dreaming/'
ignore_raw_memory_capture() {
    local workspace="$1" tmp tracked p
    [[ -d "$workspace/.git" ]] || return 0
    echo ""; echo "Workspace .gitignore:"
    tmp="$(mktemp)"
    {
        echo "# Raw runtime capture: session-reset transcripts and the dreaming sweep's"
        echo "# corpus and candidate logs. Short-term continuity only, never pushed"
        echo "# anywhere durable."
        for p in $OPENCLAW_RAW_MEMORY; do echo "$p"; done
    } > "$tmp"
    inject_block "$workspace/.gitignore" "exobrain" "$tmp" ".gitignore" "# BEGIN exobrain" "# END exobrain"
    rm -f "$tmp"
    # An ignore rule does not untrack what an earlier commit already holds; that
    # is the human's call, so name the command rather than run it.
    tracked="$(git -C "$workspace" ls-files -- $OPENCLAW_RAW_MEMORY 2>/dev/null | wc -l | tr -d ' ')"
    if [[ "${tracked:-0}" -gt 0 ]]; then
        echo "  ! $tracked raw-capture file(s) are still tracked — untrack them with:"
        echo "      git -C \"$workspace\" rm --cached -r -- $OPENCLAW_RAW_MEMORY"
    fi
}

install_hook() {
    echo ""; echo "Installing git hooks..."
    local hooks_dir hook_tmp
    # --git-common-dir answers relative to the repo, so anchor it there: resolved
    # against the caller's cwd instead, a connect run from outside the checkout
    # writes its hooks into whatever directory the human happened to be standing in.
    hooks_dir="$(git -C "$REPO_DIR" rev-parse --git-common-dir)"
    [[ "$hooks_dir" == /* ]] || hooks_dir="$REPO_DIR/$hooks_dir"
    hooks_dir="$hooks_dir/hooks"
    mkdir -p "$hooks_dir"

    # A hook someone else put there is kept beside ours, once.
    local h
    for h in post-merge post-rewrite pre-push commit-msg; do
        [[ -f "$hooks_dir/$h" ]] && ! grep -q 'Auto-generated by connect-agent.sh' "$hooks_dir/$h" || continue
        [[ -e "$hooks_dir/$h.before-exobrain" ]] && continue
        cp -p "$hooks_dir/$h" "$hooks_dir/$h.before-exobrain"
        echo "  ! $hooks_dir/$h was not exobrain's: kept as $h.before-exobrain, and no longer run"
    done
    # core.hooksPath points git at another directory. These hooks are this repository's, so
    # they are not written there, where every other repository may run them.
    local looks_in; looks_in="$(git -C "$REPO_DIR" rev-parse --git-path hooks)"
    [[ "$looks_in" == /* ]] || looks_in="$REPO_DIR/$looks_in"
    if [[ ! "$looks_in" -ef "$hooks_dir" ]]; then
        echo "  ! git runs hooks from $looks_in (core.hooksPath), so the hooks below do not run here. To run them in this repository alone:"
        echo "      git -C \"$REPO_DIR\" config core.hooksPath \"$hooks_dir\""
    fi

    # Sync the mounts, then re-link, after pulling new commits. `post-merge` fires
    # on `git pull` (fast-forward and merge); `post-rewrite` fires on `git pull
    # --rebase` (guarded to skip plain `commit --amend`). Both run in the main
    # checkout only and do nothing in a linked worktree. Syncing first lets the
    # relink index a domain a mount gained; sync touches only a clean checkout on
    # its default branch, and a failed fetch never fails the pull.
    hook_tmp="$hooks_dir/post-merge.tmp.$$"
    cat > "$hook_tmp" << 'HOOK'
#!/usr/bin/env bash
# Auto-generated by connect-agent.sh — syncs mounts and re-links exobrain after a merge/pull.
# A linked worktree shares the main checkout's agent surfaces and scope-hook
# outputs: a relink from it would point them at a directory that is removed when
# the worktree is. The main checkout relinks on its own pull.
[[ "$(git rev-parse --git-dir)" -ef "$(git rev-parse --git-common-dir)" ]] || exit 0
REPO_DIR="$(git rev-parse --show-toplevel)"
if [[ ( -f "$REPO_DIR/mounts.json" || -f "$REPO_DIR/local/mounts.json" ) && -x "$REPO_DIR/scripts/mounts.sh" ]]; then
    "$REPO_DIR/scripts/mounts.sh" sync 2>/dev/null || true
fi
for a in claude codex openclaw; do
    "$REPO_DIR/scripts/connect-agent.sh" "$a" --relink 2>/dev/null || true
done
HOOK
    chmod +x "$hook_tmp"; mv -f "$hook_tmp" "$hooks_dir/post-merge"
    echo "  ✓ $hooks_dir/post-merge"

    hook_tmp="$hooks_dir/post-rewrite.tmp.$$"
    cat > "$hook_tmp" << 'HOOK'
#!/usr/bin/env bash
# Auto-generated by connect-agent.sh — syncs mounts and re-links after a rebase-based pull.
[[ "$1" == "rebase" ]] || exit 0   # ignore commit --amend
# A linked worktree shares the main checkout's agent surfaces and scope-hook
# outputs: a relink from it would point them at a directory that is removed when
# the worktree is. The main checkout relinks on its own pull.
[[ "$(git rev-parse --git-dir)" -ef "$(git rev-parse --git-common-dir)" ]] || exit 0
REPO_DIR="$(git rev-parse --show-toplevel)"
if [[ ( -f "$REPO_DIR/mounts.json" || -f "$REPO_DIR/local/mounts.json" ) && -x "$REPO_DIR/scripts/mounts.sh" ]]; then
    "$REPO_DIR/scripts/mounts.sh" sync 2>/dev/null || true
fi
for a in claude codex openclaw; do
    "$REPO_DIR/scripts/connect-agent.sh" "$a" --relink 2>/dev/null || true
done
HOOK
    chmod +x "$hook_tmp"; mv -f "$hook_tmp" "$hooks_dir/post-rewrite"
    echo "  ✓ $hooks_dir/post-rewrite"

    # pre-push: a push carrying a path land.sh's verification gate judges lands
    # through land.sh, whose pushes carry the EXOBRAIN_LAND mark — any other push of
    # one is refused and pointed there. Then the deterministic validator, on the checkout
    # that holds each pushed branch: it reads a working tree, so run on the one the push
    # was typed in it would vouch for another branch.
    hook_tmp="$hooks_dir/pre-push.tmp.$$"
    cat > "$hook_tmp" << 'HOOK'
#!/usr/bin/env bash
# Auto-generated by connect-agent.sh — routes a change to what agents read or run
# through scripts/land.sh, then validates exobrain conventions, before push.
REPO_DIR="$(git rev-parse --show-toplevel)"
# Git hands a hook its own GIT_DIR, which would answer for every checkout read below.
unset $(git rev-parse --local-env-vars)
# One "<local ref> <local sha> <remote ref> <remote sha>" line per ref pushed; a deletion
# pushes an all-zero sha and no change.
pushed="$(cat)"
base="$(git -C "$REPO_DIR" symbolic-ref --quiet --short refs/remotes/origin/HEAD 2>/dev/null)"
if [[ -z "$base" ]]; then
    for c in origin/main origin/trunk origin/master; do
        if git -C "$REPO_DIR" rev-parse --verify --quiet "$c" >/dev/null 2>&1; then base="$c"; break; fi
    done
fi
land_mark="${EXOBRAIN_LAND:-}"
# COMPAT 0001 (remove after 2027-03-13) — the mark's old value, which land.sh sends until every checkout's hook reads the new one.
[[ "$land_mark" == persist ]] && land_mark=land
if [[ "$land_mark" != land ]]; then
    gated=""
    while read -r _lref lsha _rref _rsha; do
        [[ -n "$base" && -n "$lsha" && ! "$lsha" =~ ^0+$ ]] || continue
        while IFS= read -r -d '' p; do
            if [[ "$p" =~ (^|/)(AGENTS|CLAUDE|CODEX|OPENCLAW)(\.[^/]*)?\.md$|(^|/)SKILL\.md$|(^|/)tools/[^/]+\.md$|^knowledge/[^/]+/README\.md$|^(scripts|skills)/|(^|/)(skills|crons|software)\.json$|^(scopes|skills\.schema|mounts|mounts\.schema|models|models\.schema)\.json$|^\.claude/settings\.json$ ]]; then
                gated+="  - $p"$'\n'
            fi
        done < <(git -C "$REPO_DIR" -c core.quotePath=false diff --name-only -z "$base...$lsha" 2>/dev/null)
    done <<< "$pushed"
    if [[ -n "$gated" ]]; then
        {
            echo "Push refused: it changes what agents read or run, which lands only through the verification gate:"
            printf '%s' "$gated" | sort -u
            echo "Land it with scripts/land.sh from the change's worktree (the exobrain-land skill): it verifies the change, then pushes, opens the PR, and merges it."
        } >&2
        exit 1
    fi
fi
# checkout_of <ref> <sha> — the checkout a branch is checked out in; for anything else (a
# tag, HEAD, a bare commit) one that stands at that commit.
checkout_of() {
    git -C "$REPO_DIR" worktree list --porcelain | awk -v ref="$1" -v sha="$2" '
        /^worktree / { p = substr($0, 10) }
        ref ~ /^refs\/heads\// { if ($1 == "branch" && $2 == ref && !hit) { print p; hit = 1 }; next }
        $1 == "HEAD" && $2 == sha && !hit { print p; hit = 1 }'
}
checkouts=""; changes=0
while read -r lref lsha _rref _rsha; do
    [[ -n "$lsha" ]] || continue
    changes=1
    [[ ! "$lsha" =~ ^0+$ ]] || continue
    sha="$(git -C "$REPO_DIR" rev-parse --verify --quiet "$lsha^{commit}")" || sha="$lsha"
    dir="$(checkout_of "$lref" "$sha")"
    if [[ -z "$dir" ]]; then
        # A tag on published history brings nothing new.
        [[ "$lref" != refs/heads/* && -n "$base" ]] && git -C "$REPO_DIR" merge-base --is-ancestor "$sha" "$base" 2>/dev/null && continue
        echo "Push refused: ${lref#refs/heads/} is checked out nowhere, so the validator cannot read it. Check it out (scripts/create-worktree.sh <branch>) and push from there, or 'git push --no-verify'." >&2
        exit 1
    fi
    grep -qxF -- "$dir" <<< "$checkouts" || checkouts+="$dir"$'\n'
done <<< "$pushed"
(( changes )) || checkouts="$REPO_DIR"
while IFS= read -r dir; do
    [[ -n "$dir" && -x "$dir/scripts/validate-exobrain.sh" ]] || continue
    (cd "$dir" && scripts/validate-exobrain.sh) || {
        echo "Push blocked by exobrain validation of $dir. Fix the above, or 'git push --no-verify'." >&2
        exit 1
    }
done <<< "$checkouts"
exit 0
HOOK
    chmod +x "$hook_tmp"; mv -f "$hook_tmp" "$hooks_dir/pre-push"
    echo "  ✓ $hooks_dir/pre-push"

    # Strip agent attribution from every commit message, whatever the committing
    # agent was told to append. Never blocks a commit: the validator is the backstop.
    hook_tmp="$hooks_dir/commit-msg.tmp.$$"
    cat > "$hook_tmp" << 'HOOK'
#!/usr/bin/env bash
# Auto-generated by connect-agent.sh — strips agent attribution from the commit message.
REPO_DIR="$(git rev-parse --show-toplevel)"
if [[ -x "$REPO_DIR/scripts/strip-agent-attribution.sh" ]]; then
    "$REPO_DIR/scripts/strip-agent-attribution.sh" "$1" || true
fi
HOOK
    chmod +x "$hook_tmp"; mv -f "$hook_tmp" "$hooks_dir/commit-msg"
    echo "  ✓ $hooks_dir/commit-msg"
}

is_interactive() { [[ -t 0 && -t 1 ]]; }

# --------------------------------------------------------------------------
# Config + wizard
# --------------------------------------------------------------------------

CONFIG="$REPO_DIR/.exobrain.json"
CONNECTED_LEAVES=()
PERSON_ID=""   # the connecting user's person id; persisted as .person for owner-match
PERSON_PATH="" # resolved person scope path (set by resolve_identity)
HOST_PATH=""   # resolved host scope path   (set by resolve_identity)

load_config() {
    [[ -f "$CONFIG" ]] || return 1
    local arr
    arr="$(jq -r '(.connected_scopes // []) | .[]' "$CONFIG" 2>/dev/null)" || return 1
    CONNECTED_LEAVES=()
    while IFS= read -r l; do [[ -n "$l" ]] && CONNECTED_LEAVES+=("$l"); done <<< "$arr"
    PERSON_ID="$(jq -r '(.person // "")' "$CONFIG" 2>/dev/null)"
    return 0
}

# save_config — write connected_scopes[] + agents[] + person, preserving any other
# keys (e.g. a tools block owned by a setup skill). `person` is written only when
# PERSON_ID is set, so a guest/host-only connection leaves it absent.
save_config() {
    local leaves_json agents_json existing="{}"
    [[ -f "$CONFIG" ]] && existing="$(cat "$CONFIG")"
    if [[ ${#CONNECTED_LEAVES[@]} -eq 0 ]]; then
        leaves_json='[]'
    else
        leaves_json="$(printf '%s\n' ${CONNECTED_LEAVES[@]+"${CONNECTED_LEAVES[@]}"} | jq -R . | jq -s .)"
    fi
    agents_json="$(jq -r '(.agents // [])' <<< "$existing" 2>/dev/null || echo '[]')"
    agents_json="$(jq --arg a "$AGENT" '. as $cur | ($cur + [$a]) | unique' <<< "$agents_json")"
    jq -n --argjson e "$existing" --argjson c "$leaves_json" --argjson ag "$agents_json" --arg p "$PERSON_ID" \
        '$e + {connected_scopes: $c, agents: $ag} + (if $p == "" then {} else {person: $p} end)' \
        > "${CONFIG}.tmp" && mv "${CONFIG}.tmp" "$CONFIG"
    echo "  ✓ $CONFIG"
}

# scaffold_scope <path> <type-label> — create a scope dir with a stub AGENTS.md.
scaffold_scope() {
    local path="$1" label="$2"
    local dir="$REPO_DIR/$path"
    mkdir -p "$dir"
    if [[ ! -f "$dir/AGENTS.md" ]]; then
        local id="${path##*/}"
        printf '# %s — %s scope\n\nAgent context specific to this %s.\n' "$id" "$label" "$label" \
            > "$dir/AGENTS.md"
        echo "  + $path/AGENTS.md ($label scope)"
    fi
}

# Scope discovery (find_scope_by_name, list_connectable_scopes) and handle
# classification (person_scope_ids, handle_taken_by, is_generic_handle) come from
# skills-registry.sh.

# resolve_identity <handle> <host> — set PERSON_PATH, HOST_PATH, PERSON_ID by
# name-match (person anywhere; host within the person's subtree), falling back to
# the conventional collection location when a scope doesn't exist yet.
resolve_identity() {
    local handle="$1" host="$2" person_coll host_coll found line
    person_coll="$(scopes_collection_for_type "$REPO_DIR" person)"
    host_coll="$(scopes_collection_for_type "$REPO_DIR" host)"
    found="$(find_scope_by_name "$REPO_DIR" "$handle" "$person_coll")"
    PERSON_PATH="${found%%$'\n'*}"
    [[ -z "$PERSON_PATH" ]] && PERSON_PATH="$person_coll/$handle"
    HOST_PATH=""
    found="$(find_scope_by_name "$REPO_DIR" "$host" "$host_coll")"
    while IFS= read -r line; do
        [[ -n "$line" && "$line" == "$PERSON_PATH/"* ]] && { HOST_PATH="$line"; break; }
    done <<< "$found"
    [[ -z "$HOST_PATH" ]] && HOST_PATH="$PERSON_PATH/$host_coll/$host"
    PERSON_ID="$handle"
}

# sanitize_id <raw> — lowercase, restrict to [a-z0-9._-] for a scope leaf id.
sanitize_id() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9._-]/-/g'; }

# multi_select <preselect-csv> <item...> — a checkbox menu on /dev/tty. Items whose
# path is in the comma-separated <preselect-csv> start checked. Sets the SELECTED
# variable (a local declared by the caller) to the checked items, in listed order.
multi_select() {
    local preselect="$1"; shift
    # `checked` is an indexed array parallel to `items` (0/1 per position), not an
    # associative array keyed by path: bash 3.2 has no `declare -A`. The loops count
    # positions rather than expanding `${!items[@]}`, which errors on an empty array
    # under `set -u` in that same shell.
    local items=("$@") idx input n mark _pre p
    local checked=()
    for ((idx = 0; idx < ${#items[@]}; idx++)); do checked[$idx]=0; done
    IFS=',' read -r -a _pre <<< "$preselect"
    # `if` blocks, not a trailing `[[ … ]] && …`: a loop whose final iteration tests
    # false ends non-zero, and a loop that closes a function's body hands that status
    # to a `set -e` caller — which aborts the wizard. Same reason below.
    for p in ${_pre[@]+"${_pre[@]}"}; do
        [[ -n "$p" ]] || continue
        for ((idx = 0; idx < ${#items[@]}; idx++)); do
            if [[ "${items[$idx]}" == "$p" ]]; then checked[$idx]=1; fi
        done
    done
    while true; do
        echo "" >/dev/tty
        echo "Scopes to connect (type a number to toggle, Enter to accept):" >/dev/tty
        n=1
        for ((idx = 0; idx < ${#items[@]}; idx++)); do
            mark="[ ]"; [[ "${checked[$idx]}" == 1 ]] && mark="[x]"
            printf '  %2d. %s %s\n' "$n" "$mark" "${items[$idx]}" >/dev/tty
            n=$((n + 1))
        done
        printf 'Toggle # (Enter to accept): ' >/dev/tty
        read -r input </dev/tty || true
        [[ -z "$input" ]] && break
        if [[ "$input" =~ ^[0-9]+$ ]] && (( input >= 1 && input <= ${#items[@]} )); then
            idx=$((input - 1))
            checked[$idx]=$(( 1 - ${checked[$idx]} ))
        else
            echo "  ? enter a listed number, or Enter to accept" >/dev/tty
        fi
    done
    SELECTED=()
    for ((idx = 0; idx < ${#items[@]}; idx++)); do
        if [[ "${checked[$idx]}" == 1 ]]; then SELECTED+=("${items[$idx]}"); fi
    done
}

# prompt_handle <default> — ask on /dev/tty until the answer is a usable person id,
# then echo it. Three gates, because identity is name-matched and the id sticks:
#   - a machine login (admin, root, ubuntu, …) is never offered as the default and
#     is confirmed before it is accepted — it names a role, not a person;
#   - an id an existing person scope holds is confirmed too, since connecting joins
#     that person's scope rather than making one;
#   - an id a non-person scope holds is refused: name-match would wire that scope in.
prompt_handle() {
    local default="$1" id ans taken type path
    is_generic_handle "$default" && default=""
    while true; do
        if [[ -n "$default" ]]; then
            printf 'Your handle (a short id for your person scope) [%s]: ' "$default" >/dev/tty
        else
            printf 'Your handle (a short id naming you, not your machine login): ' >/dev/tty
        fi
        read -r id </dev/tty || true
        id="$(sanitize_id "${id:-$default}")"
        [[ -n "$id" ]] || { echo "  ? a handle is required" >/dev/tty; continue; }
        default=""
        if is_generic_handle "$id"; then
            printf "  ! '%s' is a machine login, not a person — it names nobody and collides on the next machine.\n" "$id" >/dev/tty
            printf "    Use it anyway? [y/N]: " >/dev/tty
            read -r ans </dev/tty || true
            [[ "$ans" =~ ^[Yy] ]] || continue
        fi
        taken="$(handle_taken_by "$REPO_DIR" "$id")"
        [[ -n "$taken" ]] || { printf '%s' "$id"; return; }
        type="${taken%% *}"; path="${taken#* }"
        if [[ "$type" == person ]]; then
            printf "  ! '%s' is an existing person scope (%s) — connecting joins it.\n" "$id" "$path" >/dev/tty
            printf "    Is that you? [y/N]: " >/dev/tty
            read -r ans </dev/tty || true
            [[ "$ans" =~ ^[Yy] ]] && { printf '%s' "$id"; return; }
        else
            printf "  ! '%s' already names a %s scope (%s) — that handle would connect it. Pick another.\n" \
                "$id" "$type" "$path" >/dev/tty
        fi
    done
}

# run_wizard — interactive first-time setup. Prompt for handle + host, resolve and
# scaffold the person/host scopes by name and the gitignored local/ scope, then
# present every other connectable scope as a checkbox menu with person + host
# pre-checked. The connector treats whatever is
# selected as a flat list of scope paths; nothing here knows person/host are special
# beyond proposing them as the default selection.
run_wizard() {
    echo ""
    echo "First-time setup for this exobrain."

    local default_id default_host id host existing
    default_id="$(git -C "$REPO_DIR" config user.email 2>/dev/null | sed 's/@.*//' || true)"
    [[ -z "$default_id" ]] && default_id="${USER:-me}"
    default_host="$(hostname -s 2>/dev/null || echo localhost)"

    existing="$(person_scope_ids "$REPO_DIR" | tr '\n' ' ')"
    [[ -n "$existing" ]] && echo "People already here: ${existing% }" >/dev/tty

    id="$(prompt_handle "$default_id")"
    printf 'This machine name (host scope) [%s]: ' "$default_host" >/dev/tty
    read -r host </dev/tty || true; host="$(sanitize_id "${host:-$default_host}")"

    resolve_identity "$id" "$host"
    scaffold_scope "$PERSON_PATH" person
    scaffold_scope "$HOST_PATH" host
    # The gitignored local/ scope: private context for this machine, never committed.
    # It auto-joins every chain (build_scope_chain), so it is not offered below.
    if [[ ! -f "$REPO_DIR/local/AGENTS.md" ]]; then
        mkdir -p "$REPO_DIR/local"
        printf '# local — private scope\n\nContext that must never land in the repo: org identifiers, internal hostnames, anything unpublishable. Gitignored; it stays on this machine.\n' \
            > "$REPO_DIR/local/AGENTS.md"
        echo "  + local/AGENTS.md (private scope, gitignored)"
    fi

    local items=() s SELECTED=()
    while IFS= read -r s; do
        [[ -n "$s" && "$s" != local && "$s" != seed ]] && items+=("$s")
    done < <(list_connectable_scopes "$REPO_DIR")
    multi_select "$PERSON_PATH,$HOST_PATH" ${items[@]+"${items[@]}"}

    CONNECTED_LEAVES=( ${SELECTED[@]+"${SELECTED[@]}"} )
    # Keep the person id only if the person scope was actually connected.
    PERSON_ID=""
    for s in ${SELECTED[@]+"${SELECTED[@]}"}; do
        if [[ "$s" == "$PERSON_PATH" ]]; then PERSON_ID="$id"; fi
    done
    save_config
}

# resolve_from_flags — non-interactive identity from explicit flags. Used by
# create-instance and the bootstrap test (which gather the answers themselves) and
# any scripted setup. --guest connects nothing; --handle (+ --host) connects the
# deepest EXISTING scope for the handle — the host leaf if that dir exists, else
# the person scope — and never scaffolds: flags are the scripted path
# (create-instance and CI pre-create their scope dirs; the interactive wizard is
# the scaffolding path). With no existing scope it connects nothing beyond
# --scope, with a notice. --scope adds standalone scope paths verbatim.
resolve_from_flags() {
    CONNECTED_LEAVES=(); PERSON_ID=""
    if ! $FLAG_GUEST && [[ -n "$FLAG_HANDLE" ]]; then
        local handle host
        handle="$(sanitize_id "$FLAG_HANDLE")"
        host="$(sanitize_id "${FLAG_HOST:-$(hostname -s 2>/dev/null || echo localhost)}")"
        resolve_identity "$handle" "$host"
        if [[ -f "$REPO_DIR/$HOST_PATH/AGENTS.md" ]]; then
            CONNECTED_LEAVES+=("$HOST_PATH")
        elif [[ -f "$REPO_DIR/$PERSON_PATH/AGENTS.md" ]]; then
            CONNECTED_LEAVES+=("$PERSON_PATH")
        else
            echo "  ! no existing scope for '$handle' — connecting without a person scope" >&2
            echo "    (run the interactive wizard, or create $PERSON_PATH/AGENTS.md, then reconnect)" >&2
            PERSON_ID=""
        fi
    fi
    local s
    for s in ${FLAG_SCOPES[@]+"${FLAG_SCOPES[@]}"}; do
        s="${s#/}"; s="${s%/}"
        [[ -n "$s" ]] && CONNECTED_LEAVES+=("$s")
    done
    save_config
}

# --------------------------------------------------------------------------
# Argument parsing + agent setup
# --------------------------------------------------------------------------

AGENT="" ; RELINK=false ; CONFIGURE=false ; WIRE_SANDBOX=false
FLAG_HANDLE="" ; FLAG_HOST="" ; FLAG_SCOPES=() ; FLAG_GUEST=false
USAGE="Usage: $0 <claude|codex|openclaw> [--relink] [--configure] [--wire-sandbox]
              [--handle <id>] [--host <name>] [--scope <path>]... [--guest]
       $0 --relink      (every agent connected in this checkout)"

# Each agent's connect marker is a path this script generates — proof a human
# connected that agent here. Claude's is its composed surface, not the .claude/
# directory: that directory ships in every clone (the committed settings.json),
# so its presence proves nothing. exobrain-healthcheck.sh tests the same paths.
agent_marker() {
    case "$1" in
        claude)   printf '%s' "$REPO_DIR/.claude/CLAUDE.md" ;;
        codex)    printf '%s' "$REPO_DIR/.codex" ;;
        openclaw) printf '%s' "$REPO_DIR/.openclaw" ;;
    esac
}
while [[ $# -gt 0 ]]; do
    case "$1" in
        claude|codex|openclaw) AGENT="$1" ;;
        --relink)             RELINK=true ;;
        --configure)          CONFIGURE=true ;;
        --wire-sandbox)       WIRE_SANDBOX=true ;;
        --handle)             FLAG_HANDLE="${2:-}"; shift ;;
        --handle=*)           FLAG_HANDLE="${1#*=}" ;;
        --host)               FLAG_HOST="${2:-}"; shift ;;
        --host=*)             FLAG_HOST="${1#*=}" ;;
        --scope)              FLAG_SCOPES+=("${2:-}"); shift ;;
        --scope=*)            FLAG_SCOPES+=("${1#*=}") ;;
        --guest)              FLAG_GUEST=true ;;
        *) echo "$USAGE" >&2; exit 2 ;;
    esac
    shift
done

# --relink with no agent relinks each agent that carries a marker here, one run
# per agent — the same loop the post-merge hook runs, by hand.
if [[ -z "$AGENT" ]] && $RELINK; then
    if $CONFIGURE || $WIRE_SANDBOX || $FLAG_GUEST || [[ -n "$FLAG_HANDLE$FLAG_HOST" || ${#FLAG_SCOPES[@]} -gt 0 ]]; then
        echo "--relink without an agent takes no other flags." >&2; echo "$USAGE" >&2; exit 2
    fi
    RELINK_AGENTS=()
    for a in claude codex openclaw; do
        if [[ -e "$(agent_marker "$a")" ]]; then RELINK_AGENTS+=("$a"); fi
    done
    if [[ ${#RELINK_AGENTS[@]} -eq 0 ]]; then
        echo "No agent is connected in this checkout, so there is nothing to relink."
        echo "Connect one first: $0 <claude|codex|openclaw>"
        exit 0
    fi
    relink_status=0
    for a in ${RELINK_AGENTS[@]+"${RELINK_AGENTS[@]}"}; do
        echo "── $a"
        bash "$SCRIPT_DIR/connect-agent.sh" "$a" --relink || relink_status=1
        echo ""
    done
    exit $relink_status
fi
[[ -n "$AGENT" ]] || { echo "$USAGE" >&2; exit 2; }

# Hard dependency: jq drives config persistence and skills resolution. Fail
# early with an install hint rather than deep inside the run with a cryptic error.
if ! command -v jq >/dev/null 2>&1; then
    echo "Error: jq is required but not installed." >&2
    case "$(uname -s)" in
        Darwin) echo "  Install with: brew install jq" >&2 ;;
        Linux)  echo "  Install with: apt-get install jq  (or your distro's package manager)" >&2 ;;
    esac
    exit 1
fi

MARKER="$(agent_marker "$AGENT")"
case "$AGENT" in
    claude)   TARGET_DIR="$REPO_DIR/.claude"
              AGENT_SIDECAR="CLAUDE.md" ;;
    codex)    TARGET_DIR="${CODEX_HOME:-$HOME/.codex}"
              AGENT_SIDECAR="CODEX.md" ;;
    openclaw) TARGET_DIR="${OPENCLAW_WORKSPACE:-$HOME/.openclaw/workspace}"
              AGENT_SIDECAR="OPENCLAW.md" ;;
esac

# --wire-sandbox promises no writes outside the checkout, but openclaw
# delivers part of its surface into TARGET_DIR — the real home config dir when
# the override isn't set. Refuse up front rather than touch the home dir and
# call it a sandbox.
if $WIRE_SANDBOX; then
    case "$AGENT" in
        openclaw) [[ -n "${OPENCLAW_WORKSPACE:-}" ]] || {
                      echo "--wire-sandbox for openclaw writes AGENTS.md into OPENCLAW_WORKSPACE (default ~/.openclaw/workspace)." >&2
                      echo "Set OPENCLAW_WORKSPACE to a throwaway dir first, e.g.: OPENCLAW_WORKSPACE=\$(mktemp -d) $0 openclaw --wire-sandbox" >&2
                      exit 1
                  } ;;
    esac
fi

# Where this agent's always-tier skills are linked. Most agents read skills from
# their context surface ($TARGET_DIR/skills). Codex is the exception: it scans a
# repo-local .agents/skills (cwd→repo-root), so its skills go there — keeping them
# out of the global ~/.codex config, scoped to this repo. SKILLS_OPTIONAL_DIR is the
# sibling the external-skill fetcher derives the same way.
case "$AGENT" in
    codex) SKILLS_DIR="$REPO_DIR/.agents/skills" ;;
    *)     SKILLS_DIR="$TARGET_DIR/skills" ;;
esac
SKILLS_OPTIONAL_DIR="$(dirname "$SKILLS_DIR")/skills-optional"

# On --relink, do nothing unless this agent has a marker (the user connected it).
if $RELINK; then
    [[ -e "$MARKER" ]] || exit 0
fi

# --------------------------------------------------------------------------
# Resolve config
# --------------------------------------------------------------------------

# A config that cannot be read is not a missing one: wired as a guest, this machine would
# lose its connected scopes, and their scheduled jobs with them. Nothing has been written
# yet. On stdout, since the git hooks that relink after a pull drop stderr.
if config_unreadable "$CONFIG"; then
    echo "Error: $CONFIG cannot be read, so nothing was changed: $(jq -e . "$CONFIG" 2>&1 >/dev/null | head -1 | grep . || echo "it must hold one JSON object whose connected_scopes is a list of scope paths")"
    echo "  Fix the file, then run: scripts/connect-agent.sh --relink"
    exit 1
fi

# Identity source, in precedence order:
#   explicit flags  >  existing/parent config  >  interactive prompts  >  guest
flags_given=false
if $FLAG_GUEST || [[ -n "$FLAG_HANDLE" || -n "$FLAG_HOST" || ${#FLAG_SCOPES[@]} -gt 0 ]]; then
    flags_given=true
fi

if $flags_given; then
    resolve_from_flags
elif $CONFIGURE || ! load_config; then
    # --relink / --wire-sandbox never prompt or write config: with no config
    # they wire as guest (global scope only). A real first-time setup is
    # interactive; a headless run with no flags and no config is guest.
    if ! $RELINK && ! $WIRE_SANDBOX && is_interactive; then
        run_wizard
    else
        CONNECTED_LEAVES=()
    fi
fi
# else: load_config populated CONNECTED_LEAVES + PERSON_ID from existing config.

GUEST_MODE=false
[[ ${#CONNECTED_LEAVES[@]} -eq 0 ]] && GUEST_MODE=true

# Warn on any connected leaf that isn't actually a scope (no AGENTS.md), but
# keep going — its AGENTS.md-bearing ancestors still wire in.
for leaf in "${CONNECTED_LEAVES[@]:-}"; do
    [[ -z "$leaf" ]] && continue
    if [[ ! -f "$REPO_DIR/$leaf/AGENTS.md" ]]; then
        echo "  ! connected leaf '$leaf' has no AGENTS.md (not a scope) — using its scope ancestors only"
        echo "    renamed or removed? re-run identity setup: scripts/connect-agent.sh $AGENT --configure"
    fi
done

echo "Agent:     $AGENT"
echo "Target:    $TARGET_DIR"
echo "Connected: ${CONNECTED_LEAVES[*]:-<guest: global only>}"

# Both are real directories (the skills parent must be real, not a symlink, for
# codex to scan it); skill children are symlinked in below.
mkdir -p "$SKILLS_DIR"
[[ "$AGENT" == codex ]] || mkdir -p "$TARGET_DIR"
clean_stale "$SKILLS_DIR"

# --------------------------------------------------------------------------
# Resolve the scope chain + skills registry
# --------------------------------------------------------------------------

CHAIN=()
while IFS= read -r s; do CHAIN+=("$s"); done < <(build_scope_chain "$REPO_DIR" "${CONNECTED_LEAVES[@]:-}")

RESOLVED_TSV="$(skills_resolve "$REPO_DIR" "$AGENT" "${CONNECTED_LEAVES[@]:-}")"
REGISTRY_ACTIVE=false
[[ -n "$RESOLVED_TSV" ]] && REGISTRY_ACTIVE=true

# --------------------------------------------------------------------------
# Link always-tier in-tree skills (direct from the resolved registry)
# --------------------------------------------------------------------------

echo ""; echo "Skills:"
linked_any=false
# The set of expected skill-link basenames, held as a newline-delimited string and
# membership-tested below rather than as an associative array — bash 3.2, which
# macOS ships, has no `declare -A`. Basenames carry no newlines, so the delimiter
# is unambiguous.
_EXPECT_SKILL=$'\n'
# Parse tab fields by hand: `IFS=$'\t' read` collapses consecutive tabs (tab is
# IFS whitespace), dropping the empty owner of a global-scope row and shifting tier.
while IFS= read -r _row; do
    [[ -n "$_row" ]] || continue
    name="${_row%%$'\t'*}";  _row="${_row#*$'\t'}"
    scope="${_row%%$'\t'*}"; _row="${_row#*$'\t'}"
    owner="${_row%%$'\t'*}"; _row="${_row#*$'\t'}"
    tier="${_row%%$'\t'*}"
    [[ "$tier" == "always" ]] || continue
    [[ "$scope" == "external" ]] && continue   # external skills handled by the fetcher
    src="$(skills_dir_for "$REPO_DIR" "$scope" "$owner" "$name")"
    [[ -n "$src" && -d "$src" ]] || continue
    suffix="$(skills_link_suffix "$scope" "$owner")"
    dst="$SKILLS_DIR/${name}${suffix:+.$suffix}"
    link_path "$src" "$dst" "skills/${name}${suffix:+.$suffix}"
    _EXPECT_SKILL="${_EXPECT_SKILL}${name}${suffix:+.$suffix}"$'\n'
    linked_any=true
done <<< "$RESOLVED_TSV"
$linked_any || echo "  (no always-tier skills)"

# --------------------------------------------------------------------------
# External skills (fetched third-party) — when the registry declares any, or an installed
# one is left from when it did
# --------------------------------------------------------------------------

if { awk -F'\t' '$2=="external"{f=1} END{exit !f}' <<< "$RESOLVED_TSV" \
        || compgen -G "$SKILLS_DIR/*/.source-ref" >/dev/null || compgen -G "$(dirname "$SKILLS_DIR")/skills-optional/*/.source-ref" >/dev/null; } \
        && [[ -x "$SCRIPT_DIR/fetch-external-skills.sh" ]]; then
    echo ""; echo "External skills:"
    LEAVES_CSV="$(IFS=','; echo "${CONNECTED_LEAVES[*]:-}")"
    "$SCRIPT_DIR/fetch-external-skills.sh" "$SKILLS_DIR" --agent "$AGENT" --leaves "$LEAVES_CSV" || \
        echo "  (fetch-external-skills.sh failed — non-fatal)"
fi

# Prune managed in-tree skill symlinks no longer expected — a removed/off skill,
# or a link from a previous suffix scheme. External skills are fetched as real
# directories, not symlinks, so this loop never touches them.
for d in "$SKILLS_DIR"/*; do
    [[ -L "$d" ]] || continue
    bn="$(basename "$d")"
    case "$_EXPECT_SKILL" in
        *$'\n'"$bn"$'\n'*) ;;
        *) rm "$d"; echo "  - removed stale skill $bn" ;;
    esac
done

# --------------------------------------------------------------------------
# Optional-skills index
# --------------------------------------------------------------------------

# The three indexes below are build inputs for compose_context, not deliverables:
# every agent receives them through its own composed surface. Generate them into
# temp files and let each agent's branch decide what to persist — only Claude keeps
# durable copies, because its @-import manifest names them as real files on disk.
# An index that has nothing to list is expressed by removing its temp file, so the
# `[[ -f … ]]` guards downstream read as "was anything generated?".
INDEX_FILE="$(mktemp)"; TOOLS_INDEX_FILE="$(mktemp)"; KNOWLEDGE_INDEX_FILE="$(mktemp)"
trap 'rm -f "$INDEX_FILE" "$TOOLS_INDEX_FILE" "$KNOWLEDGE_INDEX_FILE"' EXIT

# install_index <tmp> <dest> <label> — persist a generated index onto a surface that
# reads it from disk. No temp means nothing was generated this run: clear whatever an
# earlier relink left at the destination so the surface never imports a stale index.
install_index() {
    local tmp="$1" dest="$2" label="$3"
    if [[ -f "$tmp" ]]; then
        cp "$tmp" "$dest"; echo "  ✓ $label"
    elif [[ -f "$dest" ]]; then
        rm -f "$dest"; echo "  - removed stale $label"
    fi
}

echo ""; echo "Optional skills index:"
if $REGISTRY_ACTIVE; then
    {
        cat <<'HEADER'
# Optional skills

Registered skills that are not auto-loaded. When the user names one or a task maps to a row, read its `SKILL.md` and follow it inline. A skill the user names that is not listed: `scripts/skills-status.sh --all`. Each row sits under its path, with the row's name in place of `<name>`.

HEADER
        while IFS= read -r _row; do
            [[ -n "$_row" ]] || continue
            name="${_row%%$'\t'*}";  _row="${_row#*$'\t'}"
            scope="${_row%%$'\t'*}"; _row="${_row#*$'\t'}"
            owner="${_row%%$'\t'*}"; _row="${_row#*$'\t'}"
            tier="${_row%%$'\t'*}"
            [[ "$tier" == "optional" ]] || continue
            if [[ "$scope" == "external" ]]; then
                src="$SKILLS_OPTIONAL_DIR/${name}.$(sanitize_suffix "$owner")"
                [[ -d "$src" ]] || continue
                local_path="${src#"$REPO_DIR"/}"
            else
                src="$(skills_dir_for "$REPO_DIR" "$scope" "$owner" "$name")"
                [[ -z "$src" || ! -d "$src" ]] && continue
                local_path="${src#"$REPO_DIR"/}"
            fi
            summary=""
            [[ -f "$src/SKILL.md" ]] && summary="$(index_row skill "$src/SKILL.md")"
            printf '%s\t%s\t%s\n' "$name" "$local_path/SKILL.md" "$summary"
        done <<< "$RESOLVED_TSV" | sort | index_render
    } > "$INDEX_FILE"
    echo "  ✓ generated"
else
    rm -f "$INDEX_FILE"
    echo "  SKIP (no registry in any connected scope)"
fi

# --------------------------------------------------------------------------
# Tools index — a flat catalog of every tool doc visible across the chain
# --------------------------------------------------------------------------
# Unlike skills, tools carry no tiers/force/owner: a doc's presence at a scope
# lists it for everyone in that chain. Connection state (which tools this machine
# has set up) lives separately in .exobrain.json; the index is a pure catalog, so
# it stays a function of committed docs and regenerates on the same relink triggers.
echo ""; echo "Tools index:"
TOOLS_TSV="$(tools_resolve "$REPO_DIR" "${CONNECTED_LEAVES[@]:-}")"
if [[ -n "$TOOLS_TSV" ]]; then
    {
        cat <<'HEADER'
# Tools

External systems the agent reads from or acts on, one self-contained doc each: read the doc before using the tool. Connecting a tool is a per-machine step (the `exobrain-tools` skill; state in `.exobrain.json`): when a task needs one that is not connected here, propose connecting it. Each row sits under its path, with the row's name in place of `<name>`.

HEADER
        while IFS= read -r _row; do
            [[ -n "$_row" ]] || continue
            name="${_row%%$'\t'*}"; path="${_row#*$'\t'}"
            printf '%s\t%s\t%s\n' "$name" "$path" "$(index_row tool "$REPO_DIR/$path")"
        done <<< "$TOOLS_TSV" | index_render
    } > "$TOOLS_INDEX_FILE"
    echo "  ✓ generated"
else
    rm -f "$TOOLS_INDEX_FILE"
    echo "  SKIP (no tool docs in any connected scope)"
fi

# --------------------------------------------------------------------------
# Mounts — shared knowledge repositories this instance reads from a local
# checkout. mounts.json (tracked) declares each mount with its charter, and the
# gitignored local/mounts.json a mount the tracked tree must not name; .exobrain.json
# (per machine) enables it and may point it at an existing checkout
# (skills-registry.sh § Mounts). Only the domains the charter holds are indexed,
# and each row's summary is the charter's own one-line description — written by
# this instance's people — so no text the mount's audience writes reaches an
# auto-loaded surface. A domain the checkout carries outside the charter, a held
# domain the checkout lacks, and framework files in the checkout are reported here
# and never indexed. A mount that is declared but not usable here still gets a
# section, so the agent reads the gap as "not here" rather than as missing
# knowledge. See knowledge/exobrain/mounts.md.
echo ""; echo "Mounts:"
MOUNTS_INDEX_FILE="$(mktemp)"
MOUNT_DOMAIN_DIRS=()   # each indexed mounted domain's dir, for OpenClaw's recall paths
trap 'rm -f "$INDEX_FILE" "$TOOLS_INDEX_FILE" "$KNOWLEDGE_INDEX_FILE" "$MOUNTS_INDEX_FILE"' EXIT
if ! mounts_merged_json "$REPO_DIR" >/dev/null 2>&1; then
    echo "  ! mounts.json or local/mounts.json is not valid JSON — no mounts indexed (scripts/validate-exobrain.sh names the error)"
else
    MOUNTS_ROWS="$(mounts_list "$REPO_DIR")"
    [[ -n "$MOUNTS_ROWS" ]] || echo "  (none declared)"
    while IFS=$'\x1f' read -r m_name m_repo m_audience m_purpose m_holds; do
        [[ -n "$m_name" ]] || continue
        if ! mount_name_ok "$m_name"; then
            echo "  ! '$m_name' is not a kebab-case mount name — skipped"; continue
        fi
        m_dir="$(mount_dir "$REPO_DIR" "$m_name")"
        m_purpose="${m_purpose//|/\\|}"
        m_state=""
        if ! mount_enabled "$REPO_DIR" "$m_name"; then
            m_state="not enabled on this machine"
        elif [[ ! -d "$m_dir/knowledge" ]]; then
            m_state="enabled, but there is no checkout with a knowledge/ at \`$m_dir\`"
        fi
        if [[ -n "$m_state" ]]; then
            echo "  - $m_name: ${m_state//\`/} — see scripts/mounts.sh status"
            {
                printf '\n## Mounted: %s — not available here\n\n' "$m_name"
                printf '%s. Readable by **%s** — `%s`. %s, so none of its knowledge domains are listed. ' \
                    "${m_purpose:-A shared knowledge repository}" "$m_audience" "$m_repo" \
                    "$(tr '[:lower:]' '[:upper:]' <<< "${m_state:0:1}")${m_state:1}"
                printf 'If a task needs them, propose `scripts/mounts.sh enable %s` to the human.\n' "$m_name"
            } >> "$MOUNTS_INDEX_FILE"
            continue
        fi
        m_count=0
        {
            printf '\n## Mounted: %s — %s\n\n' "$m_name" "${m_purpose:-a shared knowledge repository}"
            printf 'Readable by **%s**. A separate repository, `%s`, checked out at `%s`. Never edit or commit in that checkout: change it in a worktree (`scripts/mounts.sh worktree %s <branch>`) and land with `scripts/land.sh --repo <worktree>`. Cite a file there as `%s:<path>`. Rules: root `AGENTS.md` § Mounts.\n\n' \
                "$m_audience" "$m_repo" "$m_dir" "$m_name" "$m_name"
            # Rows carry the bare domain name (the heading names the mount), under the
            # checkout's README path: repo-relative when the checkout sits inside this one.
            m_rows=""
            while IFS=$'\t' read -r d_name d_readme; do
                [[ -n "$d_name" ]] || continue
                d_desc="$(index_one_liner "$(mount_hold_description "$REPO_DIR" "$m_name" "$d_name")")"
                m_rows+="$d_name"$'\t'"${d_readme#"$REPO_DIR"/}"$'\t'"$d_desc"$'\n'
                MOUNT_DOMAIN_DIRS+=("$(dirname "$d_readme")"); m_count=$((m_count + 1))
            done < <(mount_domains "$m_dir" "$m_holds")
            [[ -z "$m_rows" ]] || printf '%s' "$m_rows" | index_render
        } >> "$MOUNTS_INDEX_FILE"
        echo "  ✓ $m_name: $m_count domain(s) from $m_dir"
        while IFS=' ' read -r d_kind d_name; do
            [[ -n "$d_kind" ]] || continue
            case "$d_kind" in
                unheld)  echo "  ! $m_name: knowledge/$d_name in the checkout is outside the charter's holds — not indexed" ;;
                missing) echo "  ! $m_name: held domain '$d_name' has no knowledge/$d_name/README.md in the checkout" ;;
            esac
        done < <(mount_charter_drift "$m_dir" "$m_holds")
        if mount_has_framework "$m_dir"; then
            echo "  ! $m_name: the checkout carries framework files (AGENTS.md, scripts/, skills/, people/, tools/) — a mount is a content-only repository"
        fi
    done <<< "$MOUNTS_ROWS"
fi

# --------------------------------------------------------------------------
# Knowledge index — this checkout's knowledge areas, then each mount's
# --------------------------------------------------------------------------
# This checkout's domains are root-only, unscoped content (no tiers, force, owner,
# or overlays), so its part of the index is a plain glob of knowledge/*/README.md —
# name + the first sentence of each README's frontmatter summary. Auto-loaded like the tools
# index so the agent knows which areas of *your* world it can draw on instead of
# answering cold; read the domain's README before reasoning about it. The mounted
# sections built above follow. A pure function of committed docs and this machine's
# mount state, regenerated on every relink. (Empty with neither.)
echo ""; echo "Knowledge index:"
KNOWLEDGE_TSV="$(knowledge_resolve "$REPO_DIR")"
if [[ -n "$KNOWLEDGE_TSV" || -s "$MOUNTS_INDEX_FILE" ]]; then
    {
        cat <<'HEADER'
# Knowledge domains

What *you* know, area by area, kept current: read a domain's `README.md` before reasoning about that area. Time-bound work lives in `workspaces/`. Each row sits under its path, with the row's name in place of `<name>`.
HEADER
        if [[ -n "$KNOWLEDGE_TSV" ]]; then
            echo ""
            while IFS= read -r _row; do
                [[ -n "$_row" ]] || continue
                name="${_row%%$'\t'*}"; path="${_row#*$'\t'}"
                printf '%s\t%s\t%s\n' "$name" "$path" "$(index_row domain "$REPO_DIR/$path")"
            done <<< "$KNOWLEDGE_TSV" | index_render
        fi
        cat "$MOUNTS_INDEX_FILE"
    } > "$KNOWLEDGE_INDEX_FILE"
    echo "  ✓ generated"
else
    rm -f "$KNOWLEDGE_INDEX_FILE"
    echo "  SKIP (no knowledge/ in this checkout and no mounts)"
fi

# --------------------------------------------------------------------------
# Per-agent injection of scope specs into the agent surface
# --------------------------------------------------------------------------
# compose_context emits the connected chain's deeper-scope specs — each scope's
# AGENTS.md plus this agent's sidecar, shallow→deep — followed by the optional-
# skills index and the tools index, as one stream. The global scope (root AGENTS.md
# + root sidecar) is auto-loaded by the agent and is deliberately omitted. Shared by
# all backends so the composition lives in one place; only the delivery below differs.
compose_context() {
    for scope in ${CHAIN[@]+"${CHAIN[@]}"}; do
        [[ "$scope" == "global" ]] && continue
        if [[ -f "$REPO_DIR/$scope/AGENTS.md" ]]; then
            echo "<!-- scope: $scope -->"; echo ""; cat "$REPO_DIR/$scope/AGENTS.md"; echo ""
        fi
        if [[ -f "$REPO_DIR/$scope/$AGENT_SIDECAR" ]]; then
            echo "<!-- scope: $scope — $AGENT -->"; echo ""; cat "$REPO_DIR/$scope/$AGENT_SIDECAR"; echo ""
        fi
    done
    if [[ -f "$INDEX_FILE" ]]; then
        echo "<!-- optional-skills index -->"; echo ""; cat "$INDEX_FILE"; echo ""
    fi
    if [[ -f "$TOOLS_INDEX_FILE" ]]; then
        echo "<!-- tools index -->"; echo ""; cat "$TOOLS_INDEX_FILE"; echo ""
    fi
    if [[ -f "$KNOWLEDGE_INDEX_FILE" ]]; then
        echo "<!-- knowledge index -->"; echo ""; cat "$KNOWLEDGE_INDEX_FILE"; echo ""
    fi
}

# compose_scope_manifest emits one @-import line per deeper-scope spec (each scope's
# AGENTS.md plus this agent's sidecar, shallow→deep) — for an agent that resolves
# recursive @-imports (Claude). It references the committed source files by path
# rather than copying them, so scope edits show up live without a recompose. Paths
# are RELATIVE to the manifest's home (.claude/, one level under REPO_DIR) — relative
# not absolute so a copied checkout (test sandbox, worktree) still resolves them. The
# global scope (root AGENTS.md + root sidecar) loads via the checked-in root CLAUDE.md
# and is deliberately omitted, matching compose_context.
compose_scope_manifest() {
    echo "<!-- Auto-generated by connect-agent.sh — do not edit; regenerated on relink. -->"
    echo "<!-- @-import manifest of connected-scope specs (live source files, by reference). -->"
    echo ""
    # `if` blocks, not a trailing `[[ … ]] && echo`: a conditional that tests false
    # returns 1, which under `set -e` aborts at the `… > file` call site whenever the
    # last scope lacks a sidecar. An `if` whose test fails returns 0, so the function
    # always succeeds (matching compose_context's style).
    for scope in ${CHAIN[@]+"${CHAIN[@]}"}; do
        [[ "$scope" == "global" ]] && continue
        if [[ -f "$REPO_DIR/$scope/AGENTS.md" ]];      then echo "@../$scope/AGENTS.md"; fi
        if [[ -f "$REPO_DIR/$scope/$AGENT_SIDECAR" ]]; then echo "@../$scope/$AGENT_SIDECAR"; fi
    done
}

case "$AGENT" in
    claude)
        # Claude's own surface — never a file another agent also writes. Claude
        # resolves recursive @-imports, so reference the live source specs through a
        # manifest (no inlined copy: scope edits show up without a recompose) plus the
        # agent-filtered optional-skills index and the tools index. The generated
        # .claude/CLAUDE.md @-imports them; the root spec loads via the checked-in root
        # CLAUDE.md (@AGENTS.md), so global stays out of the manifest.
        echo ""; echo "Composing Claude context surface …"
        compose_scope_manifest > "$TARGET_DIR/connected-scopes.md"
        echo "  ✓ .claude/connected-scopes.md (manifest of source specs)"
        # Claude is the one surface that reads the indexes as files: the manifest
        # @-imports them by name, so they need durable copies in the in-repo
        # (gitignored) .claude/ that travels with the checkout.
        install_index "$INDEX_FILE"           "$TARGET_DIR/optional-skills.md" ".claude/optional-skills.md"
        install_index "$TOOLS_INDEX_FILE"     "$TARGET_DIR/tools-index.md"     ".claude/tools-index.md"
        install_index "$KNOWLEDGE_INDEX_FILE" "$TARGET_DIR/knowledge-index.md" ".claude/knowledge-index.md"
        {
            echo "@connected-scopes.md"
            # `if`, not `&& printf`: when an index is absent the trailing conditional
            # would return 1 and trip `set -e` at the `} > file` redirection.
            if [[ -f "$INDEX_FILE" ]]; then echo "@optional-skills.md"; fi
            if [[ -f "$TOOLS_INDEX_FILE" ]]; then echo "@tools-index.md"; fi
            if [[ -f "$KNOWLEDGE_INDEX_FILE" ]]; then echo "@knowledge-index.md"; fi
        } > "$TARGET_DIR/CLAUDE.md"
        echo "  ✓ .claude/CLAUDE.md"
        # Supersedes the earlier single inlined file; drop one an old connect left behind.
        rm -f "$TARGET_DIR/AGENTS.override.md"

        # Disable Claude Code's auto-memory — this exobrain provides context via
        # AGENTS.md/CLAUDE.md, so the separate auto-memory layer just adds drift.
        # settings.local.json is gitignored (per-machine); merge to preserve other keys.
        settings="$TARGET_DIR/settings.local.json"
        if command -v jq >/dev/null 2>&1; then
            if [[ -f "$settings" ]]; then
                jq '.autoMemoryEnabled = false' "$settings" > "${settings}.tmp" && mv "${settings}.tmp" "$settings"
            else
                echo '{"autoMemoryEnabled": false}' | jq . > "$settings"
            fi
            echo "  ✓ settings.local.json (autoMemoryEnabled: false)"
        else
            echo "  SKIP settings.local.json (jq not installed)"
        fi
        ;;
    codex)
        # Codex reads AGENTS.override.md natively and it outranks AGENTS.md at the
        # same directory level, so the whole composition lands in one in-repo
        # AGENTS.override.md (gitignored, per-machine). Because the override
        # supersedes the root AGENTS.md Codex would otherwise read, the root spec
        # (and the root sidecar) is prepended ahead of the shared deeper-scope
        # content — nothing carries over from the bare AGENTS.md once it exists.
        OVERRIDE="$REPO_DIR/AGENTS.override.md"
        OVERRIDE_TMP="$(mktemp "$REPO_DIR/.codex-context.XXXXXX")"
        trap 'rm -f "$INDEX_FILE" "$TOOLS_INDEX_FILE" "$KNOWLEDGE_INDEX_FILE" "$MOUNTS_INDEX_FILE" "$OVERRIDE_TMP"' EXIT
        echo ""; echo "Generating $(basename "$OVERRIDE") (Codex reads it natively) …"
        {
            echo "<!-- Auto-generated by connect-agent.sh — do not edit; regenerated on relink. -->"; echo ""
            echo "<!-- scope: global -->"; echo ""; cat "$REPO_DIR/AGENTS.md"; echo ""
            if [[ -f "$REPO_DIR/$AGENT_SIDECAR" ]]; then
                echo "<!-- scope: root ($AGENT) -->"; echo ""; cat "$REPO_DIR/$AGENT_SIDECAR"; echo ""
            fi
            compose_context
        } > "$OVERRIDE_TMP"
        # Replace an inherited worktree symlink, never write through it into main.
        mv -f "$OVERRIDE_TMP" "$OVERRIDE"
        echo "  ✓ $(basename "$OVERRIDE")"

        ;;
    openclaw)
        # OpenClaw has no import primitive, and its sessions start in its own
        # workspace, whose AGENTS.md it injects as the agent's operating
        # instructions — the exobrain's root AGENTS.md is never on its path. So the
        # connector owns that file: a fixed header, then the whole composition in a
        # marker block — the global scope (root AGENTS.md, then the root sidecar)
        # ahead of the deeper-scope content. USER.md is not a target: OpenClaw caps
        # what it injects of that file at a fixed size no setting lifts, keeping a
        # head and a tail and dropping the middle.
        DEST="$TARGET_DIR/AGENTS.md"
        echo ""; echo "Writing the workspace files …"
        CONTENT_TMP="$(mktemp)"
        {
            echo "<!-- scope: root -->"; echo ""; cat "$REPO_DIR/AGENTS.md"; echo ""
            if [[ -f "$REPO_DIR/$AGENT_SIDECAR" ]]; then
                echo "<!-- scope: root ($AGENT) -->"; echo ""; cat "$REPO_DIR/$AGENT_SIDECAR"; echo ""
            fi
            compose_context
        } > "$CONTENT_TMP"
        mkdir -p "$TARGET_DIR"
        write_openclaw_agents_md "$DEST" "$CONTENT_TMP"
        rm -f "$CONTENT_TMP"
        # COMPAT 0002 (remove after 2027-03-13) — see remove_block.
        remove_block "$TARGET_DIR/USER.md" "exobrain" "USER.md"
        write_openclaw_soul_stub "$TARGET_DIR"
        warn_openclaw_injected_files "$TARGET_DIR"
        check_openclaw_bootstrap_size "$DEST"
        ignore_raw_memory_capture "$TARGET_DIR"
        ;;
esac

# --wire-sandbox stops here. Everything above writes only inside the checkout
# (the in-repo .claude surface, or the in-repo AGENTS.override.md for codex) or a
# *_HOME-overridden copy dir (openclaw's AGENTS.md — the guard at TARGET_DIR selection
# refuses to run without the override); the connect marker and git hooks below are
# the first writes outside it. Truncating here — not forking a parallel wiring
# path — keeps a sandbox's surface identical to a full connect's.
if $WIRE_SANDBOX; then
    echo ""; echo "✓ Wired $AGENT context surface (no out-of-dir writes)."
    exit 0
fi

# --------------------------------------------------------------------------
# Marker (first run only; Codex's .codex/ directory holds its generated project
# config, rewritten on every run) + hooks (every run, so template fixes reach
# already-connected checkouts — the post-merge relink refreshes them after a
# pull; see machinery.md § Git hooks). The tmp-then-mv write is atomic, so a
# hook may safely rewrite itself mid-run.
# --------------------------------------------------------------------------

if [[ "$AGENT" == codex ]]; then
    # COMPAT 0003 (remove after 2027-01-31) — Codex's marker was a zero-byte .codex file; the project config needs a directory there.
    if [[ -f "$MARKER" && ! -s "$MARKER" ]]; then rm -f "$MARKER"; fi
    mkdir -p "$MARKER"
    if [[ -x "$REPO_DIR/scripts/session-path.sh" ]]; then
        "$REPO_DIR/scripts/session-path.sh" codex
        echo "  ✓ .codex/config.toml (Codex's PATH and zsh options for this checkout)"
    fi
elif ! $RELINK; then
    mkdir -p "$(dirname "$MARKER")"; touch "$MARKER"
fi
install_hook

# --------------------------------------------------------------------------
# OpenClaw runtime config — what the linked surface needs from openclaw.json
# --------------------------------------------------------------------------
# OpenClaw skips a workspace skill symlink whose target lies outside the
# workspace unless the target's root is trusted, and its Skill Workshop would
# otherwise author skills into the workspace beside the exobrain's. These keys
# are reconciled through `openclaw config set` — lists as a union, so entries
# the human added stay:
#   skills.load.allowSymlinkTargets  ∪= the real parent dir of every linked skill
#   tools.deny                       ∪= skill_workshop
#   plugins.entries.skill-workshop.config.autonomous.mode = off
#   memory.search.extraPaths         ∪= this checkout's knowledge/, by depth,
#                                        and each indexed mounted domain
#   tools.exec.pathPrepend           = this checkout's scripts/ directories, then the
#                                        entries the human added; another checkout's go
# The extraPaths entries put the knowledge domains in reach of the runtime's own
# semantic recall, which otherwise indexes only the workspace's memory/ — leaving
# the cheap retrieval path over raw session capture while current truth needed a
# deliberate read. One entry per directory depth, because a domain's `_raw/` and
# `_meta/` hold source captures and open questions, not current truth, and the
# indexer's glob has no way to exclude a path segment: negation (`!(_raw)`) is
# unsupported and silently degrades to matching everything, while a leading
# character class does exclude, so each depth is matched positively with
# `[!_]*` segments. Depth 4 is one past the deepest domain file today, so a new
# nesting level is indexed without a connector change.
# pathPrepend is ordered, first match wins, and global to the OpenClaw install: the last
# checkout connected for OpenClaw is the one on its PATH.
# Two more are floors: the written AGENTS.md outgrows OpenClaw's per-file bootstrap
# budget (20000 chars by default), past which only a head and a tail are injected,
# so the budgets are raised to hold it; a larger human-set value stays. The per-file
# floor is OPENCLAW_BOOTSTRAP_MAX_CHARS, which the size check after the write
# measures against.
#   agents.defaults.bootstrapMaxChars       >= 80000
#   agents.defaults.bootstrapTotalMaxChars  >= 160000
# The rest keep the runtime thin, so the exobrain is what shapes the agent
# (OPENCLAW.md § Thin runtime): the dreaming sweep rewrites MEMORY.md nightly, the
# pre-compaction flush writes memory the model then recalls, every bundled skill
# rides into the prompt unless an allowlist names the exobrain's, and the OpenAI
# plugin layers a tone of its own over the routes it serves.
#   plugins.entries.memory-core.config.dreaming.enabled   = false
#   agents.defaults.compaction.memoryFlush.enabled        = false
#   agents.defaults.skills                               ∪= the frontmatter name of every linked skill
#   plugins.entries.openai.config.personality             = off  (only when that plugin is configured)
# Nothing is written when the config already matches. Sits below the
# --wire-sandbox cutoff (it writes the runtime's own config) and degrades open
# when the CLI is absent, so a checkout wires the same without the runtime
# installed. OPENCLAW_BIN overrides the binary (the unit suite points it at a fake).
#
# The current values come from one read of the config file (`openclaw config file`
# names it; strict JSON), not one `config get` per key: every CLI call starts the
# runtime and makes a gateway round-trip, seconds each, and a relink after a pull
# waits on all of them. When the file cannot be read or parsed — an older CLI
# without `config file`, a config that is not strict JSON — each key is fetched
# with its own call.
OC_CONFIG=""   # the config as JSON once read; empty when the per-key path is in use
oc_load_config() {  # <bin> → sets OC_CONFIG from the config file, or leaves it empty
    local f
    OC_CONFIG=""
    f="$("$1" config file 2>/dev/null)" || return 0
    [[ -n "$f" && -r "$f" ]] || return 0
    OC_CONFIG="$(jq -c . "$f" 2>/dev/null)" || OC_CONFIG=""
}
oc_get() {  # <bin> <path> → the value as JSON, or null
    if [[ -n "$OC_CONFIG" ]]; then
        # getpath alone: `// null` would turn a stored false into null and the key
        # would be rewritten on every relink.
        jq -c --arg p "$2" 'getpath($p | split("."))' <<< "$OC_CONFIG" 2>/dev/null || echo null
    else
        local v
        v="$("$1" config get "$2" --json 2>/dev/null)" || v=null
        jq -c . <<< "$v" 2>/dev/null || echo null
    fi
}
oc_get_list() {  # <bin> <path> → JSON array; [] when unset or not a list
    jq -c 'if type == "array" then . else [] end' <<< "$(oc_get "$1" "$2")" 2>/dev/null || echo '[]'
}
configure_openclaw_runtime() {
    local bin="${OPENCLAW_BIN:-openclaw}"
    echo ""; echo "OpenClaw runtime config:"
    if ! command -v "$bin" >/dev/null 2>&1; then
        echo "  ! openclaw CLI not found — skipped (trusted skill symlink roots, Skill Workshop off, bootstrap budgets, runtime memory off, skill allowlist, scripts/ on PATH); run --relink once it is installed"
        return 0
    fi
    oc_load_config "$bin"
    local d target n roots=() names=()
    for d in "$SKILLS_DIR"/*; do
        [[ -L "$d" && -d "$d" ]] || continue
        target="$(cd "$d" && pwd -P)" || continue
        roots+=("$(dirname "$target")")
        # The name OpenClaw exposes the skill under: its frontmatter `name`, else the
        # link's own name without the `.<home-scope>` suffix the linker adds.
        n=""
        if [[ -f "$d/SKILL.md" ]]; then
            n="$(sed -n 's/^name:[[:space:]]*"\{0,1\}\([^"]*\)"\{0,1\}[[:space:]]*$/\1/p' "$d/SKILL.md" | head -1)"
        fi
        if [[ -z "$n" ]]; then n="$(basename "$d")"; n="${n%%.*}"; fi
        names+=("$n")
    done
    local want_roots cur_roots new_roots cur_deny new_deny cur_mode ops='[]'
    want_roots="$(printf '%s\n' ${roots[@]+"${roots[@]}"} | jq -R 'select(length > 0)' | jq -sc 'unique')"
    cur_roots="$(oc_get_list "$bin" skills.load.allowSymlinkTargets)"
    new_roots="$(jq -nc --argjson a "$cur_roots" --argjson b "$want_roots" '($a + $b) | unique')"
    if [[ "$(jq -c 'unique' <<< "$cur_roots")" != "$new_roots" ]]; then
        ops="$(jq -c --argjson v "$new_roots" '. + [{path: "skills.load.allowSymlinkTargets", value: $v}]' <<< "$ops")"
    fi
    cur_deny="$(oc_get_list "$bin" tools.deny)"
    new_deny="$(jq -nc --argjson a "$cur_deny" '($a + ["skill_workshop"]) | unique')"
    if [[ "$(jq -c 'unique' <<< "$cur_deny")" != "$new_deny" ]]; then
        ops="$(jq -c --argjson v "$new_deny" '. + [{path: "tools.deny", value: $v}]' <<< "$ops")"
    fi
    # This checkout's scripts/ on the PATH of every command OpenClaw runs.
    if [[ -x "$REPO_DIR/scripts/session-path.sh" ]]; then
        local cur_prepend new_prepend
        cur_prepend="$(oc_get_list "$bin" tools.exec.pathPrepend)"
        new_prepend="$("$REPO_DIR/scripts/session-path.sh" openclaw "$cur_prepend")"
        if [[ -n "$new_prepend" && "$cur_prepend" != "$new_prepend" ]]; then
            ops="$(jq -c --argjson v "$new_prepend" '. + [{path: "tools.exec.pathPrepend", value: $v}]' <<< "$ops")"
        fi
    fi
    # The bundled plugin defaults to auto even when its config entry is absent.
    local workshop_mode_path='plugins.entries.skill-workshop.config.autonomous.mode'
    cur_mode="$(oc_get "$bin" "$workshop_mode_path")"
    if [[ "$cur_mode" != '"off"' ]]; then
        ops="$(jq -c --arg p "$workshop_mode_path" '. + [{path: $p, value: "off"}]' <<< "$ops")"
    fi
    # Union by entry, so a path the human added stays and ours is not duplicated.
    # Each indexed mounted domain gets the same four depths rooted one level down,
    # at the domain itself, since a mount's skipped domains sit beside the kept ones.
    if [[ -d "$REPO_DIR/knowledge" || ${#MOUNT_DOMAIN_DIRS[@]} -gt 0 ]]; then
        local cur_paths want_paths new_paths mounted_json='[]'
        if [[ ${#MOUNT_DOMAIN_DIRS[@]} -gt 0 ]]; then
            mounted_json="$(printf '%s\n' ${MOUNT_DOMAIN_DIRS[@]+"${MOUNT_DOMAIN_DIRS[@]}"} | jq -R . | jq -sc .)"
        fi
        want_paths="$(jq -nc --arg d "$REPO_DIR/knowledge" --argjson local "$([[ -d "$REPO_DIR/knowledge" ]] && echo true || echo false)" \
            --argjson mounted "$mounted_json" '
            (if $local then [
                "[!_]*/*.md",
                "[!_]*/[!_]*/*.md",
                "[!_]*/[!_]*/[!_]*/*.md",
                "[!_]*/[!_]*/[!_]*/[!_]*/*.md"
            ] | map({path: $d, pattern: .}) else [] end)
            + [$mounted[] as $m | (
                "*.md",
                "[!_]*/*.md",
                "[!_]*/[!_]*/*.md",
                "[!_]*/[!_]*/[!_]*/*.md"
            ) | {path: $m, pattern: .}]')"
        cur_paths="$(oc_get_list "$bin" memory.search.extraPaths)"
        new_paths="$(jq -nc --argjson a "$cur_paths" --argjson b "$want_paths" '($a + $b) | unique')"
        if [[ "$(jq -c 'unique' <<< "$cur_paths")" != "$new_paths" ]]; then
            ops="$(jq -c --argjson v "$new_paths" '. + [{path: "memory.search.extraPaths", value: $v}]' <<< "$ops")"
        fi
    fi
    local spec key floor cur
    for spec in "agents.defaults.bootstrapMaxChars $OPENCLAW_BOOTSTRAP_MAX_CHARS" \
                "agents.defaults.bootstrapTotalMaxChars $OPENCLAW_BOOTSTRAP_TOTAL_MAX_CHARS"; do
        key="${spec% *}"; floor="${spec#* }"
        cur="$(jq -r 'if type == "number" then floor else 0 end' <<< "$(oc_get "$bin" "$key")" 2>/dev/null || true)"
        [[ "$cur" =~ ^[0-9]+$ ]] || cur=0
        if (( cur < floor )); then
            ops="$(jq -c --arg k "$key" --argjson v "$floor" '. + [{path: $k, value: $v}]' <<< "$ops")"
        fi
    done
    # Runtime-written memory off. An unset key means the runtime's default, which is
    # on for both, so each is written false until it reads false.
    for key in plugins.entries.memory-core.config.dreaming.enabled agents.defaults.compaction.memoryFlush.enabled; do
        if [[ "$(oc_get "$bin" "$key")" != "false" ]]; then
            ops="$(jq -c --arg k "$key" '. + [{path: $k, value: false}]' <<< "$ops")"
        fi
    done
    # Only exobrain skills in the prompt: the allowlist names every linked skill,
    # unioned with a list the human set; left unset, every bundled skill rides along.
    local want_skills cur_skills new_skills
    want_skills="$(printf '%s\n' ${names[@]+"${names[@]}"} | jq -R 'select(length > 0)' | jq -sc 'unique')"
    cur_skills="$(oc_get_list "$bin" agents.defaults.skills)"
    new_skills="$(jq -nc --argjson a "$cur_skills" --argjson b "$want_skills" '($a + $b) | unique')"
    if [[ "$(oc_get "$bin" agents.defaults.skills)" == "null" || "$(jq -c 'unique' <<< "$cur_skills")" != "$new_skills" ]]; then
        ops="$(jq -c --argjson v "$new_skills" '. + [{path: "agents.defaults.skills", value: $v}]' <<< "$ops")"
    fi
    # The OpenAI plugin's tone layer off, where that plugin is configured at all.
    if [[ "$(jq -r 'type' <<< "$(oc_get "$bin" plugins.entries.openai)" 2>/dev/null)" == "object" \
          && "$(oc_get "$bin" plugins.entries.openai.config.personality)" != '"off"' ]]; then
        ops="$(jq -c '. + [{path: "plugins.entries.openai.config.personality", value: "off"}]' <<< "$ops")"
    fi
    if [[ "$ops" == "[]" ]]; then echo "  ✓ already reconciled"; return 0; fi
    local out
    if out="$("$bin" config set --batch-json "$ops" 2>&1)"; then
        jq -r '.[] | "  ✓ " + .path' <<< "$ops"
    else
        echo "  ! openclaw config set failed — connect continues"
        sed 's/^/      /' <<< "$out"
    fi
}
# A model routed through the Claude CLI runtime runs inside Claude Code, which loads
# the runtime user's own Claude settings and its auto-memory for the workspace
# directory — one more file the agent writes for itself and reads back untested.
# Off in those settings when the config routes any model that way; nothing is
# touched when it doesn't, when the config file could not be read, or when Claude
# is not set up for this user.
disable_claude_auto_memory() {
    local f="$HOME/.claude/settings.json" routed
    [[ -n "$OC_CONFIG" && -d "$HOME/.claude" ]] || return 0
    routed="$(jq -r '[.. | objects | select(has("agentRuntime")) | .agentRuntime.id? // empty] | index("claude-cli") != null' <<< "$OC_CONFIG" 2>/dev/null || echo false)"
    [[ "$routed" == "true" ]] || return 0
    if [[ -f "$f" ]] && [[ "$(jq -r '.autoMemoryEnabled' "$f" 2>/dev/null)" == "false" ]]; then
        echo "  ✓ Claude auto-memory off for the Claude CLI runtime"; return 0
    fi
    local cur='{}'
    if [[ -s "$f" ]]; then
        if ! cur="$(jq -ces 'if length == 1 and (.[0] | type) == "object" then .[0] else error("no single object") end' "$f" 2>/dev/null)"; then
            echo "  ! $f cannot be read as settings, so it is left as it is — fix it, then relink to turn Claude auto-memory off"
            return 0
        fi
    fi
    # Written through the name, so a settings file that is a link stays one.
    jq '.autoMemoryEnabled = false' <<< "$cur" > "${f}.tmp" && cat "${f}.tmp" > "$f"; rm -f "${f}.tmp"
    echo "  ✓ Claude auto-memory off for the Claude CLI runtime ($f)"
}
if [[ "$AGENT" == "openclaw" ]]; then configure_openclaw_runtime; disable_claude_auto_memory; fi

# The crons.json registries are the source of truth for the runtime's scheduler, so a
# connect or relink reconciles them: a registry change that arrives with a pull takes
# effect through the pull hooks, with no separate command. Only the connected chain's
# registries — a machine runs the jobs its own scopes declare — and only when the chain
# holds one: a checkout whose chain declares no jobs never touches the scheduler, so a
# relink that resolved no scopes cannot empty it. From the main checkout (a job's
# {ROOT} must outlive a worktree), below the --wire-sandbox cutoff, and degrading open
# like the runtime config above.
sync_openclaw_crons() {
    local script="$REPO_DIR/scripts/openclaw-cron-sync.py" bin="${OPENCLAW_BIN:-openclaw}"
    local scope dir scopes="" declared=false out
    [[ -x "$script" && -d "$REPO_DIR/.git" ]] || return 0
    for scope in ${CHAIN[@]+"${CHAIN[@]}"}; do
        if [[ "$scope" == "global" ]]; then dir="$REPO_DIR"; else dir="$REPO_DIR/$scope"; scopes="${scopes:+$scopes,}$scope"; fi
        [[ -f "$dir/crons.json" ]] && declared=true
    done
    $declared || return 0
    echo ""; echo "Scheduled jobs:"
    if ! command -v python3 >/dev/null 2>&1 || ! command -v "$bin" >/dev/null 2>&1; then
        echo "  ! python3 or the openclaw CLI not found — skipped; run --relink once both are installed"
        return 0
    fi
    if out="$("$script" --scopes "$scopes" 2>&1)"; then
        grep -E '^(add|edit|rm|in sync|synced)' <<< "$out" | sed 's/^/  ✓ /'
    else
        echo "  ! cron sync failed — connect continues"
        tail -n 5 <<< "$out" | sed 's/^/      /'
    fi
}
if [[ "$AGENT" == "openclaw" ]]; then sync_openclaw_crons; fi

# --------------------------------------------------------------------------
# Scope hooks — a connected scope extending the connect with its own setup
# --------------------------------------------------------------------------
# Each scope in the chain carrying an executable scripts/connect-agent.sh (every
# agent) or scripts/connect-agent.<agent>.sh (that agent alone) gets it run,
# shallow→deep, as: <hook> <agent> <target-dir> <scope-dir>. Both run when both
# exist, universal first. The global scope is skipped — its scripts/connect-agent.sh
# is this connector, so running it as a hook would recurse.
#
# They run below the --wire-sandbox cutoff because a hook is arbitrary code
# with its own write surface, and a sandbox wiring promises none. A failing hook is
# reported with its output and the connect carries on: one scope's extra must not
# cost the human their wiring — which is why every loop tail below is an `if`
# block rather than a trailing `[[ … ]] && …`, whose false status would become
# the loop's, ride both loops out of the function, and abort the connect at the
# bare call site under `set -e`.
run_scope_hooks() {
    local scope hook output line status announced=false
    for scope in ${CHAIN[@]+"${CHAIN[@]}"}; do
        if [[ "$scope" == "global" ]]; then continue; fi
        for hook in "$REPO_DIR/$scope/scripts/connect-agent.sh" \
                    "$REPO_DIR/$scope/scripts/connect-agent.$AGENT.sh"; do
            [[ -x "$hook" ]] || continue
            if ! $announced; then echo ""; echo "Scope hooks:"; announced=true; fi
            output="$("$hook" "$AGENT" "$TARGET_DIR" "$REPO_DIR/$scope" 2>&1)" && status=0 || status=$?
            if [[ $status -eq 0 ]]; then
                echo "  ✓ $scope/scripts/$(basename "$hook")"
            else
                echo "  ! $scope/scripts/$(basename "$hook") failed (exit $status) — connect continues"
                while IFS= read -r line; do
                    if [[ -n "$line" ]]; then echo "      $line"; fi
                done <<< "$output"
            fi
        done
    done
}
run_scope_hooks

echo ""; echo "✓ Connected $AGENT."
