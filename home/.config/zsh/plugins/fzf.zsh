#!/usr/bin/env zsh

function fzf_history() {
  local selected
  (( ${#history} )) || return
  # $history は新しい順に並んでいる
  selected=$(
    print -rN -- "${history[@]}" |
      fzf --read0 --height 40% --tiebreak index \
        --query "${LBUFFER##*$'\n'}"
  ) || return
  BUFFER="$selected"
  CURSOR=$#BUFFER
  zle reset-prompt
}
zle -N fzf_history
