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

# 8. Wave 2 tracker scripts & bot filtering
script_ct=$(curl -sf -o /dev/null -w '%{content_type}' "${BASE}/script.js")
[[ "$script_ct" == application/javascript* ]]
curl -sf "${BASE}/script.js" | grep -q 'umami'
recorder_ct=$(curl -sf -o /dev/null -w '%{content_type}' "${BASE}/recorder.js")
[[ "$recorder_ct" == application/javascript* ]]
echo "✔ GET /script.js & /recorder.js -> 200 (application/javascript)"

bot_res=$(curl -sf -X POST -H "Content-Type: application/json" -A "curl/8.7.1" \
  -d '{"type":"event","payload":{"website":"00000000-0000-0000-0000-000000000000","url":"/"}}' \
  "${BASE}/api/send")
printf '%s' "$bot_res" | jq -e '.beep == "boop"' >/dev/null
echo "✔ POST /api/send (bot UA) -> beep: boop"

# 9. Wave 2 live DB ingestion & GeoIP checks (when DATABASE_URL is provided)
if [[ -n "${DATABASE_URL:-}" ]]; then
  BROWSER_UA="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
  SMOKE_SITE_ID=$(uuidgen | tr '[:upper:]' '[:lower:]')
  SMOKE_LINK_ID=$(uuidgen | tr '[:upper:]' '[:lower:]')
  SMOKE_PIXEL_ID=$(uuidgen | tr '[:upper:]' '[:lower:]')
  SMOKE_SLUG="smoke-$(date +%s)"

  psql "$DATABASE_URL" -v ON_ERROR_STOP=1 >/dev/null <<SQL
    INSERT INTO website (website_id, name, domain, created_at)
    VALUES ('${SMOKE_SITE_ID}', 'Smoke Site', 'smoke.example.com', now());
    INSERT INTO link (link_id, name, url, slug, created_at)
    VALUES ('${SMOKE_LINK_ID}', 'Smoke Link', 'https://venus.example.com/dest', '${SMOKE_SLUG}', now());
    INSERT INTO pixel (pixel_id, name, slug, created_at)
    VALUES ('${SMOKE_PIXEL_ID}', 'Smoke Pixel', '${SMOKE_SLUG}-px', now());
SQL

  # 9a. Pageview with UTM + gclid
  pv_res=$(curl -sf -X POST -H "Content-Type: application/json" -A "$BROWSER_UA" \
    -d "{\"type\":\"event\",\"payload\":{\"website\":\"${SMOKE_SITE_ID}\",\"hostname\":\"smoke.example.com\",\"url\":\"https://smoke.example.com/pricing?utm_source=hn&gclid=g123\",\"referrer\":\"https://news.ycombinator.com/\",\"title\":\"Pricing\",\"screen\":\"1440x900\",\"language\":\"en-US\"}}" \
    "${BASE}/api/send")
  CACHE_TOKEN=$(printf '%s' "$pv_res" | jq -r '.cache')
  SESSION_ID=$(printf '%s' "$pv_res" | jq -r '.sessionId')
  VISIT_ID=$(printf '%s' "$pv_res" | jq -r '.visitId')
  [[ -n "$CACHE_TOKEN" && "$CACHE_TOKEN" != "null" && -n "$SESSION_ID" && "$SESSION_ID" != "null" ]]
  echo "✔ POST /api/send (pageview) -> 200 (sessionId=${SESSION_ID})"

  # 9b. Custom event + revenue + cache header reuse
  ev_res=$(curl -sf -X POST -H "Content-Type: application/json" -H "x-umami-cache: ${CACHE_TOKEN}" -A "$BROWSER_UA" \
    -d "{\"type\":\"event\",\"payload\":{\"website\":\"${SMOKE_SITE_ID}\",\"hostname\":\"smoke.example.com\",\"url\":\"/pricing\",\"name\":\"checkout\",\"data\":{\"plan\":\"pro\",\"revenue\":49.5,\"currency\":\"usd\"}}}" \
    "${BASE}/api/send")
  [[ "$(printf '%s' "$ev_res" | jq -r '.sessionId')" == "$SESSION_ID" ]]
  [[ "$(printf '%s' "$ev_res" | jq -r '.visitId')" == "$VISIT_ID" ]]
  echo "✔ POST /api/send (custom event + revenue + x-umami-cache reuse) -> 200"

  # 9c. Identify + performance + error + batch + record
  id_res=$(curl -sf -X POST -H "Content-Type: application/json" -H "x-umami-cache: ${CACHE_TOKEN}" -A "$BROWSER_UA" \
    -d "{\"type\":\"identify\",\"payload\":{\"website\":\"${SMOKE_SITE_ID}\",\"id\":\"usr-smoke\",\"data\":{\"tier\":\"enterprise\"}}}" \
    "${BASE}/api/send")
  [[ "$(printf '%s' "$id_res" | jq -r '.sessionId')" == "$SESSION_ID" ]]

  perf_res=$(curl -sf -X POST -H "Content-Type: application/json" -H "x-umami-cache: ${CACHE_TOKEN}" -A "$BROWSER_UA" \
    -d "{\"type\":\"performance\",\"payload\":{\"website\":\"${SMOKE_SITE_ID}\",\"url\":\"/pricing\",\"lcp\":1200.5,\"inp\":45.0,\"cls\":0.02,\"fcp\":610.0,\"ttfb\":110.0}}" \
    "${BASE}/api/send")
  [[ -n "$(printf '%s' "$perf_res" | jq -r '.sessionId')" ]]

  ERR_EVENT_ID=$(uuidgen | tr '[:upper:]' '[:lower:]')
  err_res=$(curl -sf -X POST -H "Content-Type: application/json" -A "$BROWSER_UA" \
    -d "{\"type\":\"error\",\"payload\":{\"version\":1,\"website\":\"${SMOKE_SITE_ID}\",\"eventId\":\"${ERR_EVENT_ID}\",\"timestamp\":$(date +%s),\"name\":\"TypeError\",\"message\":\"smoke boom\",\"stack\":\"TypeError: smoke boom\n    at buy (https://smoke.example.com/app.js:12:3)\",\"handled\":false,\"url\":\"https://smoke.example.com/pricing\"}}" \
    "${BASE}/api/send")
  [[ -n "$(printf '%s' "$err_res" | jq -r '.sessionId')" ]]

  batch_res=$(curl -sf -X POST -H "Content-Type: application/json" -A "$BROWSER_UA" \
    -d "[{\"type\":\"event\",\"payload\":{\"website\":\"${SMOKE_SITE_ID}\",\"url\":\"/a\"}},{\"type\":\"event\",\"payload\":{\"website\":\"${SMOKE_SITE_ID}\",\"url\":\"/b\"}}]" \
    "${BASE}/api/batch")
  [[ "$(printf '%s' "$batch_res" | jq 'length')" == "2" ]]

  rec_res=$(curl -sf -X POST -H "Content-Type: application/json" -A "$BROWSER_UA" \
    -d "{\"website\":\"${SMOKE_SITE_ID}\",\"sessionId\":\"${SESSION_ID}\",\"visitId\":\"${VISIT_ID}\",\"chunkIndex\":0,\"events\":[{\"type\":4,\"data\":{\"width\":1440}}],\"heatmapEvents\":[{\"urlPath\":\"/pricing\",\"eventType\":1,\"x\":120,\"y\":340,\"pageX\":120,\"pageY\":340,\"pageW\":1440,\"viewportW\":1440,\"viewportH\":900}]}" \
    "${BASE}/api/record")
  printf '%s' "$rec_res" | jq -e '.ok == true' >/dev/null
  echo "✔ POST /api/send (identify, performance, error), /api/batch, /api/record -> 200"

  # 9d. Short link (/q) + Pixel (/p)
  link_hdr=$(mktemp)
  link_code=$(curl -s -o /dev/null -D "$link_hdr" -w '%{http_code}' -A "$BROWSER_UA" "${BASE}/q/${SMOKE_SLUG}?ref=smoke")
  [[ "$link_code" == "307" ]]
  grep -qi '^location: https://venus.example.com/dest' "$link_hdr"
  rm -f "$link_hdr"

  px_out=$(mktemp)
  px_ct=$(curl -sf -o "$px_out" -w '%{content_type}' -A "$BROWSER_UA" "${BASE}/p/${SMOKE_SLUG}-px?open=1")
  [[ "$px_ct" == "image/gif" ]]
  [[ "$(head -c 6 "$px_out")" == "GIF89a" ]]
  rm -f "$px_out"
  echo "✔ GET /q/${SMOKE_SLUG} (307) & GET /p/${SMOKE_SLUG}-px (GIF89a) -> OK"

  # 9e. Optional MaxMind GeoLite2 Country verification
  if [[ "${GEOIP_EXPECT_US:-0}" == "1" ]]; then
    geo_res=$(curl -sf -X POST -H "Content-Type: application/json" -H "X-Forwarded-For: 8.8.8.8" -A "$BROWSER_UA" \
      -d "{\"type\":\"event\",\"payload\":{\"website\":\"${SMOKE_SITE_ID}\",\"hostname\":\"smoke.example.com\",\"url\":\"/geo\"}}" \
      "${BASE}/api/send")
    GEO_SESSION_ID=$(printf '%s' "$geo_res" | jq -r '.sessionId')
    country=$(psql "$DATABASE_URL" -Atc "SELECT country FROM session WHERE session_id = '${GEO_SESSION_ID}';")
    [[ "$country" == "US" ]] || { echo "✖ Expected GeoIP country US for 8.8.8.8, got: '${country}'" >&2; exit 1; }
    echo "✔ MaxMind GeoLite2 City lookup 8.8.8.8 -> country=${country}"
  fi

  # Verify persisted rows and clean up
  rev_cnt=$(psql "$DATABASE_URL" -Atc "SELECT count(*) FROM revenue WHERE website_id = '${SMOKE_SITE_ID}';")
  rep_cnt=$(psql "$DATABASE_URL" -Atc "SELECT count(*) FROM session_replay WHERE website_id = '${SMOKE_SITE_ID}';")
  err_cnt=$(psql "$DATABASE_URL" -Atc "SELECT count(*) FROM error_event WHERE website_id = '${SMOKE_SITE_ID}';")
  [[ "$rev_cnt" -ge 1 && "$rep_cnt" -ge 1 && "$err_cnt" -ge 1 ]]

  psql "$DATABASE_URL" -v ON_ERROR_STOP=1 >/dev/null <<SQL
    DELETE FROM event_data WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM revenue WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM session_data WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM session_link WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM session_replay WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM heatmap_event WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM error_event WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM error_issue WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM error_rate_limit WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM website_event WHERE website_id IN ('${SMOKE_SITE_ID}', '${SMOKE_LINK_ID}', '${SMOKE_PIXEL_ID}');
    DELETE FROM session WHERE website_id IN ('${SMOKE_SITE_ID}', '${SMOKE_LINK_ID}', '${SMOKE_PIXEL_ID}');
    DELETE FROM website WHERE website_id = '${SMOKE_SITE_ID}';
    DELETE FROM link WHERE link_id = '${SMOKE_LINK_ID}';
    DELETE FROM pixel WHERE pixel_id = '${SMOKE_PIXEL_ID}';
SQL
  echo "✔ Verified DB telemetry rows & cleaned up smoke entities"
fi

# 10. Unported endpoint fallback
res=$(http_req GET "/api/unimplemented")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
if [[ "$code" != "501" ]] || ! printf '%s' "$body" | jq -e '.error.code == "not-implemented" and .error.status == 501' >/dev/null; then
  echo "✖ Expected 501 not-implemented from /api/unimplemented, got HTTP ${code}: ${body}" >&2
  exit 1
fi
echo "✔ GET /api/unimplemented -> 501"

echo "VENUS SMOKE OK"
