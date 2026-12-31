#!/usr/bin/env zsh

if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate zsh)"
fi

mkdir -p "$XDG_STATE_HOME/zsh"
export HISTFILE="$XDG_STATE_HOME/.zsh_history"
export HISTSIZE=100000
export SAVEHIST=100000

setopt hist_ignore_dups extended_history hist_ignore_all_dups hist_ignore_space
setopt hist_verify hist_save_no_dups hist_no_store hist_expand share_history

if command -v sheldon >/dev/null 2>&1 &&
  sheldon_source="$(sheldon source)"; then
  eval "$sheldon_source"
fi
unset sheldon_source

if [[ -r "$HOME/.orbstack/shell/init.zsh" ]]; then
  source "$HOME/.orbstack/shell/init.zsh"
fi

if [[ -r "$ZDOTDIR/.zshrc.local" ]]; then
  source "$ZDOTDIR/.zshrc.local"
fi
