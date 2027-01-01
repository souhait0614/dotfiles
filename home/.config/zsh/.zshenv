#!/usr/bin/env zsh

typeset -Ug path PATH

# dotfiles の配置先を ~/.config に固定しているため、XDG_CONFIG_HOME も固定する
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
export XDG_DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
export XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"

# Keyguard のソケットがあれば、macOS の既存 SSH_AUTH_SOCK より優先する
if [[ "$OSTYPE" == darwin* && -S "$HOME/.keyguard/ssh-agent.sock" ]]; then
  export SSH_AUTH_SOCK="${HOME}/.keyguard/ssh-agent.sock"
fi

path=(
  "$HOME/.local/bin"(N-/)
  $path
)

if [[ -x /opt/homebrew/bin/brew ]]; then
  # キャッシュファイルがない場合のみ brew shellenv を実行して保存
  cache_file="${XDG_CACHE_HOME:-$HOME/.cache}/brew_shellenv.zsh"
  if [[ ! -f "$cache_file" ]]; then
    mkdir -p "${cache_file:h}"
    /opt/homebrew/bin/brew shellenv > "$cache_file"
  fi
  source "$cache_file"
fi

if [[ ! -o interactive && ! -o login ]] && command -v mise >/dev/null 2>&1; then
  eval "$(mise activate zsh --shims)"
fi
