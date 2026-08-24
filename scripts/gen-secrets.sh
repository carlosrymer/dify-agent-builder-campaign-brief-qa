#!/usr/bin/env bash
# Replace every "REPLACE" in a values file with a fresh random secret.
# Usage: ./scripts/gen-secrets.sh deploy/values-local.yaml
set -euo pipefail

FILE="${1:?usage: gen-secrets.sh <values-file>}"
[ -f "$FILE" ] || { echo "no such file: $FILE" >&2; exit 1; }

command -v openssl >/dev/null || { echo "openssl is required" >&2; exit 1; }

count=$(grep -c '"REPLACE"' "$FILE" || true)
if [ "$count" -eq 0 ]; then
  echo "nothing to do: no \"REPLACE\" placeholders left in $FILE"
  exit 0
fi

# One distinct secret per placeholder, substituted one at a time.
while grep -q '"REPLACE"' "$FILE"; do
  secret=$(openssl rand -base64 33 | tr -d '\n/+=' | cut -c1-40)
  python3 - "$FILE" "$secret" <<'PY'
import sys
path, secret = sys.argv[1], sys.argv[2]
with open(path) as fh:
    body = fh.read()
with open(path, "w") as fh:
    fh.write(body.replace('"REPLACE"', f'"{secret}"', 1))
PY
done

echo "filled $count secret(s) in $FILE"
echo "this file is gitignored - keep it that way"
