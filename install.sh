#!/usr/bin/env bash
set -euo pipefail

script_dir=''
if [[ -f ${BASH_SOURCE[0]:-} ]]; then
  script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
fi
config_dir="$HOME/.config/herdr"
role_dir="$config_dir/roles/coordinator"
legacy_role_dir="$config_dir/roles/koordinator"
legacy_prompt_target="$legacy_role_dir/codex.md"
shell_target="$config_dir/shell.bash"
prompt_target="$role_dir/codex.md"
manifest="$config_dir/team-agent-setup.manifest"
bashrc="$HOME/.bashrc"
source_line='[[ -r ~/.config/herdr/shell.bash ]] && source ~/.config/herdr/shell.bash'
temporary_source_dir=''
resolved_source_dir=''

usage() {
  cat <<'HELP'
Usage: install.sh [install|uninstall]

With no command, install the Herdr coordinator launcher and prompt for the
current Linux user. Uninstall leaves files alone if they were modified after
installation.

Install the latest version directly from GitHub with:
  curl -fsSL https://raw.githubusercontent.com/isvoboda/team/main/install.sh | bash
HELP
}

fail() {
  printf 'Error: %s\n' "$1" >&2
  exit 1
}

hash_file() {
  sha256sum -- "$1" | cut -d ' ' -f 1
}

cleanup_sources() {
  if [[ -n $temporary_source_dir && -d $temporary_source_dir ]]; then
    rm -rf -- "$temporary_source_dir"
  fi
}

manifest_value() {
  local key=$1
  [[ -r $manifest ]] || return 0
  awk -F= -v key="$key" '$1 == key { sub(/^[^=]*=/, ""); print; exit }' "$manifest"
}

check_replaceable() {
  local source=$1 target=$2 old_hash=$3 source_hash current_hash
  source_hash=$(hash_file "$source")
  if [[ ! -e $target ]]; then
    return 0
  fi
  current_hash=$(hash_file "$target")
  if [[ $current_hash == "$source_hash" || ( -n $old_hash && $current_hash == "$old_hash" ) ]]; then
    return 0
  fi
  fail "$target already exists and differs from the managed version; move it aside before installing"
}

copy_managed_file() {
  local source=$1 target=$2 temp="${2}.new.$$"
  install -m 644 -- "$source" "$temp"
  mv -f -- "$temp" "$target"
}

resolve_sources() {
  local source_dir=$script_dir
  if [[ -n $source_dir && -s $source_dir/shell/herdr-agent.bash && -s $source_dir/codex/coordinator-prompt.md ]]; then
    resolved_source_dir=$source_dir
    return 0
  fi

  command -v curl >/dev/null 2>&1 || fail "curl is required to download setup files; install curl or run install.sh from a repository checkout"

  local download_dir repository ref path
  download_dir=$(mktemp -d "${TMPDIR:-/tmp}/herdr-agent-install.XXXXXXXX") || fail "cannot create a temporary download directory"
  temporary_source_dir=$download_dir
  repository=${HERDR_AGENT_REPOSITORY:-isvoboda/team}
  ref=${HERDR_AGENT_REF:-main}

  for path in shell/herdr-agent.bash codex/coordinator-prompt.md; do
    curl --fail --silent --show-error --location \
      "https://raw.githubusercontent.com/${repository}/${ref}/${path}" \
      --output "$download_dir/${path##*/}" || {
        rm -rf -- "$download_dir"
        temporary_source_dir=''
        fail "could not download $path from $repository at $ref"
      }
    [[ -s $download_dir/${path##*/} ]] || {
      rm -rf -- "$download_dir"
      temporary_source_dir=''
      fail "downloaded file is empty: $path"
    }
  done

  # Install from a flat temporary directory while retaining the expected names.
  mkdir -p "$download_dir/shell" "$download_dir/codex"
  mv -- "$download_dir/herdr-agent.bash" "$download_dir/shell/herdr-agent.bash"
  mv -- "$download_dir/coordinator-prompt.md" "$download_dir/codex/coordinator-prompt.md"
  resolved_source_dir=$download_dir
}

install_setup() {
  local old_shell_hash old_prompt_hash old_line_added line_added=0
  local shell_hash prompt_hash
  local remove_legacy_prompt=0 legacy_prompt_hash

  resolve_sources
  local repo_dir=$resolved_source_dir
  if [[ -n $temporary_source_dir ]]; then
    trap cleanup_sources EXIT
  fi

  [[ -f $repo_dir/shell/herdr-agent.bash ]] || fail "launcher source is missing"
  [[ -f $repo_dir/codex/coordinator-prompt.md ]] || fail "coordinator prompt is missing"
  command -v sha256sum >/dev/null || fail "sha256sum is required"

  old_shell_hash=$(manifest_value shell_sha256)
  old_prompt_hash=$(manifest_value prompt_sha256)
  old_line_added=$(manifest_value bashrc_line_added)
  if [[ -f $legacy_prompt_target ]]; then
    legacy_prompt_hash=$(hash_file "$legacy_prompt_target")
    if [[ -n $old_prompt_hash && $legacy_prompt_hash == "$old_prompt_hash" ]]; then
      remove_legacy_prompt=1
    else
      printf 'Leaving legacy role prompt unchanged: %s\n' "$legacy_prompt_target" >&2
    fi
  fi
  check_replaceable "$repo_dir/shell/herdr-agent.bash" "$shell_target" "$old_shell_hash"
  check_replaceable "$repo_dir/codex/coordinator-prompt.md" "$prompt_target" "$old_prompt_hash"

  mkdir -p "$role_dir"
  copy_managed_file "$repo_dir/shell/herdr-agent.bash" "$shell_target"
  copy_managed_file "$repo_dir/codex/coordinator-prompt.md" "$prompt_target"

  if [[ ! -f $bashrc ]]; then
    touch "$bashrc"
  fi
  if ! grep -Fqx -- "$source_line" "$bashrc"; then
    if [[ -s $bashrc && $(tail -c 1 "$bashrc" | wc -l) -eq 0 ]]; then
      printf '\n' >> "$bashrc"
    fi
    printf '%s\n' "$source_line" >> "$bashrc"
    line_added=1
  elif [[ $old_line_added == 1 ]]; then
    line_added=1
  fi

  shell_hash=$(hash_file "$shell_target")
  prompt_hash=$(hash_file "$prompt_target")
  local temp_manifest="${manifest}.new.$$"
  {
    printf 'version=1\n'
    printf 'shell_sha256=%s\n' "$shell_hash"
    printf 'prompt_sha256=%s\n' "$prompt_hash"
    printf 'bashrc_line_added=%s\n' "$line_added"
  } > "$temp_manifest"
  mv -f -- "$temp_manifest" "$manifest"

  if (( remove_legacy_prompt )); then
    rm -- "$legacy_prompt_target"
    rmdir "$legacy_role_dir" 2>/dev/null || true
    printf 'Removed the previous coordinator prompt from %s\n' "$legacy_prompt_target"
  fi

  printf 'Installed herdr-agent for %s. Open a new Bash shell or source ~/.bashrc.\n' "${USER:-current user}"
}

remove_managed_file() {
  local target=$1 expected_hash=$2 current_hash
  if [[ ! -e $target ]]; then
    return 0
  fi
  if [[ -z $expected_hash ]]; then
    printf 'Leaving unmanaged file in place: %s\n' "$target" >&2
    return 1
  fi
  current_hash=$(hash_file "$target")
  if [[ $current_hash != "$expected_hash" ]]; then
    printf 'Leaving modified file in place: %s\n' "$target" >&2
    return 1
  fi
  rm -- "$target"
  printf 'Removed %s\n' "$target"
}

uninstall_setup() {
  [[ -r $manifest ]] || fail "no install manifest found at $manifest; nothing will be removed"
  command -v sha256sum >/dev/null || fail "sha256sum is required"

  local keep_manifest=0
  local shell_hash prompt_hash line_added
  shell_hash=$(manifest_value shell_sha256)
  prompt_hash=$(manifest_value prompt_sha256)
  line_added=$(manifest_value bashrc_line_added)

  remove_managed_file "$shell_target" "$shell_hash" || keep_manifest=1
  remove_managed_file "$prompt_target" "$prompt_hash" || keep_manifest=1

  if [[ $line_added == 1 && -f $bashrc ]]; then
    if grep -Fqx -- "$source_line" "$bashrc"; then
      local temp_bashrc="${bashrc}.new.$$"
      awk -v line="$source_line" 'BEGIN { removed = 0 } $0 == line && !removed { removed = 1; next } { print }' "$bashrc" > "$temp_bashrc"
      cat "$temp_bashrc" > "$bashrc"
      rm -- "$temp_bashrc"
      printf 'Removed the launcher source line from %s\n' "$bashrc"
    else
      printf 'Leaving changed Bash configuration alone: %s\n' "$bashrc" >&2
      keep_manifest=1
    fi
  fi

  rmdir "$role_dir" 2>/dev/null || true
  rmdir "$legacy_role_dir" 2>/dev/null || true
  rmdir "$config_dir/roles" 2>/dev/null || true
  if (( keep_manifest )); then
    printf 'Some files were changed; keeping manifest at %s\n' "$manifest" >&2
  else
    rm -- "$manifest"
    printf 'Uninstalled herdr-agent. Other Herdr configuration was left untouched.\n'
  fi
}

case ${1:-} in
  ''|install) install_setup ;;
  uninstall) uninstall_setup ;;
  -h|--help) usage ;;
  *) usage >&2; exit 2 ;;
esac
