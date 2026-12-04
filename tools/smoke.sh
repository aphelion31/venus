#!/usr/bin/env bash
set -euo pipefail

BASE=${BASE:-http://127.0.0.1:3000}

check_ok() {
  local path=$1
  local body
  body=$(curl -sf "${BASE}${path}")
  if ! printf '%s' "$body" | jq -e '.ok == true' >/dev/null; then
    echo "✖ Expected ok=true from ${path}, got: ${body}" >&2
    exit 1
  fi
  echo "✔ GET ${path} -> ${body}"
}

check_ok "/health"
check_ok "/ready"
check_ok "/api/heartbeat"

resp_file=$(mktemp)
trap 'rm -f "$resp_file"' EXIT
status=$(curl -s -o "$resp_file" -w '%{http_code}' "${BASE}/api/unimplemented")
body=$(cat "$resp_file")
if [[ "$status" != "501" ]] || ! printf '%s' "$body" | jq -e '.error.code == "not-implemented" and .error.status == 501' >/dev/null; then
  echo "✖ Expected 501 not-implemented from /api/unimplemented, got HTTP ${status}: ${body}" >&2
  exit 1
fi
echo "✔ GET /api/unimplemented -> 501 ${body}"

echo "VENUS SMOKE OK"
