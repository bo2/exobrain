#!/usr/bin/env bash
# skills-registry.sh — resolve effective skills tiers for a connected agent.
#
# Format (declaration / override model)
# -------------------------------------
# A skills.json lives in a scope directory and holds two record kinds:
#
#   DECLARATION (no `from`) — introduces a skill that lives in THIS scope's
#       skills/<name>/ folder. The folder is its home scope, so a declaration
#       carries no scope field. Holds `owner` (who to ask; also whose connection
#       auto-enables it), a recommended `tier`, and an optional `force` flag.
#   OVERRIDE (`from` set) — references a skill declared in another scope (`from`
#       = that home scope, or "external") and sets a tier for the referencing
#       scope. Used to opt in (any tier) or opt out (`off`).
#
# Resolution reads the skills.json of every scope in the connected chain (see
# build_scope_chain) shallow (global) → deep, keyed by the skill's identity
# (home-scope + name, or external + name + owner):
#
#   - a declaration contributes its tier IFF `force` is true OR `owner` is one of
#     the connecting user's self ids (a connected person-scope leaf basename);
#   - an override always contributes its tier (including `off`);
#   - the deepest contribution wins; a skill with no contribution is off.
#
# Placement therefore expresses only POTENTIAL audience — a skill dropped in a
# shared scope reaches just its owner until someone sets `force` (a reviewed act)
# or another scope overrides it in. Everyone else discovers it via
# `skills-status.sh --all` and opts in with an override.
#
# Scope model (generalized — a scope is any dir with an AGENTS.md)
# ---------------------------------------------------------------
# A skill's home scope is the repo-relative path of its declaring directory; the
# special value "global" is the repo root, and "external" marks a fetched
# third-party skill. The resolver discovers scopes from the filesystem rather
# than assuming a fixed ladder.
#
#   home = "global"            → <repo>/skills/<name>/                 (owner free metadata)
#   home = "<path>"            → <repo>/<path>/skills/<name>/          (e.g. people/alex, groups/acme)
#   home = "external"          → fetched into the agent's skills dir as <name>.<owner>/
#
# tier values: always | optional | unlisted | off
#
# Public functions
# ----------------
#   build_scope_chain <repo_dir> <leaf...>
#       Print the connected scope chain as repo-relative scope values, one per
#       line, shallow→deep, deduped. Always starts with "global". A scope is
#       included iff that directory contains an AGENTS.md, so non-scope
#       collection dirs (people/, hosts/, …) are skipped automatically.
#
#   owner_self_ids <repo_dir> <leaf...>
#       JSON array of the connecting user's "self" owner ids — the leaf basenames
#       of connected person-type scopes. A declaration auto-enables for its owner;
#       these are the ids that satisfy that owner-match.
#
#   skills_resolve <repo_dir> <agent> <leaf...>
#       TSV: <name>\t<home-scope>\t<owner>\t<tier>\t<declared-by>, sorted by name.
#       One row per skill with an effective (possibly off) tier. home-scope drives
#       skills_dir_for / skills_link_suffix exactly like a scope column, so
#       downstream consumers are unchanged. When <agent> is non-empty, drops
#       entries whose `agent` is set and != <agent>, or whose `skipAgents`
#       contains <agent>. Empty disables that filter.
#
#   skills_dir_for <repo_dir> <home-scope> <owner> <name>
#       Absolute path to the skill directory implied by (home-scope, owner, name).
#       Empty for external (caller resolves the $TARGET_DIR-relative target).
#
#   skills_link_suffix <home-scope> <owner>  — filename suffix for the symlink
#   scope_type_for <repo_dir> <scope>        — human type label for a scope
#   scopes_collection_for_type <repo_dir> <type> — collection dir for a scope type
#   find_scope_by_name <repo_dir> <name> [keyword] — scope paths matching a leaf name
#   list_connectable_scopes <repo_dir>       — every scope path but the global root
#   person_scope_ids <repo_dir>              — leaf basename of each person scope
#   handle_taken_by <repo_dir> <id>          — "<type> <path>" a handle collides with
#   is_generic_handle <id>                   — is the id a machine login, not a person
#   sanitize_suffix <path>                   — filename-safe form of a scope path
#   skills_resolve_external_json <repo_dir> <agent> <leaf...>
#                                            — JSON array of resolved external skills
#   skills_extract_description <skill_md>    — YAML frontmatter `description`
#   tools_resolve <repo_dir> <leaf...>       — TSV <name>\t<doc-path> of visible tools
#   tools_extract_summary <tool_md>          — the tool doc's one-line purpose
#   index_row <kind> <file>                  — a skill's, tool's, or domain's capped index row
#   index_row_text / index_one_liner / index_row_overflow — its uncut text, free text's row, an overflow
#   index_render                             — TSV rows → `- name: summary` lines grouped by path
#   knowledge_resolve <repo_dir>             — TSV <name>\t<readme-path> of local domains
#   main_checkout_root <repo_dir>            — the main checkout a worktree was made from
#   mounts_files / mounts_declared / mounts_merged_json — the charter files (tracked + local/) and their merge
#   mounts_list <repo_dir>                   — declared mounts, \x1f-separated fields
#   mount_name_ok / mount_dir / mount_enabled — one mount's name check, checkout, state
#   mount_domains <mount_dir> <holds-csv>    — TSV <domain>\t<abs-readme> a mount exposes
#   mount_hold_description / mount_charter_drift / mount_has_framework — the charter against the checkout
#   mount_fetched_age <mount_dir>            — seconds since its last successful fetch
#   skill_tiers <repo_dir> <SKILL.md>        — every tier any skills.json gives the skill
#   rule_text_hash [<file>]                  — hash of a text blind to whitespace and link targets

# sanitize_suffix <path> — filename-safe scope suffix. "/" → "__" (a separator
# that can't be confused with a hyphen in an id), everything else lowercased and
# non-[a-z0-9._-] replaced with "-". people/alex → people__alex.
sanitize_suffix() {
    local p="$1"
    p="${p//\//__}"
    printf '%s' "$p" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9._-]/-/g'
}

# scope_type_for <repo_dir> <scope> — "person", "host", or "scope" for any other.
# Looks up the parent collection dir in scopes.json, falling back to the
# conventional people/ and hosts/. Only the connector's identity steps read it
# (knowledge/exobrain/scopes.md § Scope types); wiring never depends on it.
scope_type_for() {
    local repo_dir="$1" scope="$2"
    [[ -z "$scope" || "$scope" == "global" ]] && { echo "global"; return; }
    local parent="${scope%/*}" coll
    coll="${parent##*/}"
    local label=""
    if [[ -f "$repo_dir/scopes.json" ]]; then
        label="$(jq -r --arg c "$coll" '(.scopes // [])[] | select(.collection==$c) | .type' \
            "$repo_dir/scopes.json" 2>/dev/null | head -1)"
    fi
    [[ -n "$label" && "$label" != "null" ]] && { echo "$label"; return; }
    case "$coll" in
        people) echo person ;;
        hosts)  echo host ;;
        *)      echo scope ;;
    esac
}

# scopes_collection_for_type <repo_dir> <type> — collection dir name for a scope
# type (person→people, host→hosts, …), read from scopes.json. The inverse of
# scope_type_for; falls back to the conventional plural for known types. Pure
# vocabulary — wiring never depends on it; the setup wizard uses it to place scopes.
scopes_collection_for_type() {
    local repo_dir="$1" type="$2" coll=""
    if [[ -f "$repo_dir/scopes.json" ]] && command -v jq >/dev/null 2>&1; then
        coll="$(jq -r --arg t "$type" '(.scopes // [])[] | select(.type==$t) | .collection' \
            "$repo_dir/scopes.json" 2>/dev/null | head -1)"
    fi
    if [[ -z "$coll" || "$coll" == "null" ]]; then
        case "$type" in
            person) coll=people ;;
            host)   coll=hosts ;;
            *)      coll="${type}s" ;;
        esac
    fi
    printf '%s' "$coll"
}

# Dirs the scope search never descends into.
SCOPE_FIND_PRUNE=( -path '*/.git' -o -path '*/node_modules' -o -path '*/tmp' -o -path '*/src' -o -path '*/.src' )

# find_scope_by_name <repo_dir> <name> [keyword] — repo-relative paths of every
# AGENTS.md-bearing dir whose basename is <name>, anywhere in the tree. Identity is
# matched by name, not by a fixed parent-collection path. When several match and
# <keyword> is given (the person/host collection name), the ones whose parent dir
# is named <keyword> win — a tiebreaker, not a requirement. One path per line.
find_scope_by_name() {
    local repo_dir="$1" name="$2" keyword="${3:-}" d rel parent matches=() kept=()
    while IFS= read -r d; do
        [[ -f "$d/AGENTS.md" ]] || continue
        matches+=("${d#"$repo_dir"/}")
    done < <(find "$repo_dir" \( "${SCOPE_FIND_PRUNE[@]}" \) -prune -o -type d -name "$name" -print 2>/dev/null)
    if [[ ${#matches[@]} -gt 1 && -n "$keyword" ]]; then
        for rel in ${matches[@]+"${matches[@]}"}; do
            parent="${rel%/*}"
            [[ "${parent##*/}" == "$keyword" ]] && kept+=("$rel")
        done
        [[ ${#kept[@]} -gt 0 ]] && matches=(${kept[@]+"${kept[@]}"})
    fi
    if [[ ${#matches[@]} -gt 0 ]]; then printf '%s\n' ${matches[@]+"${matches[@]}"} | sort; fi
}

# list_connectable_scopes <repo_dir> — every scope (AGENTS.md dir) except the
# global root, repo-relative, one per line: the menu of what can be connected.
# The trailing `true` closes the group on success: a read loop ends non-zero at
# EOF, which under the callers' `set -o pipefail` would fail an assignment from
# this function and, under `set -e`, abort the run.
list_connectable_scopes() {
    local repo_dir="$1" f d
    {
        find "$repo_dir" \( "${SCOPE_FIND_PRUNE[@]}" \) -prune -o -name AGENTS.md -print 2>/dev/null \
            | while IFS= read -r f; do
                d="${f%/AGENTS.md}"
                [[ "$d" == "$repo_dir" ]] && continue
                echo "${d#"$repo_dir"/}"
            done
        true
    } | sort
}

# person_scope_ids <repo_dir> — leaf basename of every existing person-type scope,
# one per line, sorted: who this exobrain already has, and the ids a new handle
# must not silently join.
person_scope_ids() {
    local repo_dir="$1" s
    {
        while IFS= read -r s; do
            [[ -n "$s" ]] || continue
            if [[ "$(scope_type_for "$repo_dir" "$s")" == "person" ]]; then echo "${s##*/}"; fi
        done < <(list_connectable_scopes "$repo_dir")
        true
    } | sort -u
}

# handle_taken_by <repo_dir> <id> — what an id would collide with, as
# "<type> <scope-path>"; empty when it is free. Identity is name-matched, so an id
# an existing scope already carries connects that scope rather than creating one:
# for a person scope that means adopting someone's identity, and for any other
# type it means connecting a scope that isn't a person at all.
handle_taken_by() {
    local repo_dir="$1" id="$2" first
    first="$(find_scope_by_name "$repo_dir" "$id" "$(scopes_collection_for_type "$repo_dir" person)")"
    first="${first%%$'\n'*}"
    [[ -n "$first" ]] || return 0
    printf '%s %s\n' "$(scope_type_for "$repo_dir" "$first")" "$first"
}

# Login names a machine hands out that name a role, not a person. A person id
# derived from one is nobody's identity — and collides on the next machine that
# issues the same login.
GENERIC_HANDLES=$'\nadmin\nadministrator\nsysadmin\nroot\nuser\nusers\nguest\nowner\nme\nmyself\ndefault\nlocaladmin\nubuntu\ndebian\ncentos\nfedora\npi\nec2-user\nvagrant\ndocker\nrunner\nbuild\nci\ntest\n'

# is_generic_handle <id> — true when <id> is one of those login names.
is_generic_handle() {
    local id; id="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
    case "$GENERIC_HANDLES" in *$'\n'"$id"$'\n'*) return 0 ;; *) return 1 ;; esac
}

# build_scope_chain <repo_dir> <leaf...>
# For each connected leaf, walk its path segments from the root down; a segment
# prefix is a scope iff that directory contains an AGENTS.md. Union across leaves,
# dedup, sort shallow→deep (then by path for a stable order among equal depths).
# Two standalone scopes auto-join the chain whenever their AGENTS.md exists, with no
# explicit connection: the canonical seed's own `seed/` (present only in the seed,
# never in a rendered instance) and the gitignored `local/` (present only in the
# main checkout of the machine that made it, so its private context and its
# validator hook — the leak scan — always apply there).
build_scope_chain() {
    local repo_dir="$1"; shift
    {
        printf '0\tglobal\n'
        [[ -f "$repo_dir/seed/AGENTS.md" ]] && printf '1\tseed\n'
        [[ -f "$repo_dir/local/AGENTS.md" ]] && printf '1\tlocal\n'
        local leaf
        for leaf in "$@"; do
            leaf="${leaf#/}"; leaf="${leaf%/}"
            [[ -z "$leaf" || "$leaf" == "global" ]] && continue
            local prefix="" seg depth=0
            local oldIFS="$IFS"; IFS='/'; local segs=($leaf); IFS="$oldIFS"
            for seg in ${segs[@]+"${segs[@]}"}; do
                [[ -z "$seg" ]] && continue
                prefix="${prefix:+$prefix/}$seg"
                depth=$((depth + 1))
                # if/fi (not &&) so a false test doesn't leave the loop — and thus
                # the whole function — with a non-zero status under a `set -e` caller.
                if [[ -f "$repo_dir/$prefix/AGENTS.md" ]]; then
                    printf '%s\t%s\n' "$depth" "$prefix"
                fi
            done
        done
    } | sort -t$'\t' -k1,1n -k2,2 -u | cut -f2
}

# owner_self_ids <repo_dir> <leaf...> — JSON array of the connecting user's "self"
# owner ids. A declaration auto-enables for its owner, so these are the ids that
# satisfy owner-match. The authoritative source is the explicit `person` key in
# `.exobrain.json` (string or array) — identity is location-independent, not a
# function of where the person scope sits. When that key is absent (older configs,
# or callers that pass leaves with no config), fall back to deriving ids from the
# basenames of connected person-type scopes.
owner_self_ids() {
    local repo_dir="$1"; shift
    local cfg="$repo_dir/.exobrain.json" stored
    if [[ -f "$cfg" ]]; then
        stored="$(jq -c '(.person // empty) | if type == "array" then . else [.] end' "$cfg" 2>/dev/null)"
        if [[ -n "$stored" && "$stored" != "[]" && "$stored" != "null" ]]; then echo "$stored"; return; fi
    fi
    local s ids=()
    while IFS= read -r s; do
        [[ -z "$s" || "$s" == "global" ]] && continue
        [[ "$(scope_type_for "$repo_dir" "$s")" == "person" ]] && ids+=("${s##*/}")
    done < <(build_scope_chain "$repo_dir" "$@")
    if [[ ${#ids[@]} -eq 0 ]]; then echo '[]'; else printf '%s\n' ${ids[@]+"${ids[@]}"} | jq -R . | jq -cs .; fi
}

# skills_resolve <repo_dir> <agent> <leaf...>
# Resolve effective skill tiers across the connected chain under the declaration/
# override model. Emits TSV: name<TAB>home-scope<TAB>owner<TAB>tier<TAB>declared-by,
# one row per skill with an effective (non-off) tier, sorted by name. home-scope
# drives skills_dir_for / skills_link_suffix exactly like the old `scope` column,
# so downstream consumers (connect-agent, status, validate) are unchanged.
#
#   declaration (no `from`) — contributes its tier IFF force==true OR owner is a
#       connected self id.
#   override    (`from` set) — always contributes its tier (incl. off) at its
#       declaring depth.
#   Deepest contribution wins; a skill with no contribution is off (omitted).
skills_resolve() {
    local repo_dir="$1" agent="$2"; shift 2
    local self; self="$(owner_self_ids "$repo_dir" "$@")"
    local depth=0 scope f
    {
        while IFS= read -r scope; do
            if [[ "$scope" == "global" ]]; then f="$repo_dir/skills.json"; else f="$repo_dir/$scope/skills.json"; fi
            [[ -f "$f" ]] && jq -c --arg s "$scope" --argjson d "$depth" \
                '(.skills // [])[] | . + {_scope:$s, _depth:$d}' "$f" 2>/dev/null
            depth=$((depth + 1))
        done < <(build_scope_chain "$repo_dir" "$@")
    } | jq -rs --arg agent "$agent" --argjson self "$self" '
        def idof:
            if (.from // null) != null
            then (if .from == "external" then "external|\(.name)|\(.owner)" else "\(.from)|\(.name)" end)
            else (if (.source // null) != null then "external|\(.name)|\(.owner)" else "\(._scope)|\(.name)" end)
            end;
        ( map(select(
            $agent == "" or (
                ((.agent // "") == "" or (.agent // "") == $agent)
                and (((.skipAgents // []) | index($agent)) | not)
            )
          )) ) as $all
        | ( [ $all[] | select((.from // null) == null)
              | { key: idof,
                  value: { home: (if (.source // null) != null then "external" else ._scope end),
                           owner: (.owner // "") } } ]
            | from_entries ) as $meta
        | [ $all[]
            | { id: idof, depth: ._depth, tier: .tier, src: ._scope,
                keep: ( if (.from // null) != null then true
                        else ( (.force // false)
                               or ( .owner as $o | ($self | index($o)) != null ) ) end ) } ]
        | map(select(.keep))
        | group_by(.id)
        | map( (sort_by([.depth, .src]) | last) as $w
               | { id: $w.id, tier: $w.tier, src: $w.src,
                   home:  ($meta[$w.id].home  // ($w.id | split("|")[0])),
                   owner: ($meta[$w.id].owner // (if ($w.id | startswith("external|")) then ($w.id | split("|")[2]) else "" end)) } )
        | .[]
        | [ (.id | split("|")[1]), .home, .owner, .tier, .src ] | @tsv
    ' | sort
}

skills_dir_for() {
    local repo_dir="$1" scope="$2" owner="$3" name="$4"
    case "$scope" in
        global|"") echo "$repo_dir/skills/$name" ;;
        external)  echo "" ;; # caller handles target-dir-relative path
        *)         echo "$repo_dir/$scope/skills/$name" ;;
    esac
}

# Suffix in the symlink filename: <name>.<suffix>. Global skills get no suffix;
# external skills key on the author; everything else on the sanitized home-scope
# path (so people/alex and groups/acme/people/alex never collide).
skills_link_suffix() {
    local scope="$1" owner="$2"
    case "$scope" in
        global|"") echo "" ;;
        external)  sanitize_suffix "$owner" ;;
        *)         sanitize_suffix "$scope" ;;
    esac
}

# skills_resolve_external_json <repo_dir> <agent> <leaf...>
# JSON array of external skills with effective tier + source, under the
# declaration/override model. An external skill is a declaration carrying
# `source` (identity = name+owner, the source author). Its effective tier follows
# the same rules as in-tree: the declaration fires iff force or owner-self;
# overrides with from="external" apply; deepest wins; no contribution = off.
# Output per skill: {name, owner, tier, source}. The fetcher consumes this.
skills_resolve_external_json() {
    local repo_dir="$1" agent="$2"; shift 2
    local self; self="$(owner_self_ids "$repo_dir" "$@")"
    local depth=0 scope f
    {
        while IFS= read -r scope; do
            if [[ "$scope" == "global" ]]; then f="$repo_dir/skills.json"; else f="$repo_dir/$scope/skills.json"; fi
            [[ -f "$f" ]] && jq -c --arg s "$scope" --argjson d "$depth" \
                '(.skills // [])[] | . + {_scope:$s, _depth:$d}' "$f" 2>/dev/null
            depth=$((depth + 1))
        done < <(build_scope_chain "$repo_dir" "$@")
    } | jq -s --arg agent "$agent" --argjson self "$self" '
        def extid: "\(.name)|\(.owner)";
        ( map(select(
            $agent == "" or (
                ((.agent // "") == "" or (.agent // "") == $agent)
                and (((.skipAgents // []) | index($agent)) | not)
            )
          )) ) as $all
        | ( [ $all[] | select((.from // null) == null and .source != null)
              | { key: extid, value: { name: .name, owner: .owner, source: .source } } ]
            | from_entries ) as $meta
        | ( [ $all[]
              | select( ((.from // null) == "external") or ((.from // null) == null and .source != null) )
              | { id: extid, depth: ._depth, tier: .tier,
                  keep: ( if (.from // null) == "external" then true
                          else ( (.force // false)
                                 or ( .owner as $o | ($self | index($o)) != null ) ) end ) } ]
            | map(select(.keep)) ) as $contribs
        | [ $meta | to_entries[]
            | .key as $id | .value as $m
            | ($contribs | map(select(.id == $id))) as $cs
            | (if ($cs | length) > 0 then ($cs | sort_by(.depth) | last | .tier) else "off" end) as $eff
            | { name: $m.name, owner: $m.owner, tier: $eff, source: $m.source } ]
        | sort_by([.name, .owner])
    '
}

# skills_extract_description <skill_md> — the frontmatter `description`, as one
# line. Reads a plain or quoted single-line value, and folds a YAML block scalar
# (`>` or `|`, with any chomping indicator) by space-joining its indented
# continuation lines: every consumer renders this in a one-row index.
skills_extract_description() {
    local file="$1"
    [[ -f "$file" ]] || { echo ""; return 0; }
    awk '
        BEGIN { squote = sprintf("%c", 39) }
        function emit(   s) {
            emitted = 1
            s = buf
            gsub(/[[:space:]]+/, " ", s)
            sub(/^ /, "", s); sub(/ $/, "", s)
            if (s != "") print s
        }
        NR == 1 && /^---[[:space:]]*$/ { in_fm = 1; next }
        !in_fm { next }
        /^---[[:space:]]*$/ { if (folding) emit(); exit }
        folding {
            if ($0 ~ /^[[:space:]]/ || $0 ~ /^[[:space:]]*$/) { buf = buf " " $0; next }
            emit(); exit   # an unindented line is the next key: the block ended
        }
        /^description[[:space:]]*:/ {
            buf = $0
            sub(/^description[[:space:]]*:[[:space:]]*/, "", buf)
            if (buf ~ /^[>|][0-9+-]*[[:space:]]*$/) { folding = 1; buf = ""; next }
            q = substr(buf, 1, 1)
            if (length(buf) >= 2 && (q == "\"" || q == squote) && substr(buf, length(buf), 1) == q) {
                buf = substr(buf, 2, length(buf) - 2)
            }
            emit(); exit
        }
        END { if (folding && !emitted) emit() }
    ' "$file"
}

# tools_resolve <repo_dir> <leaf...>
# Resolve the visible tool catalog across the connected chain. Unlike skills,
# tools carry no tiers/force/owner — a tool doc's presence at a scope lists it for
# everyone whose chain includes that scope. Walk build_scope_chain shallow→deep,
# glob each scope's tools/*.md (excluding README.md and the example-tool template),
# and dedupe by name with the deepest scope winning on collision. Emits TSV:
# <name>\t<repo-relative-doc-path>, sorted by name.
tools_resolve() {
    local repo_dir="$1"; shift
    local scope dir f name rel
    {
        while IFS= read -r scope; do
            if [[ "$scope" == "global" ]]; then dir="$repo_dir/tools"; else dir="$repo_dir/$scope/tools"; fi
            [[ -d "$dir" ]] || continue
            for f in "$dir"/*.md; do
                [[ -e "$f" ]] || continue   # guard the no-match literal glob
                name="$(basename "$f" .md)"
                [[ "$name" == "README" || "$name" == "example-tool" ]] && continue
                rel="${f#"$repo_dir"/}"
                printf '%s\t%s\n' "$name" "$rel"
            done
        done < <(build_scope_chain "$repo_dir" "$@")
    } | awk -F'\t' '{ last[$1] = $0 } END { for (k in last) print last[k] }' | sort
    # build_scope_chain emits shallow→deep, so the last line per name is the
    # deepest scope's — awk keeps it; the final sort restores name order.
}

# tools_extract_summary <tool_md> — the tool doc's one-line purpose: its first
# non-heading paragraph (skipping any leading YAML frontmatter), hard-wrapped lines
# joined with single spaces. Mirrors skills_extract_description, but tool docs open
# with prose rather than a frontmatter field, so it reads the opening paragraph.
tools_extract_summary() {
    local file="$1"
    [[ -f "$file" ]] || { echo ""; return 0; }
    awk '
        BEGIN { in_fm = 0; out = "" }
        NR == 1 && /^---[[:space:]]*$/ { in_fm = 1; next }
        in_fm && /^---[[:space:]]*$/  { in_fm = 0; next }
        in_fm { next }
        /^[[:space:]]*$/ { if (out != "") exit; next }   # blank: skip before, end after
        /^#/ { if (out != "") exit; next }               # heading: skip before, end after
        { line = $0; gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
          out = (out == "") ? line : out " " line }
        END { if (out != "") print out }
    ' "$file"
}

# frontmatter_field <md_file> <key> — the value of a top-level YAML frontmatter key
# (the leading --- … --- block), or empty. Trims surrounding whitespace and a wrapping
# pair of double quotes; reads only the first match, only inside the frontmatter.
frontmatter_field() {
    local file="$1" key="$2"
    [[ -f "$file" ]] || { echo ""; return 0; }
    awk -v key="$key" '
        NR == 1 && /^---[[:space:]]*$/ { fm = 1; next }
        fm && /^---[[:space:]]*$/      { exit }
        fm && $0 ~ ("^" key "[[:space:]]*:") {
            line = $0
            sub("^" key "[[:space:]]*:[[:space:]]*", "", line)
            sub(/[[:space:]]+$/, "", line)
            if (line ~ /^".*"$/) line = substr(line, 2, length(line) - 2)
            print line
            exit
        }
    ' "$file"
}

# ---------------------------------------------------------------------------
# Index rows — the optional-skills, tools, and knowledge indexes give each entry
# one capped line, so the auto-loaded surface stays small; the full text stays in
# the file the row points at.
# ---------------------------------------------------------------------------

# The words an index row holds; a longer row is cut and the cut marked with " …".
INDEX_ROW_WORDS=25

# index_first_sentence <text> — <text> on one line, cut after its first sentence
# (a `.`, `!`, or `?` followed by a space and a capital, backtick, `*`, `(`, or `[`).
index_first_sentence() {
    printf '%s\n' "$1" | awk '
        { s = s (NR > 1 ? " " : "") $0 }
        END {
            gsub(/[[:space:]]+/, " ", s); sub(/^ /, "", s); sub(/ $/, "", s)
            if (match(s, /[.!?] [A-Z`*(\[]/)) s = substr(s, 1, RSTART)
            print s
        }'
}

# index_cap <text> — <text> cut to INDEX_ROW_WORDS words, a cut marked with " …".
index_cap() {
    printf '%s\n' "$1" | awk -v max="$INDEX_ROW_WORDS" '
        { s = s (NR > 1 ? " " : "") $0 }
        END {
            n = split(s, w, /[[:space:]]+/); out = ""; k = 0
            for (i = 1; i <= n && k < max; i++) if (w[i] != "") { out = out (k ? " " : "") w[i]; k++ }
            for (; i <= n; i++) if (w[i] != "") { sub(/[,;:]$/, "", out); out = out " …"; break }
            print out
        }'
}

# index_one_liner <text> — the index row made from free text: its first sentence, capped.
index_one_liner() { index_cap "$(index_first_sentence "$1")"; }

# index_row_text <kind> <file> — the text a file's index row is made from, before
# the cap: for a skill (SKILL.md) its `summary:` frontmatter as written, else the
# first sentence of its description; for a tool doc the first sentence of its
# opening paragraph; for a domain README the first sentence of its `summary:`.
index_row_text() {
    local kind="$1" file="$2" s=""
    case "$kind" in
        skill)
            s="$(frontmatter_field "$file" summary)"
            if [[ -n "$s" ]]; then printf '%s\n' "$s" | tr -s '[:space:]' ' ' | sed 's/^ //; s/ $//'; return 0; fi
            index_first_sentence "$(skills_extract_description "$file")" ;;
        tool)   index_first_sentence "$(tools_extract_summary "$file")" ;;
        domain) index_first_sentence "$(frontmatter_field "$file" summary)" ;;
    esac
}

# index_row <kind> <file> — the row the index carries for the file: index_row_text, capped.
index_row() { index_cap "$(index_row_text "$1" "$2")"; }

# index_row_overflow <text> — the word count of a row's text when the cap would cut
# it; nothing when it fits whole. A cut drops whatever stood past it, which is as
# often the words that route a task as the opening ones, so the validator refuses
# a row that overflows instead of letting the index cut it.
index_row_overflow() {
    local n
    n="$(printf '%s\n' "$1" | wc -w | tr -d ' ')"
    (( n > INDEX_ROW_WORDS )) && printf '%s\n' "$n"
    return 0
}

# index_render — stdin: TSV rows <name>\t<path>\t<summary>; stdout: the rows as
# groups. A group opens with the path its rows share, written once in backticks
# with `<name>` where each row's name goes (`skills/<name>/SKILL.md`), then one
# `- <name>: <summary>` line per row. The name is matched as a whole path component
# or as its stem (`<name>.md`, `<name>.<owner>`), the last such component winning.
# A row whose path does not hold its name keeps its path on its own line,
# `- <name> (`<path>`): <summary>`, ahead of every group. Groups keep the order of
# their first row.
index_render() {
    awk -F'\t' '
        NF < 2 || $1 == "" { next }
        {
            name = $1; path = $2; sum = $3; pat = ""
            n = split(path, c, "/")
            for (i = n; i >= 1; i--) {
                if (c[i] == name || index(c[i], name ".") == 1) {
                    c[i] = "<name>" substr(c[i], length(name) + 1)
                    pat = c[1]; for (j = 2; j <= n; j++) pat = pat "/" c[j]
                    break
                }
            }
            if (pat == "") { loose = loose "- " name " (`" path "`)" (sum != "" ? ": " sum : "") "\n"; next }
            if (!(pat in rows)) order[++groups] = pat
            rows[pat] = rows[pat] "- " name (sum != "" ? ": " sum : "") "\n"
        }
        END {
            if (loose != "") printf "%s", loose
            for (g = 1; g <= groups; g++) {
                if (g > 1 || loose != "") print ""
                print "`" order[g] "`"
                printf "%s", rows[order[g]]
            }
        }'
}

# knowledge_resolve <repo_dir>
# Resolve the domain catalog. Domains are root-only, unscoped content — unlike
# skills/tools they don't overlay per scope — so this is a flat glob of
# knowledge/*/README.md, no scope chain. Emits TSV: <name>\t<repo-relative-readme>,
# sorted by name; <name> is the README frontmatter `name`, falling back to the dir.
knowledge_resolve() {
    local repo_dir="$1"
    local d readme name rel
    {
        for d in "$repo_dir"/knowledge/*/; do
            [[ -d "$d" ]] || continue          # guard the no-match literal glob
            readme="${d%/}/README.md"
            [[ -f "$readme" ]] || continue
            name="$(frontmatter_field "$readme" name)"
            [[ -n "$name" ]] || name="$(basename "${d%/}")"
            rel="${readme#"$repo_dir"/}"
            printf '%s\t%s\n' "$name" "$rel"
        done
    } | sort
}

# ---------------------------------------------------------------------------
# Mounts — shared knowledge repositories this instance reads from a local
# checkout. mounts.json (tracked) declares each with its charter: name, repo,
# audience (person ids), purpose, holds (the domains it carries, each with a
# one-line description written here), and never (topics, terms, patterns, and a
# policy file that do not belong there). The main checkout's gitignored
# local/mounts.json, read with it, declares a mount the tracked tree must not
# name and overlays a tracked mount's never list. .exobrain.json (per machine) holds `mounts.<name>.enabled` and
# an optional `mounts.<name>.path`; without a path the checkout is src/<name>/ in
# the MAIN checkout, so every worktree resolves the same one. See
# knowledge/exobrain/mounts.md.
# ---------------------------------------------------------------------------

# main_checkout_root <repo_dir> — the parent of the shared git dir: the checkout
# itself, or for a worktree the checkout it was made from. <repo_dir> outside git.
main_checkout_root() {
    local repo_dir="$1" common
    common="$(git -C "$repo_dir" rev-parse --git-common-dir 2>/dev/null)" || { printf '%s' "$repo_dir"; return 0; }
    case "$common" in /*) ;; *) common="$repo_dir/$common" ;; esac
    (cd "$(dirname "$common")" 2>/dev/null && pwd) || printf '%s' "$repo_dir"
}

# config_unreadable <file> — true for an .exobrain.json that is there and cannot be used:
# no JSON object, or connected_scopes that is no list of paths. A missing file is a
# machine not set up yet, which is another thing.
config_unreadable() {
    [[ -e "$1" ]] || return 1
    ! jq -e -s 'length == 1 and (.[0] | type == "object"
        and ((.connected_scopes // []) | type == "array" and all(.[]; type == "string")))' "$1" >/dev/null 2>&1
}

# mounts_config_file <repo_dir> — the .exobrain.json holding mount state: the
# checkout's own (a worktree carries a link to the main one), else the main one's.
mounts_config_file() {
    local repo_dir="$1"
    if [[ -e "$repo_dir/.exobrain.json" ]]; then
        printf '%s' "$repo_dir/.exobrain.json"
    else
        printf '%s' "$(main_checkout_root "$repo_dir")/.exobrain.json"
    fi
}

# mounts_files <repo_dir> — the charter files, one per line: the tracked mounts.json
# when it exists, then the main checkout's gitignored local/mounts.json when it
# exists. A worktree carries no local/, so that file is read from the main checkout.
mounts_files() {
    local l
    [[ -f "$1/mounts.json" ]] && printf '%s\n' "$1/mounts.json"
    l="$(main_checkout_root "$1")/local/mounts.json"
    [[ -f "$l" ]] && printf '%s\n' "$l"
    return 0
}

# mounts_merged_json <repo_dir> — the charters as one JSON document. The tracked
# entries come first, each with the never list of a local entry of the same name
# merged in (list fields concatenate; the local policy, when it states one, wins).
# Then each local entry whose name no tracked entry has and which names a repo: a
# local mount, declared in full only there (one without a repo overlays nothing and
# declares nothing; the validator names it). The instance block is the tracked one, with the local block's
# never list merged the same way; the local block alone when nothing is tracked.
# Prints `{}` when no file exists, and fails when one does not parse.
mounts_merged_json() {
    local files t=/dev/null l=/dev/null f
    files="$(mounts_files "$1")"
    [[ -n "$files" ]] || { printf '{}'; return 0; }
    while IFS= read -r f; do
        jq -e . "$f" >/dev/null 2>&1 || return 1
        case "$f" in */local/mounts.json) l="$f" ;; *) t="$f" ;; esac
    done <<< "$files"
    jq -n --slurpfile a "$t" --slurpfile b "$l" '
        def lst(k): (.[k] // []) | if type == "array" then . else [] end;
        def nmerge($o): (. // {}) as $n | ($o // {}) as $o
            | ($n + {topics: (($n | lst("topics")) + ($o | lst("topics"))),
                     terms: (($n | lst("terms")) + ($o | lst("terms"))),
                     patterns: (($n | lst("patterns")) + ($o | lst("patterns")))})
            | if ($o.policy // "") != "" then .policy = $o.policy else . end;
        ($a[0] // {}) as $a | ($b[0] // {}) as $b
        | ([($a.mounts // [])[] | objects | .name // empty]) as $taken
        | ([($b.mounts // [])[] | objects | select(.name != null)] | map({key: .name, value: .}) | from_entries) as $over
        | { mounts: ([($a.mounts // [])[] | objects | . as $m
                      | if $over[$m.name // ""] then .never = (.never | nmerge($over[$m.name].never)) else . end]
                     + [($b.mounts // [])[] | objects | select((.name // "") as $n | $n != "" and ($taken | index($n) | not))
                        | select((.repo // "") != "") | .local = true]) }
        + (if $a.instance then {instance: ($a.instance | .never = (.never | nmerge($b.instance.never)))}
           elif $b.instance then {instance: $b.instance} else {} end)'
}

# mounts_unusable_entry <repo_dir> — the first charter file with a mount entry nothing can
# be gated by (no object, or no kebab-case name), and nothing when every entry is usable.
# Readers of the merged charters skip such an entry, so a gate asks this first.
mounts_unusable_entry() {
    local f
    while IFS= read -r f; do
        [[ -n "$f" ]] || continue
        jq -e '(.mounts // []) | type == "array" and all(.[]; type == "object"
            and (.name | type == "string" and test("^[a-z0-9][a-z0-9-]*$")))' "$f" >/dev/null 2>&1 || { printf '%s\n' "$f"; return 0; }
    done <<< "$(mounts_files "$1")"
}

# mounts_declared <repo_dir> — true when the charters declare at least one mount.
mounts_declared() {
    local n
    n="$(mounts_merged_json "$1" 2>/dev/null | jq '(.mounts // []) | length' 2>/dev/null)" || return 1
    [[ "${n:-0}" -gt 0 ]]
}

# mounts_list <repo_dir> — one line per declared mount (tracked, then local): name,
# repo, audience (ids joined by ", "), purpose, and the held domains joined by
# commas, separated by \x1f. A non-whitespace separator, because `IFS=$'\t' read`
# collapses an empty field. Empty when there's no (valid) charter file.
mounts_list() {
    mounts_merged_json "$1" 2>/dev/null | jq -r '(.mounts // [])[] | [(.name // "" | tostring), (.repo // "" | tostring),
            ((.audience // []) | if type == "array" then map(tostring) | join(", ") else tostring end),
            (.purpose // "" | tostring),
            ((.holds // {}) | if type == "object" then keys_unsorted | join(",") else "" end)] | join("\u001f")' 2>/dev/null || true
}

# mount_hold_description <repo_dir> <name> <domain> — the one-line description the
# charter gives a held domain; written by this instance's people, so it is the text
# that may reach an auto-loaded surface. Empty when the domain is not held.
mount_hold_description() {
    mounts_merged_json "$1" 2>/dev/null | jq -r --arg n "$2" --arg d "$3" '(.mounts // [])[] | select(.name == $n) | (.holds // {})[$d] // "" | tostring' 2>/dev/null || true
}

# mount_is_local <repo_dir> <name> — true when the mount is declared only in
# local/mounts.json.
mount_is_local() {
    mounts_merged_json "$1" 2>/dev/null | jq -e --arg n "$2" 'any((.mounts // [])[]; .name == $n and .local == true)' >/dev/null 2>&1
}

# mount_never_policy <repo_dir> <name> — the path of the mount's confidentiality
# definition (never.policy), relative to its checkout; empty when it names none.
mount_never_policy() {
    mounts_merged_json "$1" 2>/dev/null | jq -r --arg n "$2" '(.mounts // [])[] | select(.name == $n) | .never.policy // "" | tostring' 2>/dev/null || true
}

# mount_name_ok <name> — a mount name is a kebab-case segment; it becomes a path
# (src/<name>/) and an index heading, so nothing else is accepted.
mount_name_ok() { [[ "$1" =~ ^[a-z0-9][a-z0-9-]*$ ]]; }

# mount_dir <repo_dir> <name> — absolute path of the mount's checkout: the
# per-machine `path` override (~ and main-checkout-relative forms expanded), else
# <main checkout>/src/<name>. Whether anything exists there is the caller's check.
mount_dir() {
    local repo_dir="$1" name="$2" main cfg path=""
    main="$(main_checkout_root "$repo_dir")"
    cfg="$(mounts_config_file "$repo_dir")"
    if [[ -f "$cfg" ]]; then
        path="$(jq -r --arg n "$name" '(.mounts // {})[$n].path // ""' "$cfg" 2>/dev/null)" || path=""
    fi
    if [[ -z "$path" ]]; then printf '%s/src/%s' "$main" "$name"; return 0; fi
    case "$path" in
        "~")    path="$HOME" ;;
        "~/"*)  path="$HOME/${path#"~/"}" ;;
        /*)     ;;
        *)      path="$main/$path" ;;
    esac
    printf '%s' "${path%/}"
}

# mount_enabled <repo_dir> <name> — true when this machine enabled the mount.
mount_enabled() {
    local cfg; cfg="$(mounts_config_file "$1")"
    [[ -f "$cfg" ]] && jq -e --arg n "$2" '(.mounts // {})[$n].enabled == true' "$cfg" >/dev/null 2>&1
}

# mount_domains <mount_dir> <holds-csv> — TSV <domain>\t<absolute-readme> for each
# held domain whose knowledge/<domain>/README.md exists in the mount, sorted. The
# domain is its directory name — never the README's frontmatter, which is text
# the mount's audience writes — and only kebab-case names are listed, so a
# directory name can't smuggle markup into the index. A domain the checkout
# carries but the charter does not hold is never listed: mount_charter_drift
# reports it.
mount_domains() {
    local dir="$1" holds=",$2," d name
    {
        for d in "$dir"/knowledge/*/; do
            [[ -f "${d}README.md" ]] || continue
            name="$(basename "$d")"
            [[ "$name" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || continue
            case "$holds" in *",$name,"*) ;; *) continue ;; esac
            printf '%s\t%s\n' "$name" "${d}README.md"
        done
    } | sort
}

# mount_charter_drift <mount_dir> <holds-csv> — one line per disagreement between
# the charter and the checkout: "unheld <domain>" for a domain the checkout carries
# outside the charter, "missing <domain>" for a held domain the checkout lacks.
# Only kebab-case directory names are reported, so no mounted name reaches a
# surface unfiltered.
mount_charter_drift() {
    local dir="$1" holds="$2" d name h
    for d in "$dir"/knowledge/*/; do
        [[ -f "${d}README.md" ]] || continue
        name="$(basename "$d")"
        [[ "$name" =~ ^[a-z0-9][a-z0-9._-]*$ ]] || continue
        case ",$holds," in *",$name,"*) ;; *) echo "unheld $name" ;; esac
    done
    local IFS=,
    for h in $holds; do
        [[ -n "$h" ]] || continue
        [[ -f "$dir/knowledge/$h/README.md" ]] || echo "missing $h"
    done
}

# mount_has_framework <mount_dir> — true when the checkout carries what a shared
# knowledge repository never does: a scope flag or framework code.
mount_has_framework() {
    local dir="$1"
    [[ -f "$dir/AGENTS.md" || -d "$dir/scripts" || -d "$dir/skills" || -d "$dir/people" || -d "$dir/tools" || -f "$dir/skills.json" || -f "$dir/scopes.json" ]]
}

# mount_fetched_age <mount_dir> — seconds since the mount last fetched its origin
# successfully; empty when unknown. A failed fetch truncates FETCH_HEAD and bumps
# its mtime, so FETCH_HEAD dates a success only while it has content; each call
# copies that date onto .git/exobrain-last-fetch, which outlives a later failure.
mount_fetched_age() {
    local gd now t
    gd="$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null)" || return 0
    if [[ -s "$gd/FETCH_HEAD" ]]; then touch -r "$gd/FETCH_HEAD" "$gd/exobrain-last-fetch" 2>/dev/null || true; fi
    [[ -f "$gd/exobrain-last-fetch" ]] || return 0
    now="$(date +%s)"
    t="$(stat -c %Y "$gd/exobrain-last-fetch" 2>/dev/null || stat -f %m "$gd/exobrain-last-fetch" 2>/dev/null)" || return 0
    [[ "$now" =~ ^[0-9]+$ && "$t" =~ ^[0-9]+$ ]] || return 0
    echo $(( now - t ))
}

# ---------------------------------------------------------------------------
# Verification — what land.sh's gate reads to decide whether a recorded
# behavioral run still covers a file
# ---------------------------------------------------------------------------

# skill_tiers <repo_dir> <SKILL.md path> — every tier any skills.json in the checkout
# gives the skill, one per line: its declaration in its home scope, and each override
# that names that home in `from`. A tier any scope can give is a tier some session
# loads it at.
skill_tiers() {
    local repo_dir="$1" p="$2" name home f scope
    case "$p" in
        */skills/*/SKILL.md) home="${p%%/skills/*}" ;;
        skills/*/SKILL.md)   home="global" ;;
        *)                   return 0 ;;
    esac
    name="${p%/SKILL.md}"; name="${name##*/}"
    while IFS= read -r f; do
        scope="${f#"$repo_dir"/}"; scope="${scope%skills.json}"; scope="${scope%/}"
        [[ -n "$scope" ]] || scope="global"
        jq -r --arg n "$name" --arg home "$home" --arg s "$scope" \
            '(.skills // [])[] | select(.name == $n and ((.from // null) == $home or ((.from // null) == null and $s == $home))) | .tier // empty' \
            "$f" 2>/dev/null
    done < <(find "$repo_dir" \( "${SCOPE_FIND_PRUNE[@]}" \) -prune -o -name skills.json -type f -print 2>/dev/null)
}

# rule_text_hash [<file>] — a hash of a text (the file, else stdin) blind to edits
# that leave what it says unchanged: whitespace (a reflow, a re-indent, a blank line)
# and Markdown link targets (`](target)`, a `[label]: target` definition). A word
# changed, added or removed changes it. An absent file hashes as an empty one.
rule_text_hash() {
    { if (( $# )); then [[ ! -f "$1" ]] || cat "$1"; else cat; fi; } \
        | sed -E -e 's/\]\([^)]*\)/]()/g' -e 's/^([[:space:]]*\[[^]]+\]:)[[:space:]]+[^[:space:]].*$/\1/' \
        | tr -s '[:space:]' ' ' | sed -e 's/^ //' -e 's/ $//' | git hash-object --stdin
}
