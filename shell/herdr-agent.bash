_herdr_task_title() {
  python3 -c '
import sys

text = " ".join("".join(c for c in sys.stdin.read() if c.isprintable()).split())
title = text[:56].rstrip() + ("…" if len(text) > 56 else "")
print(title)
'
}

_herdr_agent_role_file() {
  local harness=$1 role=$2 candidate
  local -a candidates=(
    "$HOME/.config/herdr/roles/$role/$harness.md"
    "$HOME/.config/herdr/roles/$role.md"
  )

  for candidate in "${candidates[@]}"; do
    if [[ -r $candidate && -s $candidate ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

_herdr_agent_local_role_file() {
  local role=$1
  local candidate="$HOME/.config/herdr/roles/$role/local.md"

  if [[ -r $candidate && -s $candidate ]]; then
    printf '%s\n' "$candidate"
    return 0
  fi
  return 1
}

_herdr_agent_title() {
  local title=$1

  # Herdr Core reads the terminal title from OSC 0/2.
  printf '\033]0;%s\007' "$title"
}

_herdr_codex_instructions() {
  python3 -c '
import json, subprocess, sys

role = sys.stdin.read()
p = subprocess.Popen(["codex", "app-server"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
try:
    def request(number, method, params):
        p.stdin.write(json.dumps({"id": number, "method": method, "params": params}) + "\n")
        p.stdin.flush()
        for line in p.stdout:
            message = json.loads(line)
            if message.get("id") == number:
                if "error" in message:
                    raise RuntimeError(message["error"].get("message", "Codex configuration error"))
                return message["result"]
        raise RuntimeError("Codex app-server ended unexpectedly")
    request(1, "initialize", {"clientInfo": {"name": "herdr-agent", "version": "1"}, "capabilities": {}})
    config = request(2, "config/read", {"includeLayers": False})["config"]
    existing = config.get("developer_instructions") or ""
    if not isinstance(existing, str):
        raise RuntimeError("developer_instructions is not a string")
    print("developer_instructions=" + json.dumps("\n\n".join(x for x in (existing, role) if x), ensure_ascii=False))
except (OSError, ValueError, KeyError, RuntimeError) as error:
    print("Cannot read Codex configuration: " + str(error), file=sys.stderr)
    sys.exit(1)
finally:
    p.terminate()
    p.wait()
'
}

_herdr_agy_check_hook() {
  local hooks_json="$HOME/.gemini/config/hooks.json"
  local hook_script="$HOME/.gemini/config/hooks/herdr-role-inject.sh"

  if [[ ! -x $hook_script ]]; then
    printf 'Cannot execute the Antigravity role hook at %s. Run install.sh again.\n' "$hook_script" >&2
    return 1
  fi
  if [[ ! -r $hooks_json ]]; then
    printf 'Cannot read the Antigravity hooks configuration at %s. Run install.sh again.\n' "$hooks_json" >&2
    return 1
  fi

  python3 - "$hooks_json" <<'PY'
import json
import sys

path = sys.argv[1]
try:
    with open(path, encoding="utf-8") as fh:
        data = json.load(fh)
    entry = data.get("herdr-role")
    if not isinstance(entry, dict):
        raise ValueError("missing 'herdr-role' entry")
    if entry.get("enabled") is False:
        raise ValueError("'herdr-role' hook is disabled")
    handlers = entry.get("SessionStart")
    if not isinstance(handlers, list) or not handlers:
        raise ValueError("'herdr-role' has no SessionStart handlers")
except (OSError, ValueError) as error:
    print(f"Invalid Antigravity hooks configuration ({path}): {error}. Run install.sh again.", file=sys.stderr)
    sys.exit(1)
PY
}

herdr-agent() {
  local harness role role_file local_role_file role_instructions local_instructions task_prompt='' title codex_config agy_settings

  if [[ ${1:-} == -h || ${1:-} == --help ]]; then
    cat <<'HELP'
Usage: herdr-agent <codex|claude|pi|agy> [task ...]
       herdr-agent <codex|claude|pi|agy> --role <role> [task ...]

Start the selected harness. The default role is coordinator.
To select another role, use --role <role>. The task is optional.

The launcher first checks ~/.config/herdr/roles/<role>/<harness>.md.
If the file is missing, empty, or unreadable, the launcher checks
~/.config/herdr/roles/<role>.md.

If ~/.config/herdr/roles/<role>/local.md is readable and contains data,
the launcher appends its instructions to the role.

If you specify a task, the launcher uses it for the terminal title.
Otherwise, the title shows the harness and role.

Examples:
  herdr-agent codex
  herdr-agent agy
  herdr-agent agy "Review the deployment plan"
  herdr-agent codex --role reviewer "Review the latest changes"
HELP
    return 0
  fi

  if (( $# < 1 )); then
    printf 'Usage: herdr-agent <codex|claude|pi|agy> [task ...] (see --help)\n' >&2
    return 2
  fi

  harness=$1
  shift
  role=coordinator
  if [[ ${1:-} == --role ]]; then
    if (( $# < 2 )); then
      printf 'The --role option requires a role name.\n' >&2
      return 2
    fi
    role=$2
    shift 2
  fi
  case $harness in
    codex|claude|pi|agy) ;;
    *) printf 'Unknown harness: %s (allowed: codex, claude, pi, agy)\n' "$harness" >&2; return 2 ;;
  esac
  if [[ ! $role =~ ^[a-z][a-z0-9_-]{0,31}$ ]]; then
    printf 'Invalid role name: %s\n' "$role" >&2
    return 2
  fi
  if ! command -v "$harness" >/dev/null 2>&1; then
    printf 'Harness is not available in PATH: %s\n' "$harness" >&2
    return 127
  fi
  role_file=$(_herdr_agent_role_file "$harness" "$role") || {
    printf 'Cannot find instructions for role %s and harness %s.\n' "$role" "$harness" >&2
    return 1
  }
  role_instructions=$(<"$role_file") || return 1
  local_role_file=$(_herdr_agent_local_role_file "$role" || true)
  if [[ -n $local_role_file ]]; then
    local_instructions=$(<"$local_role_file") || return 1
    role_instructions+=$'\n\n'"$local_instructions"
  fi

  if (( $# > 0 )); then
    task_prompt=$*
    title=$(_herdr_task_title <<<"$task_prompt") || {
      printf 'Error: Cannot create the terminal title.\n' >&2
      return 1
    }
  else
    title="$harness · $role"
  fi

  _herdr_agent_title "$title"

  case $harness in
    codex)
      codex_config=$(_herdr_codex_instructions <<<"$role_instructions") || return 1
      if [[ -n $task_prompt ]]; then
        codex --no-daemon --dangerously-bypass-approvals-and-sandbox -c "$codex_config" "$task_prompt"
      else
        codex --no-daemon --dangerously-bypass-approvals-and-sandbox -c "$codex_config"
      fi
      ;;
    claude)
      if [[ -n $task_prompt ]]; then
        claude --append-system-prompt "$role_instructions" -- "$task_prompt"
      else
        claude --append-system-prompt "$role_instructions"
      fi
      ;;
    pi)
      if [[ -n $task_prompt ]]; then
        pi --append-system-prompt "$role_instructions" -- "$task_prompt"
      else
        pi --append-system-prompt "$role_instructions"
      fi
      ;;
    agy)
      _herdr_agy_check_hook || return 1
      agy_settings='{"agentMode":"","enableTerminalSandbox":false}'
      if [[ -n $task_prompt ]]; then
        HERDR_ROLE_FILE="$role_file" HERDR_ROLE_LOCAL_FILE="$local_role_file" agy --dangerously-skip-permissions --settings="$agy_settings" --prompt-interactive="$task_prompt"
      else
        HERDR_ROLE_FILE="$role_file" HERDR_ROLE_LOCAL_FILE="$local_role_file" agy --dangerously-skip-permissions --settings="$agy_settings"
      fi
      ;;
  esac
}
