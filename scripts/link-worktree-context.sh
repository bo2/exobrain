#!/usr/bin/env bash
# Link generated context and skill folders into a worktree without replacing
# files it already owns. Usage: link-worktree-context.sh <main> <worktree>
set -euo pipefail
[[ $# -eq 2 ]] || { echo "Usage: $0 <main> <worktree>" >&2; exit 2; }
MAIN_ROOT="$(cd "$1" && pwd -P)"
WORKTREE_PATH="$(cd "$2" && pwd -P)"
shopt -s nullglob

# Only a path the worktree's branch ignores is written: on a branch that predates
# the ignore rule the link would show as untracked, one `git add -A` from a commit.
# A worktree that is not a git checkout (a harness fixture) takes everything.
ignored_here() {
    git -C "$WORKTREE_PATH" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
    git -C "$WORKTREE_PATH" check-ignore -q "$1"
}

for src in "$MAIN_ROOT"/.claude/*.md "$MAIN_ROOT"/.claude/settings.local.json \
           "$MAIN_ROOT"/AGENTS.override.md; do
    [[ -f "$src" ]] || continue
    rel="${src#"$MAIN_ROOT"/}"
    dst="$WORKTREE_PATH/$rel"
    [[ -e "$dst" || -L "$dst" ]] && continue
    ignored_here "$rel" || { echo "  skipped $rel: not ignored on this branch" >&2; continue; }
    mkdir -p "$(dirname "$dst")"
    ln -s "$src" "$dst"
    echo "  linked $rel -> $src" >&2
done

# Codex's connect marker is a bare sentinel: a file from the connector, a directory
# in an A/B sandbox. Carry it in the same form, so a relink inside the worktree
# reaches Codex too (Claude's marker, .claude/CLAUDE.md, is linked above).
if [[ -e "$MAIN_ROOT/.codex" && ! -e "$WORKTREE_PATH/.codex" && ! -L "$WORKTREE_PATH/.codex" ]]; then
    if ignored_here .codex; then
        if [[ -d "$MAIN_ROOT/.codex" ]]; then mkdir "$WORKTREE_PATH/.codex"; else : > "$WORKTREE_PATH/.codex"; fi
        echo "  carried .codex" >&2
    else
        echo "  skipped .codex: not ignored on this branch" >&2
    fi
fi

# Each agent scans a real skills directory of individually linked skill folders:
# Claude's under .claude/skills, Codex's under .agents/skills. Keep in-tree skills
# on the worktree's branch; fetched skills can use the main checkout's cache.
# Optional external skills need their sibling directory too. A dead link is
# removed, and a skill the branch does not hold is not linked from main.
for agent_dir in .claude .agents; do
    for kind in skills skills-optional; do
        parent="$WORKTREE_PATH/$agent_dir/$kind"
        if [[ -L "$WORKTREE_PATH/$agent_dir" || -L "$parent" ]]; then
            echo "Refusing to write through a symlinked skills parent: $parent" >&2
            exit 1
        fi
        [[ -d "$MAIN_ROOT/$agent_dir/$kind" ]] || continue
        ignored_here "$agent_dir/$kind" || { echo "  skipped $agent_dir/$kind: not ignored on this branch" >&2; continue; }
        mkdir -p "$parent"
        for dst in "$parent"/*; do
            [[ -L "$dst" && ! -e "$dst" ]] || continue
            rm "$dst"
            echo "  removed dead link ${dst#"$WORKTREE_PATH"/}" >&2
        done
        for src in "$MAIN_ROOT/$agent_dir/$kind"/*; do
            [[ -f "$src/SKILL.md" ]] || continue
            dst="$parent/$(basename "$src")"
            [[ -e "$dst" || -L "$dst" ]] && continue
            target="$(cd "$src" && pwd -P)"
            case "$target" in
                "$MAIN_ROOT"/*)
                    local_target="$WORKTREE_PATH/${target#"$MAIN_ROOT"/}"
                    if [[ -f "$local_target/SKILL.md" ]]; then
                        target="$local_target"
                    elif ! git -C "$MAIN_ROOT" check-ignore -q "${target#"$MAIN_ROOT"/}" 2>/dev/null; then
                        echo "  skipped ${dst#"$WORKTREE_PATH"/}: not on this branch" >&2
                        continue
                    fi
                    ;;
            esac
            ln -s "$target" "$dst"
            echo "  linked ${dst#"$WORKTREE_PATH"/} -> $target" >&2
        done
    done
done

# The branch's own registry decides its in-tree always-tier skills, so one it adds
# or renames is linked though the main checkout has no link for it.
REGISTRY="$(dirname "$0")/skills-registry.sh"
config="$WORKTREE_PATH/.exobrain.json"
[[ -f "$config" ]] || config="$MAIN_ROOT/.exobrain.json"
if [[ -f "$REGISTRY" && -f "$config" ]] && command -v jq >/dev/null 2>&1; then
    # shellcheck source=skills-registry.sh
    source "$REGISTRY"
    leaves=()
    while IFS= read -r leaf; do
        [[ -z "$leaf" ]] || leaves+=("$leaf")
    done < <(jq -r '(.connected_scopes // [])[]' "$config" 2>/dev/null)
    for pair in claude:.claude codex:.agents; do
        agent="${pair%%:*}"; agent_dir="${pair#*:}"
        [[ -d "$MAIN_ROOT/$agent_dir/skills" && -d "$WORKTREE_PATH/$agent_dir/skills" ]] || continue
        ignored_here "$agent_dir/skills" || continue
        while IFS= read -r row; do
            [[ -n "$row" ]] || continue
            name="${row%%$'\t'*}";  row="${row#*$'\t'}"
            scope="${row%%$'\t'*}"; row="${row#*$'\t'}"
            owner="${row%%$'\t'*}"; row="${row#*$'\t'}"
            [[ "${row%%$'\t'*}" == always && "$scope" != external ]] || continue
            target="$(skills_dir_for "$WORKTREE_PATH" "$scope" "$owner" "$name")"
            [[ -f "$target/SKILL.md" ]] || continue
            suffix="$(skills_link_suffix "$scope" "$owner")"
            dst="$WORKTREE_PATH/$agent_dir/skills/${name}${suffix:+.$suffix}"
            [[ -e "$dst" || -L "$dst" ]] && continue
            ln -s "$target" "$dst"
            echo "  linked ${dst#"$WORKTREE_PATH"/} -> $target" >&2
        done < <(skills_resolve "$WORKTREE_PATH" "$agent" ${leaves[@]+"${leaves[@]}"})
    done
fi
