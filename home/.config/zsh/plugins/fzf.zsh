#!/usr/bin/env zsh

function fzf_history() {
  local selected
  (( ${#history} )) || return
  local key
  local -a entries
  # history はイベント番号をキーにした連想配列なので、新しい順に並べる
  for key in ${(Onk)history}; do
    entries+=("$history[$key]")
  done
  selected=$(
    print -rN -- "${entries[@]}" |
      fzf --read0 --height 40% --tiebreak index \
        --query "${LBUFFER##*$'\n'}"
  ) || return
  BUFFER="$selected"
  CURSOR=$#BUFFER
  zle reset-prompt
}
zle -N fzf_history
