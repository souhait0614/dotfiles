#!/usr/bin/env zsh

function dr() {
  local target repo
  if (( $# > 0 )); then
    target=$1
  else
    target=$(ghq list | fzf --layout=reverse) || return
  fi

  if [[ -z "$target" ]]; then
    return 1
  fi

  repo=$(ghq list --full-path --exact -- "$target")
  if [[ -z "$repo" ]]; then
    print -u2 "dr: repository not found: $target"
    return 1
  fi

  if [[ "$repo" == *$'\n'* ]]; then
    repo=$(print -r -- "$repo" | fzf --layout=reverse) || return
    if [[ -z "$repo" ]]; then
      return 1
    fi
  fi

  cd -- "$repo"
}
