_herdr_task_metadata() {
  python3 -c '
import re, sys, unicodedata

text = " ".join("".join(c for c in sys.stdin.read() if c.isprintable()).split())
title = text[:56].rstrip() + ("…" if len(text) > 56 else "")
match = re.search(r"\b(?=[A-Za-z0-9-]*\d)[A-Za-z][A-Za-z0-9]*(?:-[A-Za-z0-9]+){1,4}\b", text)
key = match.group(0) if match else text
plain = unicodedata.normalize("NFKD", key).encode("ascii", "ignore").decode("ascii")
slug = re.sub(r"[^A-Za-z0-9]+", "-", plain).strip("-").lower()[:32].rstrip("-") or "ukol"
print(f"{title}\t{slug}")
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

_herdr_agent_label() {
  local harness=$1 role=$2 task_key=$3
  [[ -n ${HC_TERMINAL_ID:-} ]] || return 0
  hc label "$HC_TERMINAL_ID" "harness=$harness" "role=$role" "task_key=$task_key" persona= mode= ||
    printf 'Varování: štítky Herdr terminálu se nepodařilo aktualizovat.\n' >&2
}

_herdr_agent_title() {
  local title=$1

  # Herdr Core reads the terminal title from OSC 0/2.
  printf '\033]0;%s\007' "$title"
}

herdr-agent() {
  local harness role role_file role_prompt task_prompt='' task_metadata task_key title prompt

  if [[ ${1:-} == -h || ${1:-} == --help ]]; then
    cat <<'HELP'
Použití: herdr-agent <codex|claude|pi> [úkol ...]
         herdr-agent <codex|claude|pi> --role <role> [úkol ...]

Spustí zvolený harness s výchozí rolí koordinator. Úkol je volitelný.
Jinou roli lze zadat pomocí --role.
Role se hledá v ~/.config/herdr/roles/<role>/<harness>.md, poté v
~/.config/herdr/roles/<role>.md.

Nastaví štítky Herdr Core a terminálový titulek podle úkolu.
Příklady:
  herdr-agent codex
  herdr-agent codex "Prověř penetrační testy"
  herdr-agent codex --role reviewer "Zkontroluj poslední změny"
HELP
    return 0
  fi

  if (( $# < 1 )); then
    printf 'Použití: herdr-agent <codex|claude|pi> [úkol ...] (viz --help)\n' >&2
    return 2
  fi

  harness=$1
  shift
  role=koordinator
  if [[ ${1:-} == --role ]]; then
    if (( $# < 2 )); then
      printf 'Volba --role vyžaduje název role.\n' >&2
      return 2
    fi
    role=$2
    shift 2
  fi
  case $harness in
    codex|claude|pi) ;;
    *) printf 'Neznámý harness: %s (povolené: codex, claude, pi)\n' "$harness" >&2; return 2 ;;
  esac
  if [[ ! $role =~ ^[a-z][a-z0-9_-]{0,31}$ ]]; then
    printf 'Neplatný název role: %s\n' "$role" >&2
    return 2
  fi
  if ! command -v "$harness" >/dev/null 2>&1; then
    printf 'Harness není dostupný v PATH: %s\n' "$harness" >&2
    return 127
  fi
  role_file=$(_herdr_agent_role_file "$harness" "$role") || {
    printf 'Soubor instrukcí role %s pro %s nebyl nalezen.\n' "$role" "$harness" >&2
    return 1
  }
  role_prompt=$(<"$role_file") || return 1

  if (( $# > 0 )); then
    task_prompt=$*
    task_metadata=$(_herdr_task_metadata <<<"$task_prompt") || {
      printf 'Chyba: identifikátor úkolu nelze vytvořit.\n' >&2
      return 1
    }
    IFS=$'\t' read -r title task_key <<<"$task_metadata"
  else
    task_key=$role
    title="$harness · $role"
  fi

  _herdr_agent_label "$harness" "$role" "$task_key" || :
  _herdr_agent_title "$title"

  case $harness in
    codex)
      prompt=$role_prompt
      if [[ -n $task_prompt ]]; then
        prompt+=$'\n\nPrvní úkol:\n'
        prompt+=$task_prompt
      fi
      codex --no-daemon "$prompt"
      ;;
    claude)
      if [[ -n $task_prompt ]]; then
        claude --append-system-prompt "$role_prompt" -- "$task_prompt"
      else
        claude --append-system-prompt "$role_prompt"
      fi
      ;;
    pi)
      if [[ -n $task_prompt ]]; then
        pi --append-system-prompt "$role_prompt" -- "$task_prompt"
      else
        pi --append-system-prompt "$role_prompt"
      fi
      ;;
  esac
}
