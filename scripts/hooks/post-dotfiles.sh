#!/usr/bin/env bash
set -euo pipefail

mise_bin="${MISE_BIN:-mise}"
mkdir -p "$HOME/.config/zsh/site-functions"
"$mise_bin" completion zsh > "$HOME/.config/zsh/site-functions/_mise"
