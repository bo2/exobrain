# The ZDOTDIR of an agent whose shell can be reached only through environment
# variables (Codex): `zsh -c` commands split words and pass an unmatched glob
# through, as bash does. Why: knowledge/exobrain/agents.md § zsh that reads like bash.
#
# The user's own startup files still run, and find ZDOTDIR as they would without
# this one. It is put back only for `zsh -c`, because Codex's snapshot wrapper execs
# a second `zsh -c` that has to read this file again; a zsh script or an interactive
# shell started from the session is an ordinary zsh.
_exobrain_zdotdir="$ZDOTDIR"
unset ZDOTDIR
[[ -r ~/.zshenv ]] && . ~/.zshenv
if [[ -n "${ZSH_EXECUTION_STRING-}" ]]; then
    _exobrain_user_zdotdir="${ZDOTDIR:-$HOME}"
    export ZDOTDIR="$_exobrain_zdotdir"
    setopt SH_WORD_SPLIT NO_NOMATCH
fi
