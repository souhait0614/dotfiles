#!/usr/bin/env bash
set -euo pipefail

mise_bin="${MISE_BIN:-mise}"
completion_dir="$HOME/.config/zsh/site-functions"
completion_file="$completion_dir/_mise"
mkdir -p "$completion_dir"
tmp_file="$(mktemp "$completion_dir/.mise.XXXXXX")"
trap 'rm -f -- "$tmp_file"' EXIT
"$mise_bin" completion zsh > "$tmp_file"
[[ -s "$tmp_file" ]] || {
  printf 'Error: mise completion zsh produced no output.\n' >&2
  exit 1
}
mv "$tmp_file" "$completion_file"
