#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: mise run age-edit <key> [file]

age で暗号化された mise TOML の値を復号して $VISUAL / $EDITOR で開き、
保存時に再暗号化して元のファイルへ書き戻します。

Arguments:
  key   [vars] や [env] に置かれた age 暗号化値のキー名
  file  更新対象の TOML ファイル。省略時は有効なプロファイルの
        mise.<profile>.toml、見つからなければキーが定義されたファイルを一意に特定する

Example:
  mise run age-edit git_profile
  mise run age-edit git_profile mise.souhait.toml
EOF
}

die() {
  printf 'Error: %s\n' "$*" >&2
  exit 1
}

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo_root="$(cd "$script_dir/.." && pwd)"
mise_bin="${DOTFILES_MISE_BIN:-}"
if [[ -z "$mise_bin" ]]; then
  mise_bin="$(command -v mise || true)"
fi

key=""
file_arg=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help)
      usage
      exit 0
      ;;
    --file)
      [[ $# -ge 2 ]] || die "--file requires a path."
      [[ -z "$file_arg" ]] || die "The target file was specified twice."
      file_arg="$2"
      shift 2
      ;;
    --file=*)
      [[ -z "$file_arg" ]] || die "The target file was specified twice."
      file_arg="${1#*=}"
      shift
      ;;
    -*)
      die "Unknown option: $1"
      ;;
    *)
      if [[ -z "$key" ]]; then
        key="$1"
      elif [[ -z "$file_arg" ]]; then
        file_arg="$1"
      else
        die "Unexpected argument: $1"
      fi
      shift
      ;;
  esac
done

if [[ -z "$key" ]]; then
  usage >&2
  exit 1
fi
[[ "$key" =~ ^[A-Za-z0-9_-]+$ ]] || die "Invalid key: $key"

# 終了コード: 0=1 件取得、3=age 暗号化ではない、4=見つからない、5=複数定義
extract_encrypted_value() {
  awk -v key="$key" '
    BEGIN {
      re = "^[[:blank:]]*" key "[[:blank:]]*=[[:blank:]]*[{][[:blank:]]*age[[:blank:]]*=[[:blank:]]*\""
      plain_re = "^[[:blank:]]*" key "[[:blank:]]*="
    }
    $0 ~ re {
      n++
      if (n == 1) {
        s = $0
        sub(/^[^"]*"/, "", s)
        sub(/".*$/, "", s)
        value = s
      }
    }
    $0 ~ plain_re { exists = 1 }
    END {
      if (n == 0) exit exists ? 3 : 4
      if (n > 1) exit 5
      print value
    }
  ' "$1"
}

has_age_key() {
  local status=0
  extract_encrypted_value "$1" >/dev/null 2>&1 || status=$?
  [[ $status -eq 0 || $status -eq 5 ]]
}

display_path() {
  local path="$1"
  case "$path" in
    "$repo_root"/*) printf '%s\n' "${path#"$repo_root"/}" ;;
    *) printf '%s\n' "$path" ;;
  esac
}

resolve_file() {
  if [[ -n "$file_arg" ]]; then
    case "$file_arg" in
      /*) printf '%s\n' "$file_arg" ;;
      *)
        if [[ -e "$repo_root/$file_arg" ]]; then
          printf '%s\n' "$repo_root/$file_arg"
        else
          printf '%s\n' "$PWD/$file_arg"
        fi
        ;;
    esac
    return
  fi

  local candidate
  if [[ -n "${MISE_ENV:-}" ]]; then
    candidate="$repo_root/mise.${MISE_ENV%%,*}.toml"
    if [[ -f "$candidate" ]] && has_age_key "$candidate"; then
      printf '%s\n' "$candidate"
      return
    fi
  fi

  local f count=0 match="" names=""
  for f in "$repo_root"/mise*.toml; do
    [[ -f "$f" ]] || continue
    if has_age_key "$f"; then
      count=$((count + 1))
      match="$f"
      names="$names $(basename "$f")"
    fi
  done
  if [[ $count -eq 1 ]]; then
    printf '%s\n' "$match"
  elif [[ $count -eq 0 ]]; then
    die "No age-encrypted value named $key was found in mise*.toml."
  else
    die "Multiple config files define $key:$names. Specify the file: mise run age-edit $key <file>"
  fi
}

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/age-edit.XXXXXX")"
trap 'rm -rf "$tmp_dir"' EXIT
chmod 700 "$tmp_dir"

file="$(resolve_file)"
[[ -f "$file" ]] || die "File not found: $file"

status=0
encrypted="$(extract_encrypted_value "$file")" || status=$?
case "$status" in
  0) ;;
  3) die "$key in $(display_path "$file") is not stored as an age-encrypted value." ;;
  4) die "$key was not found in $(display_path "$file")." ;;
  5) die "$key is defined more than once in $(display_path "$file")." ;;
  *) die "Failed to read $(display_path "$file")." ;;
esac

if [[ -n "${MISE_AGE_KEY:-}" ]]; then
  key_file="$tmp_dir/age-key.txt"
  (umask 077 && printf '%s\n' "$MISE_AGE_KEY" > "$key_file")
else
  key_file=""
  if [[ -n "$mise_bin" ]]; then
    key_file="$("$mise_bin" config get settings.age.key_file --file "$repo_root/mise.toml" 2>/dev/null || true)"
  fi
  [[ -n "$key_file" ]] || key_file="~/.dotfiles-encrypt-key.txt"
  case "$key_file" in
    "~") key_file="$HOME" ;;
    "~/"*) key_file="$HOME/${key_file#"~/"}" ;;
  esac
  [[ -f "$key_file" ]] || die "Age key file not found: $key_file"
fi

command -v age >/dev/null 2>&1 || die "age command not found. Run mise install first."
command -v age-keygen >/dev/null 2>&1 || die "age-keygen command not found. Run mise install first."

# mise はパディングなしの base64 で保存している
case $(( ${#encrypted} % 4 )) in
  0) padded="$encrypted" ;;
  2) padded="$encrypted==" ;;
  3) padded="$encrypted=" ;;
  *) die "Invalid age-encrypted value for $key in $(display_path "$file")." ;;
esac

plain_file="$tmp_dir/$key"
original_file="$tmp_dir/$key.orig"
(umask 077 && : > "$plain_file")
if ! printf '%s' "$padded" | base64 --decode | age -d -i "$key_file" > "$plain_file" 2> "$tmp_dir/decrypt.err"; then
  cat "$tmp_dir/decrypt.err" >&2
  die "Failed to decrypt $key in $(display_path "$file")."
fi
cp "$plain_file" "$original_file"

editor="${VISUAL:-${EDITOR:-vi}}"
# shellcheck disable=SC2086
if ! $editor "$plain_file"; then
  die "Editor exited with an error. $key in $(display_path "$file") was not updated."
fi

if cmp -s "$original_file" "$plain_file"; then
  printf 'No changes to %s in %s.\n' "$key" "$(display_path "$file")"
  exit 0
fi

recipient="$(age-keygen -y "$key_file" 2> "$tmp_dir/encrypt.err")" ||
  {
    cat "$tmp_dir/encrypt.err" >&2
    die "Failed to read the age recipient from $key_file."
  }
new_encrypted="$(
  age -e -r "$recipient" < "$plain_file" 2> "$tmp_dir/encrypt.err" |
    base64 | tr -d '=\n'
)" || {
  cat "$tmp_dir/encrypt.err" >&2
  die "Failed to encrypt $key."
}
[[ -n "$new_encrypted" ]] || die "Failed to encrypt $key."

case $(( ${#new_encrypted} % 4 )) in
  0) padded_new="$new_encrypted" ;;
  2) padded_new="$new_encrypted==" ;;
  3) padded_new="$new_encrypted=" ;;
  *) die "Encrypted value for $key is invalid." ;;
esac
if ! printf '%s' "$padded_new" | base64 --decode | age -d -i "$key_file" 2>/dev/null | cmp -s - "$plain_file"; then
  die "The re-encrypted value for $key failed verification. $(display_path "$file") was not updated."
fi

patched="$tmp_dir/patched.toml"
if ! awk -v key="$key" -v enc="$new_encrypted" '
  BEGIN { re = "^[[:blank:]]*" key "[[:blank:]]*=[[:blank:]]*[{][[:blank:]]*age[[:blank:]]*=[[:blank:]]*\"" }
  $0 ~ re {
    n++
    sub(/age[[:blank:]]*=[[:blank:]]*"[^"]*"/, "age = \"" enc "\"")
  }
  { print }
  END { if (n != 1) exit 1 }
' "$file" > "$patched"; then
  die "Failed to update $key in $(display_path "$file")."
fi

cat "$patched" > "$file"
printf 'Updated %s in %s. Run mise bootstrap to apply.\n' "$key" "$(display_path "$file")"
