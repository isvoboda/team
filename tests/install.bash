#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
export HOME="$tmp"
skill="$HOME/.codex/skills/herdr-core/SKILL.md"
role="$HOME/.config/herdr/roles/admin/codex.md"
bash install.sh
bash install.sh
cmp codex/skills/herdr-core/SKILL.md "$skill"
cmp codex/admin-prompt.md "$role"
source shell/herdr-agent.bash
for harness in codex agy; do
  [[ $(_herdr_agent_role_file "$harness" admin) == "${role%/*}/$harness.md" ]]
done
bash install.sh uninstall
[[ ! -e $skill && ! -e $role ]]
bash install.sh
echo custom >> "$skill"
if bash install.sh; then exit 1; fi
bash install.sh uninstall
grep -qx custom "$skill"
[[ ! -e $role ]]
