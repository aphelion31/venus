#!/usr/bin/env bash
set -euo pipefail

BASE=${BASE:-http://127.0.0.1:3000}
ADMIN_USER=${ADMIN_USER:-admin}
ADMIN_PASS=${ADMIN_PASS:-Venus-rocks-2026}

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

http_req() {
  local method=$1
  local path=$2
  local auth_hdr=${3:-}
  local data=${4:-}
  local out
  out=$(mktemp)
  local args=(-s -o "$out" -w '%{http_code}' -X "$method")
  if [[ -n "$auth_hdr" ]]; then
    args+=(-H "Authorization: Bearer ${auth_hdr}")
  fi
  if [[ -n "$data" ]]; then
    args+=(-H "Content-Type: application/json" -d "$data")
  fi
  local code
  code=$(curl "${args[@]}" "${BASE}${path}")
  printf '%s\n%s' "$code" "$(cat "$out")"
  rm -f "$out"
}

check_ok "/health"
check_ok "/ready"
check_ok "/api/heartbeat"

# 1. Invalid login -> 401 incorrect-username-password
res=$(http_req POST "/api/auth/login" "" "{\"username\":\"${ADMIN_USER}\",\"password\":\"wrong-pass\"}")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "401" ]] && printf '%s' "$body" | jq -e '.error.code == "incorrect-username-password"' >/dev/null
echo "✔ POST /api/auth/login (bad password) -> 401"

# 2. Valid admin login
res=$(http_req POST "/api/auth/login" "" "{\"username\":\"${ADMIN_USER}\",\"password\":\"${ADMIN_PASS}\"}")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]] || { echo "Login failed ($code): $body" >&2; exit 1; }
ADMIN_TOKEN=$(printf '%s' "$body" | jq -r '.token')
[[ -n "$ADMIN_TOKEN" && "$ADMIN_TOKEN" != "null" ]]
echo "✔ POST /api/auth/login -> 200 (admin token)"

# 3. Verify & /api/me
res=$(http_req POST "/api/auth/verify" "$ADMIN_TOKEN")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]] && printf '%s' "$body" | jq -e '.isAdmin == true' >/dev/null
echo "✔ POST /api/auth/verify -> 200"

res=$(http_req GET "/api/me" "$ADMIN_TOKEN")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]] && printf '%s' "$body" | jq -e '.authType == "session"' >/dev/null
echo "✔ GET /api/me -> 200"

# 4. API key lifecycle + blocked path check
res=$(http_req POST "/api/me/api-keys" "$ADMIN_TOKEN" '{"name":"smoke-key"}')
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]]
KEY_ID=$(printf '%s' "$body" | jq -r '.id')
API_KEY=$(printf '%s' "$body" | jq -r '.key')
[[ "$API_KEY" == umami_* ]]
echo "✔ POST /api/me/api-keys -> 200 (${API_KEY:0:14}...)"

res=$(http_req GET "/api/me/websites" "$API_KEY")
code=$(printf '%s' "$res" | head -n1)
[[ "$code" == "200" ]]
echo "✔ GET /api/me/websites via API key -> 200"

res=$(http_req GET "/api/admin/users" "$API_KEY")
code=$(printf '%s' "$res" | head -n1)
[[ "$code" == "401" ]]
echo "✔ GET /api/admin/users via API key blocked -> 401"

res=$(http_req DELETE "/api/me/api-keys/${KEY_ID}" "$ADMIN_TOKEN")
code=$(printf '%s' "$res" | head -n1)
[[ "$code" == "200" ]]
echo "✔ DELETE /api/me/api-keys/${KEY_ID} -> 200"

# 5. Create user + login + password change invalidates old token
SMOKE_USER="smoke_$(date +%s)"
res=$(http_req POST "/api/users" "$ADMIN_TOKEN" "{\"username\":\"${SMOKE_USER}\",\"password\":\"InitialPass123!\",\"role\":\"user\"}")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]]
USER_ID=$(printf '%s' "$body" | jq -r '.id')
echo "✔ POST /api/users -> 200 (${SMOKE_USER})"

res=$(http_req POST "/api/auth/login" "" "{\"username\":\"${SMOKE_USER}\",\"password\":\"InitialPass123!\"}")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]]
USER_OLD_TOKEN=$(printf '%s' "$body" | jq -r '.token')

res=$(http_req POST "/api/me/password" "$USER_OLD_TOKEN" '{"currentPassword":"InitialPass123!","newPassword":"UpdatedPass456!"}')
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]]
USER_NEW_TOKEN=$(printf '%s' "$body" | jq -r '.token')

res=$(http_req GET "/api/me" "$USER_OLD_TOKEN")
[[ "$(printf '%s' "$res" | head -n1)" == "401" ]]
res=$(http_req GET "/api/me" "$USER_NEW_TOKEN")
[[ "$(printf '%s' "$res" | head -n1)" == "200" ]]
echo "✔ POST /api/me/password invalidates old token & issues valid new token"

# 6. Teams create + join + list + admin list + cleanup
res=$(http_req POST "/api/teams" "$ADMIN_TOKEN" '{"name":"Smoke Team"}')
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]]
TEAM_ID=$(printf '%s' "$body" | jq -r '.[0].id')
ACCESS_CODE=$(printf '%s' "$body" | jq -r '.[0].accessCode')
echo "✔ POST /api/teams -> 200 (${TEAM_ID})"

res=$(http_req POST "/api/teams/join" "$USER_NEW_TOKEN" "{\"accessCode\":\"${ACCESS_CODE}\"}")
[[ "$(printf '%s' "$res" | head -n1)" == "200" ]]
res=$(http_req GET "/api/teams/${TEAM_ID}/users" "$USER_NEW_TOKEN")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]] && printf '%s' "$body" | jq -e '.count >= 2' >/dev/null
echo "✔ POST /api/teams/join & GET /api/teams/${TEAM_ID}/users -> 200"

res=$(http_req GET "/api/admin/users" "$ADMIN_TOKEN")
[[ "$(printf '%s' "$res" | head -n1)" == "200" ]]
res=$(http_req GET "/api/admin/teams" "$ADMIN_TOKEN")
[[ "$(printf '%s' "$res" | head -n1)" == "200" ]]
res=$(http_req GET "/api/admin/websites" "$ADMIN_TOKEN")
[[ "$(printf '%s' "$res" | head -n1)" == "200" ]]
echo "✔ GET /api/admin/{users,teams,websites} -> 200"

res=$(http_req DELETE "/api/teams/${TEAM_ID}" "$ADMIN_TOKEN")
[[ "$(printf '%s' "$res" | head -n1)" == "200" ]]
res=$(http_req DELETE "/api/users/${USER_ID}" "$ADMIN_TOKEN")
[[ "$(printf '%s' "$res" | head -n1)" == "200" ]]
echo "✔ Cleanup team & user -> 200"

# 7. 2FA status + initiate/cancel
res=$(http_req GET "/api/2fa/status" "$ADMIN_TOKEN")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]] && printf '%s' "$body" | jq -e '.isConfigured == true and .isEnabled == false' >/dev/null
res=$(http_req POST "/api/2fa/setup/initiate" "$ADMIN_TOKEN")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
[[ "$code" == "200" ]] && printf '%s' "$body" | jq -e '.manualKey != null and .qrCodeDataUrl != null' >/dev/null
res=$(http_req POST "/api/2fa/setup/cancel" "$ADMIN_TOKEN")
[[ "$(printf '%s' "$res" | head -n1)" == "200" ]]
echo "✔ GET /api/2fa/status + POST /api/2fa/setup/{initiate,cancel} -> 200"

# 8. Unported endpoint fallback
res=$(http_req GET "/api/unimplemented")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
if [[ "$code" != "501" ]] || ! printf '%s' "$body" | jq -e '.error.code == "not-implemented" and .error.status == 501' >/dev/null; then
  echo "✖ Expected 501 not-implemented from /api/unimplemented, got HTTP ${code}: ${body}" >&2
  exit 1
fi
echo "✔ GET /api/unimplemented -> 501"

echo "VENUS SMOKE OK"
