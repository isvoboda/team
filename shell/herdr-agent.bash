_herdr_agent_name() {
  python3 -c '
import sys

text = " ".join("".join(c for c in sys.stdin.read() if c.isprintable()).split())
print(text)
'
}

_herdr_agent_core_name() {
  python3 -c '
import re, sys, unicodedata

text = unicodedata.normalize("NFKD", sys.stdin.read().casefold())
text = "".join(c for c in text if not unicodedata.combining(c))
name = re.sub("[^a-z0-9_]+", "-", text).strip("-_")
if not name:
    sys.exit("The agent name must contain a letter or digit usable in ASCII.")
if re.fullmatch("t[1-9][a-z0-9]*", name):
    name = "agent-" + name
print(name[:32].rstrip("-_"))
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
  local harness role role_file agent_name core_name launch address

  if [[ ${1:-} == -h || ${1:-} == --help ]]; then
    cat <<'HELP'
Usage: herdr-agent <codex|claude|pi|agy> [name ...]
       herdr-agent <codex|claude|pi|agy> --role <role> [name ...]

Start the selected harness. The default role is admin.
To select another role, use --role <role>. The agent name is optional.

The launcher first checks ~/.config/herdr/roles/<role>/<harness>.md.
If the file is missing, empty, or unreadable, the launcher checks
~/.config/herdr/roles/<role>.md.

If ~/.config/herdr/roles/<role>/local.md is readable and contains data,
the launcher appends its instructions to the role. It then loads nonempty
*.md files from ~/.config/herdr/roles/<role>/profiles/ in filename order.

Inside Herdr Core, run here and use the name as the initial title.
Named Codex sessions keep the supplied title. The terminal keeps its Core ID and name.
Outside Core, a name starts a new Core terminal and attaches to it.
The Core name uses lowercase ASCII, removes accents, replaces spaces
and punctuation with hyphens, keeps underscores and stops at 32 characters.
Names that resemble terminal IDs get an agent- prefix. Names must be unique.
Detach with Ctrl+\ and reconnect with hc attach <core-name>.
Without a name, run here with the harness and role as the initial title.
Enter the first task after the agent starts.

Examples:
  herdr-agent codex
  herdr-agent agy
  herdr-agent agy "Deployment"
  herdr-agent codex --role reviewer "API Review"
HELP
    return 0
  fi

  if (( $# < 1 )); then
    printf 'Usage: herdr-agent <codex|claude|pi|agy> [name ...] (see --help)\n' >&2
    return 2
  fi

  harness=$1
  shift
  role=admin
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
  agent_name="$harness · $role"
  if (( $# > 0 )); then
    agent_name=$(_herdr_agent_name <<<"$*") || return 1
    if [[ -z $agent_name ]]; then
      printf 'The agent name must contain visible characters.\n' >&2
      return 2
    fi
    if [[ -n ${HC_TERMINAL_ID:-} ]]; then
      _herdr_agent_start "$harness" "$role" "$role_file" "$agent_name" named
      return $?
    fi
    core_name=$(_herdr_agent_core_name <<<"$agent_name") || return 2
    # Pass user input as positional arguments, never as shell source.
    launch=$(hc run --bg --no-notify --name "$core_name" --cwd "$PWD" \
      bash -ic '_herdr_agent_start "$@"' herdr-agent \
      "$harness" "$role" "$role_file" "$agent_name" named) || return 1
    address=$(python3 -c 'import json, sys; print(json.load(sys.stdin)["address"])' <<<"$launch") || return 1
    printf 'Herdr: %s (%s)\n' "$core_name" "$address"
    hc attach "$address"
    return $?
  fi
  _herdr_agent_start "$harness" "$role" "$role_file" "$agent_name"
}

_herdr_agent_start() {
  local HERDR_ROLE_FILE="" HERDR_ROLE_LOCAL_FILE="" HERDR_ROLE_PROFILE_DIR=""
  local harness=$1 role=$2 role_file=$3 agent_name=$4
  local local_role_file role_instructions local_instructions profile_file codex_config agy_settings

  role_instructions=$(<"$role_file") || return 1
  local_role_file=$(_herdr_agent_local_role_file "$role" || true)
  if [[ -n $local_role_file ]]; then
    local_instructions=$(<"$local_role_file") || return 1
    role_instructions+=$'\n\n'"$local_instructions"
  fi

  # All harnesses use the same optional private profiles for this role.
  for profile_file in "$HOME/.config/herdr/roles/$role/profiles/"*.md; do
    if [[ -f $profile_file && -r $profile_file && -s $profile_file ]]; then
      local_instructions=$(<"$profile_file") || return 1
      role_instructions+=$'\n\n'"$local_instructions"
    fi
  done

  _herdr_agent_title "$agent_name"

  case $harness in
    codex)
      codex_config=$(_herdr_codex_instructions <<<"$role_instructions") || return 1
      local -a title_args=()
      if [[ ${5:-} == named ]]; then
        title_args=(-c 'tui.terminal_title=[]')
      fi
      codex --no-daemon --dangerously-bypass-approvals-and-sandbox -c "$codex_config" "${title_args[@]}"
      ;;
    claude|pi)
      "$harness" --append-system-prompt "$role_instructions"
      ;;
    agy)
      _herdr_agy_check_hook || return 1
      agy_settings='{"agentMode":"","enableTerminalSandbox":false}'
      HERDR_ROLE_FILE="$role_file" HERDR_ROLE_LOCAL_FILE="$local_role_file" HERDR_ROLE_PROFILE_DIR="$HOME/.config/herdr/roles/$role/profiles" agy --dangerously-skip-permissions --settings="$agy_settings"
      ;;
  esac
}
