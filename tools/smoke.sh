#!/usr/bin/env bash
set -euo pipefail
set -E
trap 'echo "✖ smoke.sh failed at line ${LINENO}: ${BASH_COMMAND}" >&2' ERR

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

assert_status() {
  local method=$1 path=$2 auth_hdr=$3 expected=$4 data=${5:-}
  local res code body
  res=$(http_req "$method" "$path" "$auth_hdr" "$data")
  code=$(printf '%s\n' "$res" | sed -n '1p')
  body=$(printf '%s\n' "$res" | sed '1d')
  if [[ "$code" != "$expected" ]]; then
    echo "✖ ${method} ${path} expected HTTP ${expected}, got ${code}: ${body}" >&2
    return 1
  fi
  printf '%s' "$body"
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

  # Verify persisted rows
  rev_cnt=$(psql "$DATABASE_URL" -Atc "SELECT count(*) FROM revenue WHERE website_id = '${SMOKE_SITE_ID}';")
  rep_cnt=$(psql "$DATABASE_URL" -Atc "SELECT count(*) FROM session_replay WHERE website_id = '${SMOKE_SITE_ID}';")
  err_cnt=$(psql "$DATABASE_URL" -Atc "SELECT count(*) FROM error_event WHERE website_id = '${SMOKE_SITE_ID}';")
  [[ "$rev_cnt" -ge 1 && "$rep_cnt" -ge 1 && "$err_cnt" -ge 1 ]]

  # 9f. Wave 3 Core Analytics, Sessions, Events, Entities, Shares, Export
  NOW_MS=$(($(date +%s) * 1000))
  START_MS=$((NOW_MS - 3600000))
  END_MS=$((NOW_MS + 60000))
  QSTR="startAt=${START_MS}&endAt=${END_MS}&unit=hour&timezone=UTC"

  # Create website via API & share
  w3_site_res=$(http_req POST "/api/websites" "$ADMIN_TOKEN" "{\"name\":\"W3 Smoke\",\"domain\":\"w3.example.com\",\"shareId\":\"${SMOKE_SHARE:-w3share$(date +%s)}\"}")
  [[ "$(printf '%s' "$w3_site_res" | head -n1)" == "200" ]]
  W3_SITE_ID=$(printf '%s' "$w3_site_res" | tail -n +2 | jq -r '.id')
  W3_SHARE_SLUG=$(printf '%s' "$w3_site_res" | tail -n +2 | jq -r '.shareId')
  curl -sf -X POST -H "Content-Type: application/json" -A "$BROWSER_UA" \
    -d "{\"type\":\"event\",\"payload\":{\"website\":\"${W3_SITE_ID}\",\"hostname\":\"w3.example.com\",\"url\":\"https://w3.example.com/landing?utm_source=hn\",\"title\":\"Home\",\"screen\":\"1440x900\"}}" \
    "${BASE}/api/send" >/dev/null
  curl -sf -X POST -H "Content-Type: application/json" -A "$BROWSER_UA" \
    -d "{\"type\":\"event\",\"payload\":{\"website\":\"${W3_SITE_ID}\",\"hostname\":\"w3.example.com\",\"url\":\"/landing\",\"name\":\"signup\",\"data\":{\"tier\":\"pro\"}}}" \
    "${BASE}/api/send" >/dev/null

  stats_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/stats?${QSTR}" "$ADMIN_TOKEN" 200)
  printf '%s' "$stats_body" | jq -e '.pageviews >= 1 and .visitors >= 1 and .comparison != null' >/dev/null

  pv_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/pageviews?${QSTR}&compare=prev" "$ADMIN_TOKEN" 200)
  printf '%s' "$pv_body" | jq -e '.pageviews | length >= 1' >/dev/null

  for mtype in path browser channel; do
    m_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/metrics?${QSTR}&type=${mtype}" "$ADMIN_TOKEN" 200)
    printf '%s' "$m_body" | jq -e 'length >= 1' >/dev/null
  done

  assert_status GET "/api/websites/${SMOKE_SITE_ID}/metrics/expanded?${QSTR}&type=browser" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/breakdown?${QSTR}&fields=path,browser" "$ADMIN_TOKEN" 200 >/dev/null
  act_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/active" "$ADMIN_TOKEN" 200)
  printf '%s' "$act_body" | jq -e '.visitors >= 1' >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/daterange" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/values?${QSTR}&type=browser" "$ADMIN_TOKEN" 200 >/dev/null

  # Sessions & Events & EAV
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/sessions?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/sessions/stats?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/sessions/weekly?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/events?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/events/series?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/event-data/events?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/session-data/properties?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null

  # Export base64 ZIP signature check
  export_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/export?${QSTR}" "$ADMIN_TOKEN" 200)
  zip_b64=$(printf '%s' "$export_body" | jq -r '.zip')
  [[ -n "$zip_b64" && "$zip_b64" != "null" ]]
  zip_tmp=$(mktemp)
  printf '%s' "$zip_b64" | base64 -d > "$zip_tmp" 2>/dev/null || printf '%s' "$zip_b64" | base64 -D > "$zip_tmp"
  [[ "$(head -c 2 "$zip_tmp")" == "PK" ]]
  rm -f "$zip_tmp"

  # Annotations, Segments, Links, Pixels, Boards, Dashboard, Public Share token
  ann_body=$(assert_status POST "/api/websites/${W3_SITE_ID}/annotations" "$ADMIN_TOKEN" 200 '{"date":"2026-12-04T00:00:00Z","allDay":true,"note":"v1.0 launch"}')
  ANN_ID=$(printf '%s' "$ann_body" | jq -r '.id')
  [[ -n "$ANN_ID" && "$ANN_ID" != "null" ]]
  seg_body=$(assert_status POST "/api/websites/${W3_SITE_ID}/segments" "$ADMIN_TOKEN" 200 '{"type":"segment","name":"Pro browsers","parameters":{"browser":"eq.chrome"}}')
  SEG_ID=$(printf '%s' "$seg_body" | jq -r '.id')
  [[ -n "$SEG_ID" && "$SEG_ID" != "null" ]]

  lnk_body=$(assert_status POST "/api/links" "$ADMIN_TOKEN" 200 '{"name":"Promo","url":"https://venus.example.com"}')
  LNK_ID=$(printf '%s' "$lnk_body" | jq -r '.id')
  pxl_body=$(assert_status POST "/api/pixels" "$ADMIN_TOKEN" 200 '{"name":"Newsletter"}')
  PXL_ID=$(printf '%s' "$pxl_body" | jq -r '.id')
  brd_body=$(assert_status POST "/api/boards" "$ADMIN_TOKEN" 200 "{\"name\":\"Exec\",\"type\":\"mixed\",\"parameters\":{\"websiteId\":\"${W3_SITE_ID}\"}}")
  BRD_ID=$(printf '%s' "$brd_body" | jq -r '.id')
  assert_status POST "/api/dashboard" "$ADMIN_TOKEN" 200 '{"name":"My Dashboard","parameters":{"layout":[]}}' >/dev/null

  share_pub=$(curl -sf "${BASE}/api/share/${W3_SHARE_SLUG}")
  SHARE_TOKEN=$(printf '%s' "$share_pub" | jq -r '.token')
  [[ -n "$SHARE_TOKEN" && "$SHARE_TOKEN" != "null" ]]
  share_stats_code=$(curl -s -o /dev/null -w '%{http_code}' \
    -H "x-umami-share-token: ${SHARE_TOKEN}" \
    -H "x-umami-share-context: 1" \
    "${BASE}/api/websites/${W3_SITE_ID}/stats?${QSTR}")
  [[ "$share_stats_code" == "200" ]]
  echo "✔ Wave 3 analytics, sessions, events, export ZIP, annotations, segments, entities & share token -> 200"

  # 9g. Wave 4 Funnels, Goals, Retention, Attribution, Journeys, Revenue, UTM, Performance
  fnl_body=$(assert_status POST "/api/websites/${SMOKE_SITE_ID}/funnels" "$ADMIN_TOKEN" 200 '{"name":"Checkout Funnel","parameters":{"window":60,"steps":[{"type":"path","value":"/pricing"},{"type":"event","value":"checkout"}]}}')
  FNL_ID=$(printf '%s' "$fnl_body" | jq -r '.id')
  [[ -n "$FNL_ID" && "$FNL_ID" != "null" ]]
  fnl_stats=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/funnels/${FNL_ID}/stats?${QSTR}" "$ADMIN_TOKEN" 200)
  printf '%s' "$fnl_stats" | jq -e '.[0].visitors >= 1 and .[1].visitors >= 1' >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/funnels/${FNL_ID}/chart?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/funnels/${FNL_ID}/times?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/funnels/${FNL_ID}/breakdown?${QSTR}&field=browser" "$ADMIN_TOKEN" 200 >/dev/null

  gl_body=$(assert_status POST "/api/websites/${SMOKE_SITE_ID}/goals" "$ADMIN_TOKEN" 200 '{"name":"Checkout Goal","parameters":{"type":"event","value":"checkout"}}')
  GL_ID=$(printf '%s' "$gl_body" | jq -r '.id')
  gl_stats=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/goals/${GL_ID}/stats?${QSTR}" "$ADMIN_TOKEN" 200)
  printf '%s' "$gl_stats" | jq -e '.num >= 1 and .total >= 1' >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/goals/${GL_ID}/summary?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/goals/${GL_ID}/chart?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/goals/${GL_ID}/breakdown?${QSTR}&field=browser" "$ADMIN_TOKEN" 200 >/dev/null

  assert_status GET "/api/websites/${SMOKE_SITE_ID}/retention?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  attr_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/attribution?${QSTR}&model=first-click&type=event&step=checkout" "$ADMIN_TOKEN" 200)
  printf '%s' "$attr_body" | jq -e '.total.visitors >= 1' >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/journeys?${QSTR}&steps=3" "$ADMIN_TOKEN" 200 >/dev/null

  rev_stats=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/revenue/stats?${QSTR}&currency=USD" "$ADMIN_TOKEN" 200)
  printf '%s' "$rev_stats" | jq -e '.sum >= 49 and .count >= 1' >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/revenue/chart?${QSTR}&currency=USD" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/revenue/metrics?${QSTR}&currency=USD&type=channel" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/revenue/sessions?${QSTR}&currency=USD" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/utm/metrics?${QSTR}&type=utm_source" "$ADMIN_TOKEN" 200 >/dev/null

  perf_stats=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/performance/stats?${QSTR}&metric=lcp" "$ADMIN_TOKEN" 200)
  printf '%s' "$perf_stats" | jq -e '.count >= 1 and .lcp.p50 > 0' >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/performance/chart?${QSTR}&metric=lcp" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/performance/metrics?${QSTR}&metric=lcp&type=path" "$ADMIN_TOKEN" 200 >/dev/null

  assert_status DELETE "/api/websites/${SMOKE_SITE_ID}/funnels/${FNL_ID}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status DELETE "/api/websites/${SMOKE_SITE_ID}/goals/${GL_ID}" "$ADMIN_TOKEN" 200 >/dev/null
  echo "✔ Wave 4 funnels, goals, retention, attribution, journeys, revenue, utm, performance -> 200"

  # 9h. Wave 5 Replays, Recorder Config, Heatmaps, Errors, Realtime, Compat, MCP
  rec_pub_off=$(curl -sf "${BASE}/api/websites/${SMOKE_SITE_ID}/recorder")
  printf '%s' "$rec_pub_off" | jq -e '.enabled == false' >/dev/null
  assert_status POST "/api/websites/${SMOKE_SITE_ID}" "$ADMIN_TOKEN" 200 '{"replayConfig":{"replayEnabled":true,"heatmapEnabled":true,"sampleRate":1.0}}' >/dev/null
  rec_pub_on=$(curl -sf "${BASE}/api/websites/${SMOKE_SITE_ID}/recorder")
  printf '%s' "$rec_pub_on" | jq -e '.enabled == true and .replayEnabled == true and .heatmapEnabled == true' >/dev/null

  replays_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/replays?${QSTR}" "$ADMIN_TOKEN" 200)
  printf '%s' "$replays_body" | jq -e '.count >= 1' >/dev/null
  replay_detail=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/replays/${VISIT_ID}" "$ADMIN_TOKEN" 200)
  printf '%s' "$replay_detail" | jq -e '.events | length >= 1' >/dev/null
  saved_rp=$(assert_status POST "/api/websites/${SMOKE_SITE_ID}/replays/saved" "$ADMIN_TOKEN" 200 "{\"visitId\":\"${VISIT_ID}\",\"name\":\"Smoke Replay\"}")
  SAVED_RP_ID=$(printf '%s' "$saved_rp" | jq -r '.id')
  [[ "$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/replays/saved" "$ADMIN_TOKEN" 200 | jq '.count >= 1')" == "true" ]]
  assert_status DELETE "/api/websites/${SMOKE_SITE_ID}/replays/saved/${SAVED_RP_ID}" "$ADMIN_TOKEN" 200 >/dev/null

  hm_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/heatmaps?${QSTR}&mode=click" "$ADMIN_TOKEN" 200)
  printf '%s' "$hm_body" | jq -e '.mode == "click" and (.points | length >= 1)' >/dev/null

  errs_body=$(assert_status GET "/api/websites/${SMOKE_SITE_ID}/errors?${QSTR}" "$ADMIN_TOKEN" 200)
  printf '%s' "$errs_body" | jq -e '.count >= 1' >/dev/null
  ISSUE_ID=$(printf '%s' "$errs_body" | jq -r '.data[0].id')
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/errors/stats?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/errors/values?${QSTR}&type=urlPath" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status POST "/api/websites/${SMOKE_SITE_ID}/errors/${ISSUE_ID}" "$ADMIN_TOKEN" 200 '{"status":"resolved"}' >/dev/null
  assert_status GET "/api/websites/${SMOKE_SITE_ID}/errors/${ISSUE_ID}/events?${QSTR}" "$ADMIN_TOKEN" 200 >/dev/null

  rt_body=$(assert_status GET "/api/realtime/${SMOKE_SITE_ID}" "$ADMIN_TOKEN" 200)
  printf '%s' "$rt_body" | jq -e '.totals.views >= 1 and .totals.visitors >= 1' >/dev/null

  cmp_rep=$(assert_status POST "/compat/api/reports" "$ADMIN_TOKEN" 200 "{\"websiteId\":\"${SMOKE_SITE_ID}\",\"type\":\"insights\",\"name\":\"Compat Smoke\",\"parameters\":{}}")
  CMP_ID=$(printf '%s' "$cmp_rep" | jq -r '.id')
  assert_status GET "/compat/api/websites/${SMOKE_SITE_ID}/reports" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status DELETE "/compat/api/reports/${CMP_ID}" "$ADMIN_TOKEN" 200 >/dev/null

  if [[ "${MCP_ENABLED:-0}" == "1" ]]; then
    mcp_init=$(assert_status POST "/mcp" "$ADMIN_TOKEN" 200 '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}')
    printf '%s' "$mcp_init" | jq -e '.result.serverInfo.name == "venus"' >/dev/null
    mcp_call=$(assert_status POST "/mcp" "$ADMIN_TOKEN" 200 "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"get_website_stats\",\"arguments\":{\"websiteId\":\"${SMOKE_SITE_ID}\"}}}")
    printf '%s' "$mcp_call" | jq -e '.result.content[0].text != null' >/dev/null
  fi
  echo "✔ Wave 5 recorder, replays, heatmaps, errors, realtime, compat & mcp -> 200"

  # Cleanup created Wave 3 API entities + Wave 2 seeded entities
  assert_status DELETE "/api/websites/${W3_SITE_ID}/annotations/${ANN_ID}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status DELETE "/api/websites/${W3_SITE_ID}/segments/${SEG_ID}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status POST "/api/websites/${W3_SITE_ID}/reset" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status DELETE "/api/websites/${W3_SITE_ID}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status DELETE "/api/links/${LNK_ID}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status DELETE "/api/pixels/${PXL_ID}" "$ADMIN_TOKEN" 200 >/dev/null
  assert_status DELETE "/api/boards/${BRD_ID}" "$ADMIN_TOKEN" 200 >/dev/null

  psql "$DATABASE_URL" -v ON_ERROR_STOP=1 >/dev/null <<SQL
    DELETE FROM event_data WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM revenue WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM session_data WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM session_link WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM session_replay WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM heatmap_event WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM error_event WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM error_issue WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM error_rate_limit WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM website_event WHERE website_id IN ('${SMOKE_SITE_ID}', '${SMOKE_LINK_ID}', '${SMOKE_PIXEL_ID}', '${W3_SITE_ID}');
    DELETE FROM session WHERE website_id IN ('${SMOKE_SITE_ID}', '${SMOKE_LINK_ID}', '${SMOKE_PIXEL_ID}', '${W3_SITE_ID}');
    DELETE FROM website WHERE website_id IN ('${SMOKE_SITE_ID}', '${W3_SITE_ID}');
    DELETE FROM link WHERE link_id IN ('${SMOKE_LINK_ID}', '${LNK_ID}');
    DELETE FROM pixel WHERE pixel_id IN ('${SMOKE_PIXEL_ID}', '${PXL_ID}');
SQL
  echo "✔ Verified DB telemetry rows & cleaned up smoke entities"
fi

# 10. Static SPA serving check (when built client assets exist or SPA_CHECK=1)
if [[ -f web/build/client/index.html || "${SPA_CHECK:-0}" == "1" ]]; then
  spa_ct=$(curl -sf -o /dev/null -w '%{content_type}' "${BASE}/")
  [[ "$spa_ct" == text/html* ]]
  dash_ct=$(curl -sf -o /dev/null -w '%{content_type}' "${BASE}/dashboard")
  [[ "$dash_ct" == text/html* ]]
  mark_ct=$(curl -sf -o /dev/null -w '%{content_type}' "${BASE}/venus-mark.svg")
  [[ "$mark_ct" == image/svg+xml* ]]
  echo "✔ Static SPA & brand asset serving -> 200"
fi

# 11. Unported endpoint fallback
res=$(http_req GET "/api/unimplemented")
code=$(printf '%s' "$res" | head -n1)
body=$(printf '%s' "$res" | tail -n +2)
if [[ "$code" != "501" ]] || ! printf '%s' "$body" | jq -e '.error.code == "not-implemented" and .error.status == 501' >/dev/null; then
  echo "✖ Expected 501 not-implemented from /api/unimplemented, got HTTP ${code}: ${body}" >&2
  exit 1
fi
echo "✔ GET /api/unimplemented -> 501"

echo "VENUS SMOKE OK"
