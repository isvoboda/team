#!/usr/bin/env bash
set -euo pipefail

# Drain stdin sent by Antigravity hooks to avoid broken pipes.
cat >/dev/null || true

role_file="${HERDR_ROLE_FILE:-}"
if [[ -z $role_file || ! -f $role_file || ! -r $role_file || ! -s $role_file ]]; then
  printf '{}\n'
  exit 0
fi

python3 - "$role_file" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as fh:
    content = fh.read().strip()

if not content:
    print("{}")
    raise SystemExit(0)

payload = {
    "injectSteps": [
        {
            "systemMessage": {
                "systemMessage": content,
            }
        }
    ]
}
print(json.dumps(payload, ensure_ascii=False))
PY
