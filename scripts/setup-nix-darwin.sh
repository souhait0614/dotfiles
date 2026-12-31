#!/usr/bin/env bash
set -euo pipefail

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

find_nix() {
  local candidate
  for candidate in /nix/var/nix/profiles/default/bin/nix /run/current-system/sw/bin/nix; do
    if [[ -x "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return
    fi
  done
  return 1
}

homebrew_is_present() {
  [[ -x /opt/homebrew/bin/brew ]]
}

nix_darwin_fingerprint() {
  local nix_darwin_dir="$1" file
  {
    printf 'DOTFILES_USERNAME=%s\n' "$DOTFILES_USERNAME"
    printf 'DOTFILES_HOME=%s\n' "$DOTFILES_HOME"
    printf 'DOTFILES_PROFILE=%s\n' "${DOTFILES_PROFILE:-}"
    if [[ "${CI:-}" = true ]]; then
      printf 'CI=true\n'
    else
      printf 'CI=false\n'
    fi
    # lix-version と lix-installer-version は初回導入時だけ使うため含めない
    while IFS= read -r file; do
      printf 'file=%s\n' "${file#"$nix_darwin_dir"/}"
      cat "$file"
      printf '\n'
    done < <(find "$nix_darwin_dir" -type f ! -name '.*' ! -name 'lix-version' ! -name 'lix-installer-version' -print | LC_ALL=C sort)
  } | shasum -a 256 | awk '{print $1}'
}

main() {
  local repo_root nix_command lix_version lix_installer_version developer_dir
  local script_path="${BASH_SOURCE[0]}"
  case "$(uname -s):$(uname -m)" in
    Linux:aarch64|Linux:arm64|Linux:x86_64)
      printf '%s\n' "Linux: nix-darwin setup is not applicable."
      return
      ;;
    Darwin:arm64) ;;
    Darwin:x86_64)
      if [[ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]]; then
        die "This shell is running under Rosetta on Apple Silicon. Rerun it from a native arm64 terminal."
      fi
      die "nix-darwin setup supports Apple Silicon macOS only."
      ;;
    *) die "nix-darwin setup supports Apple Silicon macOS only." ;;
  esac
  case "${DOTFILES_PROFILE:-}" in
    souhait|work_a|work_p) ;;
    *) die "Select a machine profile with bash scripts/bootstrap.sh first." ;;
  esac
  [[ "$(id -u)" != 0 ]] || die "Run mise bootstrap as your login user, not root."
  developer_dir="$(xcode-select --print-path 2>/dev/null)" \
    && [[ -d "$developer_dir" ]] \
    && xcrun --find clang >/dev/null 2>&1 \
    || die "Install Command Line Tools with xcode-select --install first."
  repo_root="$(CDPATH= cd "$(dirname "$script_path")/.." && pwd -P)"
  source "$repo_root/scripts/bootstrap.sh"
  check_sudo_local
  lix_version="${DOTFILES_LIX_VERSION:?Run this script through mise bootstrap or mise run bootstrap.}"
  [[ -f "$repo_root/nix-darwin/lix-installer-version" ]] \
    || die "Missing nix-darwin/lix-installer-version."
  lix_installer_version="$(tr -d '[:space:]' < "$repo_root/nix-darwin/lix-installer-version")"
  [[ -n "$lix_installer_version" ]] || die "nix-darwin/lix-installer-version is empty."
  DOTFILES_USERNAME="$(id -un)"
  DOTFILES_HOME="$HOME"
  export DOTFILES_USERNAME DOTFILES_HOME
  state_home="${XDG_STATE_HOME:-"$HOME/.local/state"}"
  stamp_file="$state_home/dotfiles/nix-darwin.stamp"
  fingerprint="$(nix_darwin_fingerprint "$repo_root/nix-darwin")"
  current_system="$(readlink /run/current-system 2>/dev/null || true)"
  if [[ "${DOTFILES_FORCE_NIX:-}" != 1 && -n "$current_system" && -e /run/current-system ]] \
    && homebrew_is_present && find_nix >/dev/null 2>&1; then
    if [[ -f "$stamp_file" && "$(cat "$stamp_file")" = "$fingerprint $current_system" ]]; then
      printf '%s\n' "nix-darwin: no changes since the last apply; skipping (set DOTFILES_FORCE_NIX=1 to reapply)."
      return
    fi
  fi
  installer_file="$(mktemp)"
  trap 'rm -f "$installer_file"' EXIT
  sudo -v

  if ! nix_command="$(find_nix)"; then
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3 -fsSL \
      https://install.lix.systems/lix -o "$installer_file"
    NIX_INSTALLER_NIX_PACKAGE_URL="https://releases.lix.systems/lix/lix-$lix_version/lix-$lix_version-aarch64-darwin.tar.xz" \
      NIX_INSTALLER_BINARY_ROOT="https://install.lix.systems/lix/$lix_installer_version" \
      sh "$installer_file" install --no-confirm
    nix_command="$(find_nix)" || die "The Lix installer did not provide a nix executable."
  fi
  if ! homebrew_is_present; then
    # install.sh はレビュー済みのコミットに固定する
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3 -fsSL \
      https://raw.githubusercontent.com/Homebrew/install/6e00322e1cb8d4a9f048a35857771ab8a3f4eb00/install.sh \
      -o "$installer_file"
    NONINTERACTIVE=1 /bin/bash "$installer_file"
    homebrew_is_present || die "The Homebrew installer did not provide brew."
  fi

  sudo -H --preserve-env=DOTFILES_USERNAME,DOTFILES_HOME,DOTFILES_PROFILE,CI,NIX_CONFIG \
    "$nix_command" --extra-experimental-features "nix-command flakes" \
    run "path:$repo_root/nix-darwin#darwin-rebuild" --impure -- \
    switch --flake "path:$repo_root/nix-darwin#default" --impure
  mkdir -p "$(dirname "$stamp_file")"
  applied_system="$(readlink /run/current-system 2>/dev/null || true)"
  printf '%s %s\n' "$fingerprint" "$applied_system" > "$stamp_file"
}

if [[ "${BASH_SOURCE[0]}" = "$0" ]]; then
  main "$@"
fi
