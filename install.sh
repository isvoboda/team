#!/usr/bin/env bash
set -euo pipefail

script_dir=''
if [[ -f ${BASH_SOURCE[0]:-} ]]; then
  script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
fi
config_dir="$HOME/.config/herdr"
role_dir="$config_dir/roles/admin"
shell_target="$config_dir/shell.bash"
codex_prompt_target="$role_dir/codex.md"
agy_prompt_target="$role_dir/agy.md"
gemini_config_dir="$HOME/.gemini/config"
agy_hooks_dir="$gemini_config_dir/hooks"
agy_hook_script_target="$agy_hooks_dir/herdr-role-inject.sh"
agy_hooks_json_target="$gemini_config_dir/hooks.json"
agy_skill_dir="$gemini_config_dir/skills/herdr-core"
agy_skill_target="$agy_skill_dir/SKILL.md"
agy_forgejo_skill_dir="$gemini_config_dir/skills/forgejo"
agy_forgejo_skill_target="$agy_forgejo_skill_dir/SKILL.md"
codex_config_dir="$HOME/.codex"
codex_skill_dir="$codex_config_dir/skills/herdr-core"
codex_skill_target="$codex_skill_dir/SKILL.md"
codex_forgejo_skill_dir="$codex_config_dir/skills/forgejo"
codex_forgejo_skill_target="$codex_forgejo_skill_dir/SKILL.md"
manifest="$config_dir/team-agent-setup.manifest"
bashrc="$HOME/.bashrc"
source_line='[[ -r ~/.config/herdr/shell.bash ]] && source ~/.config/herdr/shell.bash'
temporary_source_dir=''
resolved_source_dir=''

source_files=(
  shell/herdr-agent.bash
  codex/admin-prompt.md
  codex/skills/herdr-core/SKILL.md
  codex/skills/forgejo/SKILL.md
  agy/admin-prompt.md
  agy/herdr-role-inject.sh
  agy/skills/herdr-core/SKILL.md
  agy/skills/forgejo/SKILL.md
)

usage() {
  cat <<'HELP'
Usage: install.sh [install|uninstall]

By default, install.sh installs herdr-agent for the current Linux user.
It installs the launcher, admin role, skills, and Antigravity CLI hook.
The uninstall command keeps files that you changed after installation.

To install from the main branch on GitHub, run this command.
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
  fail "$target differs from the managed version. Move it before installation."
}

copy_managed_file() {
  local source=$1 target=$2 mode=${3:-644} temp="${2}.new.$$"
  install -m "$mode" -- "$source" "$temp"
  mv -f -- "$temp" "$target"
}

agy_hook_entry_hash() {
  python3 - <<'PY'
import hashlib, json

entry = {
    "SessionStart": [
        {
            "type": "command",
            "command": "./hooks/herdr-role-inject.sh",
            "timeout": 10,
        }
    ]
}
canonical = json.dumps(entry, sort_keys=True, separators=(",", ":")).encode("utf-8")
print(hashlib.sha256(canonical).hexdigest())
PY
}

check_agy_hooks_json() {
  local old_entry_hash=$1
  [[ -e $agy_hooks_json_target ]] || return 0
  python3 - "$agy_hooks_json_target" "$old_entry_hash" <<'PY'
import hashlib, json, sys

path, old_hash = sys.argv[1], sys.argv[2]
expected_entry = {
    "SessionStart": [
        {
            "type": "command",
            "command": "./hooks/herdr-role-inject.sh",
            "timeout": 10,
        }
    ]
}
def digest(obj):
    return hashlib.sha256(
        json.dumps(obj, sort_keys=True, separators=(",", ":")).encode("utf-8")
    ).hexdigest()

try:
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
except Exception as err:
    print(f"Error: cannot parse {path} as JSON: {err}", file=sys.stderr)
    sys.exit(1)

if not isinstance(data, dict):
    print(f"Error: {path} must contain a JSON object", file=sys.stderr)
    sys.exit(1)

if "herdr-role" not in data:
    sys.exit(0)

current_hash = digest(data["herdr-role"])
expected_hash = digest(expected_entry)
if current_hash == expected_hash or (old_hash and current_hash == old_hash):
    sys.exit(0)

print(
    f"Error: {path} contains a custom 'herdr-role' entry. Move or remove it before installation.",
    file=sys.stderr,
)
sys.exit(1)
PY
}

install_agy_hooks_json() {
  local temp="${agy_hooks_json_target}.new.$$"
  python3 - "$agy_hooks_json_target" "$temp" <<'PY'
import json, os, sys

target, temp = sys.argv[1], sys.argv[2]
data = {}
if os.path.exists(target):
    with open(target, encoding="utf-8") as fh:
        data = json.load(fh)

data["herdr-role"] = {
    "SessionStart": [
        {
            "type": "command",
            "command": "./hooks/herdr-role-inject.sh",
            "timeout": 10,
        }
    ]
}

with open(temp, "w", encoding="utf-8") as fh:
    json.dump(data, fh, indent=2, ensure_ascii=False)
    fh.write("\n")
PY
  mv -f -- "$temp" "$agy_hooks_json_target"
}

remove_agy_hooks_json() {
  local expected_hash=$1 created_by_installer=$2
  [[ -e $agy_hooks_json_target ]] || return 0
  if [[ -z $expected_hash ]]; then
    printf 'Keeping unmanaged Antigravity hooks configuration: %s\n' "$agy_hooks_json_target" >&2
    return 1
  fi
  local temp="${agy_hooks_json_target}.new.$$"
  python3 - "$agy_hooks_json_target" "$temp" "$expected_hash" "$created_by_installer" <<'PY'
import hashlib, json, os, sys

target, temp, expected_hash, created = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

def digest(obj):
    return hashlib.sha256(
        json.dumps(obj, sort_keys=True, separators=(",", ":")).encode("utf-8")
    ).hexdigest()

try:
    with open(target, encoding="utf-8") as fh:
        data = json.load(fh)
except Exception as err:
    print(f"Keeping unreadable hooks configuration: {target} ({err})", file=sys.stderr)
    sys.exit(1)

if not isinstance(data, dict) or "herdr-role" not in data:
    sys.exit(0)

if digest(data["herdr-role"]) != expected_hash:
    print(f"Keeping modified 'herdr-role' entry in {target}", file=sys.stderr)
    sys.exit(1)

del data["herdr-role"]
if not data and created == "1":
    os.remove(target)
    print(f"Removed {target}")
else:
    with open(temp, "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    os.replace(temp, target)
    print(f"Removed 'herdr-role' entry from {target}")
PY
}

resolve_sources() {
  local source_dir=$script_dir all_present=1 path
  if [[ -n $source_dir ]]; then
    for path in "${source_files[@]}"; do
      if [[ ! -s $source_dir/$path ]]; then
        all_present=0
        break
      fi
    done
    if (( all_present )); then
      resolved_source_dir=$source_dir
      return 0
    fi
  fi

  command -v curl >/dev/null 2>&1 || fail "Cannot download files without curl. Install curl or run install.sh from a complete checkout."

  local download_dir repository ref dest
  download_dir=$(mktemp -d "${TMPDIR:-/tmp}/herdr-agent-install.XXXXXXXX") || fail "cannot create a temporary download directory"
  temporary_source_dir=$download_dir
  repository=${HERDR_AGENT_REPOSITORY:-isvoboda/team}
  ref=${HERDR_AGENT_REF:-main}

  for path in "${source_files[@]}"; do
    dest="$download_dir/$path"
    mkdir -p "$(dirname -- "$dest")"
    curl --fail --silent --show-error --location \
      "https://raw.githubusercontent.com/${repository}/${ref}/${path}" \
      --output "$dest" || {
        rm -rf -- "$download_dir"
        temporary_source_dir=''
        fail "could not download $path from $repository at $ref"
      }
    [[ -s $dest ]] || {
      rm -rf -- "$download_dir"
      temporary_source_dir=''
      fail "downloaded file is empty: $path"
    }
  done

  resolved_source_dir=$download_dir
}

install_setup() {
  local old_shell_hash old_codex_prompt_hash old_agy_prompt_hash
  local old_agy_hook_script_hash old_agy_skill_hash old_agy_forgejo_skill_hash old_codex_forgejo_skill_hash old_codex_skill_hash old_agy_hook_entry_hash
  local old_line_added old_hooks_created
  local line_added=0 hooks_created=0
  local shell_hash codex_prompt_hash agy_prompt_hash agy_hook_script_hash agy_skill_hash agy_forgejo_skill_hash codex_forgejo_skill_hash codex_skill_hash agy_hook_entry_hash_val

  resolve_sources
  local repo_dir=$resolved_source_dir
  if [[ -n $temporary_source_dir ]]; then
    trap cleanup_sources EXIT
  fi

  local path
  for path in "${source_files[@]}"; do
    [[ -f $repo_dir/$path ]] || fail "source file is missing: $path"
  done
  command -v sha256sum >/dev/null || fail "Cannot find sha256sum in PATH."
  command -v python3 >/dev/null || fail "Cannot find python3 in PATH."

  old_shell_hash=$(manifest_value shell_sha256)
  old_codex_prompt_hash=$(manifest_value prompt_sha256)
  old_agy_prompt_hash=$(manifest_value agy_prompt_sha256)
  old_agy_hook_script_hash=$(manifest_value agy_hook_script_sha256)
  old_agy_skill_hash=$(manifest_value agy_skill_sha256)
  old_agy_forgejo_skill_hash=$(manifest_value agy_forgejo_skill_sha256)
  old_codex_skill_hash=$(manifest_value codex_skill_sha256)
  old_codex_forgejo_skill_hash=$(manifest_value codex_forgejo_skill_sha256)
  old_agy_hook_entry_hash=$(manifest_value agy_hook_entry_sha256)
  old_line_added=$(manifest_value bashrc_line_added)
  old_hooks_created=$(manifest_value agy_hooks_json_created)

  check_replaceable "$repo_dir/shell/herdr-agent.bash" "$shell_target" "$old_shell_hash"
  check_replaceable "$repo_dir/codex/admin-prompt.md" "$codex_prompt_target" "$old_codex_prompt_hash"
  check_replaceable "$repo_dir/agy/admin-prompt.md" "$agy_prompt_target" "$old_agy_prompt_hash"
  check_replaceable "$repo_dir/agy/herdr-role-inject.sh" "$agy_hook_script_target" "$old_agy_hook_script_hash"
  check_replaceable "$repo_dir/agy/skills/herdr-core/SKILL.md" "$agy_skill_target" "$old_agy_skill_hash"
  check_replaceable "$repo_dir/agy/skills/forgejo/SKILL.md" "$agy_forgejo_skill_target" "$old_agy_forgejo_skill_hash"
  check_replaceable "$repo_dir/codex/skills/herdr-core/SKILL.md" "$codex_skill_target" "$old_codex_skill_hash"
  check_replaceable "$repo_dir/codex/skills/forgejo/SKILL.md" "$codex_forgejo_skill_target" "$old_codex_forgejo_skill_hash"
  check_agy_hooks_json "$old_agy_hook_entry_hash"

  if [[ ! -e $agy_hooks_json_target ]]; then
    hooks_created=1
  elif [[ $old_hooks_created == 1 ]]; then
    hooks_created=1
  fi

  mkdir -p "$role_dir" "$agy_hooks_dir" "$agy_skill_dir" "$agy_forgejo_skill_dir" "$codex_forgejo_skill_dir" "$codex_skill_dir"
  copy_managed_file "$repo_dir/shell/herdr-agent.bash" "$shell_target" 644
  copy_managed_file "$repo_dir/codex/admin-prompt.md" "$codex_prompt_target" 644
  copy_managed_file "$repo_dir/agy/admin-prompt.md" "$agy_prompt_target" 644
  copy_managed_file "$repo_dir/agy/herdr-role-inject.sh" "$agy_hook_script_target" 755
  copy_managed_file "$repo_dir/agy/skills/herdr-core/SKILL.md" "$agy_skill_target" 644
  copy_managed_file "$repo_dir/agy/skills/forgejo/SKILL.md" "$agy_forgejo_skill_target" 644
  copy_managed_file "$repo_dir/codex/skills/herdr-core/SKILL.md" "$codex_skill_target" 644
  copy_managed_file "$repo_dir/codex/skills/forgejo/SKILL.md" "$codex_forgejo_skill_target" 644
  install_agy_hooks_json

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
  codex_prompt_hash=$(hash_file "$codex_prompt_target")
  agy_prompt_hash=$(hash_file "$agy_prompt_target")
  agy_hook_script_hash=$(hash_file "$agy_hook_script_target")
  agy_skill_hash=$(hash_file "$agy_skill_target")
  agy_forgejo_skill_hash=$(hash_file "$agy_forgejo_skill_target")
  codex_skill_hash=$(hash_file "$codex_skill_target")
  codex_forgejo_skill_hash=$(hash_file "$codex_forgejo_skill_target")
  agy_hook_entry_hash_val=$(agy_hook_entry_hash)

  local temp_manifest="${manifest}.new.$$"
  {
    printf 'version=2\n'
    printf 'shell_sha256=%s\n' "$shell_hash"
    printf 'prompt_sha256=%s\n' "$codex_prompt_hash"
    printf 'agy_prompt_sha256=%s\n' "$agy_prompt_hash"
    printf 'agy_hook_script_sha256=%s\n' "$agy_hook_script_hash"
    printf 'agy_skill_sha256=%s\n' "$agy_skill_hash"
    printf 'agy_forgejo_skill_sha256=%s\n' "$agy_forgejo_skill_hash"
    printf 'codex_skill_sha256=%s\n' "$codex_skill_hash"
    printf 'codex_forgejo_skill_sha256=%s\n' "$codex_forgejo_skill_hash"
    printf 'agy_hook_entry_sha256=%s\n' "$agy_hook_entry_hash_val"
    printf 'agy_hooks_json_created=%s\n' "$hooks_created"
    printf 'bashrc_line_added=%s\n' "$line_added"
  } > "$temp_manifest"
  mv -f -- "$temp_manifest" "$manifest"

  printf 'Installed herdr-agent (codex + agy) for %s. Open a new Bash shell or source ~/.bashrc.\n' "${USER:-current user}"
}

remove_managed_file() {
  local target=$1 expected_hash=$2 current_hash
  if [[ ! -e $target ]]; then
    return 0
  fi
  if [[ -z $expected_hash ]]; then
    printf 'Keeping unmanaged file: %s\n' "$target" >&2
    return 1
  fi
  current_hash=$(hash_file "$target")
  if [[ $current_hash != "$expected_hash" ]]; then
    printf 'Keeping modified file: %s\n' "$target" >&2
    return 1
  fi
  rm -- "$target"
  printf 'Removed %s\n' "$target"
}

uninstall_setup() {
  [[ -r $manifest ]] || fail "Cannot read the manifest at $manifest. No files removed."
  command -v sha256sum >/dev/null || fail "Cannot find sha256sum in PATH."
  command -v python3 >/dev/null || fail "Cannot find python3 in PATH."

  local keep_manifest=0
  local shell_hash codex_prompt_hash agy_prompt_hash agy_hook_script_hash agy_skill_hash
  local agy_forgejo_skill_hash codex_forgejo_skill_hash codex_skill_hash agy_hook_entry_hash_val hooks_created line_added
  shell_hash=$(manifest_value shell_sha256)
  codex_prompt_hash=$(manifest_value prompt_sha256)
  agy_prompt_hash=$(manifest_value agy_prompt_sha256)
  agy_hook_script_hash=$(manifest_value agy_hook_script_sha256)
  agy_skill_hash=$(manifest_value agy_skill_sha256)
  agy_forgejo_skill_hash=$(manifest_value agy_forgejo_skill_sha256)
  codex_skill_hash=$(manifest_value codex_skill_sha256)
  codex_forgejo_skill_hash=$(manifest_value codex_forgejo_skill_sha256)
  agy_hook_entry_hash_val=$(manifest_value agy_hook_entry_sha256)
  hooks_created=$(manifest_value agy_hooks_json_created)
  line_added=$(manifest_value bashrc_line_added)

  remove_managed_file "$shell_target" "$shell_hash" || keep_manifest=1
  remove_managed_file "$codex_prompt_target" "$codex_prompt_hash" || keep_manifest=1
  remove_managed_file "$agy_prompt_target" "$agy_prompt_hash" || keep_manifest=1
  remove_managed_file "$agy_hook_script_target" "$agy_hook_script_hash" || keep_manifest=1
  remove_managed_file "$agy_skill_target" "$agy_skill_hash" || keep_manifest=1
  if [[ -n $agy_forgejo_skill_hash ]]; then
    remove_managed_file "$agy_forgejo_skill_target" "$agy_forgejo_skill_hash" || keep_manifest=1
  fi
  if [[ -n $codex_skill_hash ]]; then
    remove_managed_file "$codex_skill_target" "$codex_skill_hash" || keep_manifest=1
  fi
  if [[ -n $codex_forgejo_skill_hash ]]; then
    remove_managed_file "$codex_forgejo_skill_target" "$codex_forgejo_skill_hash" || keep_manifest=1
  fi
  if [[ -n $agy_hook_entry_hash_val ]]; then
    remove_agy_hooks_json "$agy_hook_entry_hash_val" "${hooks_created:-0}" || keep_manifest=1
  fi

  if [[ $line_added == 1 && -f $bashrc ]]; then
    if grep -Fqx -- "$source_line" "$bashrc"; then
      local temp_bashrc="${bashrc}.new.$$"
      awk -v line="$source_line" 'BEGIN { removed = 0 } $0 == line && !removed { removed = 1; next } { print }' "$bashrc" > "$temp_bashrc"
      cat "$temp_bashrc" > "$bashrc"
      rm -- "$temp_bashrc"
      printf 'Removed the launcher source line from %s\n' "$bashrc"
    else
      printf 'Cannot find the launcher line. Keeping Bash configuration: %s\n' "$bashrc" >&2
      keep_manifest=1
    fi
  fi

  rmdir "$role_dir" 2>/dev/null || true
  rmdir "$config_dir/roles" 2>/dev/null || true
  rmdir "$agy_hooks_dir" 2>/dev/null || true
  rmdir "$agy_skill_dir" 2>/dev/null || true
  rmdir "$agy_forgejo_skill_dir" 2>/dev/null || true
  rmdir "$gemini_config_dir/skills" 2>/dev/null || true
  rmdir "$codex_skill_dir" 2>/dev/null || true
  rmdir "$codex_forgejo_skill_dir" 2>/dev/null || true
  rmdir "$codex_config_dir/skills" 2>/dev/null || true
  if (( keep_manifest )); then
    printf 'Uninstall incomplete. Keeping the manifest at %s\n' "$manifest" >&2
  else
    rm -- "$manifest"
    printf 'Uninstalled herdr-agent. Kept other Herdr settings.\n'
  fi
}

case ${1:-} in
  ''|install) install_setup ;;
  uninstall) uninstall_setup ;;
  -h|--help) usage ;;
  *) usage >&2; exit 2 ;;
esac
