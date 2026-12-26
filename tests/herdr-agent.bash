#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
source shell/herdr-agent.bash

check_name() {
  local actual
  actual=$(_herdr_agent_core_name <<<"$1")
  if [[ $actual != "$2" ]]; then
    printf 'Expected %s, got %s\n' "$2" "$actual" >&2
    exit 1
  fi
}

check_name '  Příliš   žluťoučký kůň! ' prilis-zlutoucky-kun
check_name 'Frontend v1/v2' frontend-v1-v2
check_name 'API_v2 / Release 1.2.4' api_v2-release-1-2-4
check_name t108 agent-t108
check_name 123456789012345678901234567890123 12345678901234567890123456789012
if _herdr_agent_core_name <<<'!!!' 2>/dev/null; then exit 1; fi

# Exercise the launcher without starting agents or contacting a running core.
codex() { return 1; }
agy() { return 1; }
_herdr_agent_role_file() { echo "/roles/$2/$1.md"; }
_herdr_agent_start() { echo "local $1 $2 $4${5:+ $5}"; }
hc() {
  case $1 in
    run)
      [[ $* == *'--name api-review '* ]] || return 1
      [[ ${@: -5} == "$harness admin /roles/admin/$harness.md API Review named" ]] || return 1
      [[ ${busy:-0} == 0 ]] || return 1
      echo '{"address":"t42"}'
      ;;
    attach) echo "attached $2" ;;
    *) return 1 ;;
  esac
}

unset HC_TERMINAL_ID
for harness in codex agy; do
  result=$(HC_TERMINAL_ID=t7 herdr-agent "$harness" --role admin "API Review")
  [[ $result == "local $harness admin API Review named" ]]
  result=$(HC_TERMINAL_ID=t7 herdr-agent "$harness" "日本語")
  [[ $result == "local $harness admin 日本語 named" ]]
  result=$(herdr-agent "$harness" --role admin "API Review")
  [[ $result == *'attached t42' ]]
  result=$(herdr-agent "$harness")
  [[ $result == "local $harness admin $harness · admin" ]]
  if busy=1 herdr-agent "$harness" "API Review"; then exit 1; fi
done

# Exercise Codex title handling in the real _herdr_agent_start.
source shell/herdr-agent.bash
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
printf 'Admin instructions\n' > "$tmp/codex.md"
_herdr_agent_local_role_file() { return 1; }
_herdr_agent_title() { :; }
_herdr_codex_instructions() { echo 'developer_instructions="test"'; }
codex() { printf '%s\n' "$*"; }

result=$(HOME="$tmp" _herdr_agent_start codex admin "$tmp/codex.md" "API Review" named)
[[ $result == *"-c tui.terminal_title=[]"* ]]
result=$(HOME="$tmp" _herdr_agent_start codex admin "$tmp/codex.md" "codex · admin")
[[ $result != *"tui.terminal_title"* ]]
