#!/usr/bin/env bash
set -euo pipefail

# Drain stdin sent by Antigravity hooks to avoid broken pipes.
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

python3 - "$role_file" "$local_file" <<'PY'
import json
import sys

parts = []
for path in sys.argv[1:]:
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
