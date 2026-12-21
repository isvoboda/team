#!/usr/bin/env bash
set -euo pipefail

# Read all input from Antigravity to prevent a broken pipe.
cat >/dev/null || true

role_file="${HERDR_ROLE_FILE:-}"
if [[ -z $role_file || ! -f $role_file || ! -r $role_file || ! -s $role_file ]]; then
  printf '{}\n'
  exit 0
fi

local_file="${HERDR_ROLE_LOCAL_FILE:-}"
if [[ -n $local_file && ( ! -f $local_file || ! -r $local_file || ! -s $local_file ) ]]; then
  local_file=""
fi

python3 - "$role_file" "$local_file" "${HERDR_ROLE_PROFILE_DIR:-}" <<'PY'
import json
import sys
from pathlib import Path

profile_dir = sys.argv[3]
paths = sys.argv[1:3]
if profile_dir:
    paths += [str(p) for p in sorted(Path(profile_dir).glob("*.md")) if p.is_file()]
parts = []
for path in paths:
    if not path:
        continue
    with open(path, encoding="utf-8") as fh:
        text = fh.read().strip()
    if text:
        parts.append(text)

if not parts:
    print("{}")
    raise SystemExit(0)

payload = {
    "injectSteps": [
        {
            "systemMessage": {
                "systemMessage": "\n\n".join(parts),
            }
        }
    ]
}
print(json.dumps(payload, ensure_ascii=False))
PY
