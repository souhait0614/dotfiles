#!/usr/bin/env zsh

zmodload zsh/terminfo

bindkey "^[[1;5D" beginning-of-line
bindkey "^[[1;5C" end-of-line
bindkey "^[[1;3D" backward-word
bindkey "^[[1;3C" forward-word
bindkey "^[^?" backward-kill-word

function fzf_history_or_up() {
  if [[ "$BUFFER" == *$'\n'* ]] || (( ! $+commands[fzf] )); then
    zle up-line-or-history
  else
    fzf_history
  fi
}
zle -N fzf_history_or_up

if (( $+commands[fzf] )); then
  bindkey '^R' fzf_history
  bindkey '^[[A' fzf_history_or_up
  bindkey '^[OA' fzf_history_or_up
  if [[ -n "${terminfo[kcuu1]:-}" ]]; then
    bindkey "${terminfo[kcuu1]}" fzf_history_or_up
  fi
fi
