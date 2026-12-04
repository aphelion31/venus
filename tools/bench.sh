#!/usr/bin/env bash
# Benchmark Venus release binary against live PostgreSQL with realistic 30d demo data.
# Requires: postgres, oha, curl, psql, python3, cargo.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DURATION=${DURATION:-15s}
CONC=${CONC:-32}
OUT=$(mktemp -d)
DB_NAME="venus_bench_$$"
APP_SECRET="bench-secret-key-0123456789abcdefghijklmnopqrstuvwxyz"
PASS="Venus-rocks-2026"

trap 'kill $(jobs -p) 2>/dev/null || true; dropdb --if-exists "$DB_NAME" >/dev/null 2>&1 || true; rm -rf "$OUT"' EXIT

log() { echo "• $*" >&2; }

rss_mb() {
  ps -o rss= -p "$1" 2>/dev/null | awk '{printf "%.2f", $1/1024}'
}

measure_load() {
  local name=$1 method=$2 url=$3 hdr=${4:-} body=${5:-}
  local args=(-z "$DURATION" -c "$CONC" --no-tui --output-format json -m "$method")
  if [[ -n "$hdr" ]]; then
    args+=(-H "$hdr")
  fi
  if [[ -n "$body" ]]; then
    args+=(-H "Content-Type: application/json" -d "$body")
  fi
  oha "${args[@]}" "$url" > "$OUT/$name.json"
  python3 - "$OUT/$name.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
s, p = d["summary"], d["latencyPercentiles"]
ok = d.get("statusCodeDistribution", {})
print(f'{s["requestsPerSec"]:.0f}|{p["p50"]*1000:.2f}|{p["p99"]*1000:.2f}|{ok}')
PY
}

cd "$ROOT"
log "Building release binary..."
cargo build --release --locked -q

dropdb --if-exists "$DB_NAME"
createdb "$DB_NAME"
export DATABASE_URL="postgres://localhost/$DB_NAME"
export APP_SECRET="$APP_SECRET"

log "Migrating and seeding demo dataset..."
./target/release/venus migrate >/dev/null
./target/release/venus seed admin "$PASS" >/dev/null
./tools/seed-demo.sh >/dev/null
psql -qd "$DB_NAME" -c "ANALYZE;"

PORT=3910
BIND="127.0.0.1:${PORT}" WEB_URL="http://127.0.0.1:${PORT}" WEB_DIR="$ROOT/web/build/client" \
  RUST_LOG=warn ./target/release/venus >"$OUT/venus.log" 2>&1 &
VENUS_PID=$!

START_MS=$(python3 -c '
import time, urllib.request, sys
t0 = time.perf_counter()
while time.perf_counter() - t0 < 10:
    try:
        with urllib.request.urlopen("http://127.0.0.1:3910/ready", timeout=1) as r:
            if r.status == 200:
                print(f"{(time.perf_counter()-t0)*1000:.1f}")
                sys.exit(0)
    except Exception:
        time.sleep(0.01)
sys.exit(1)
')

IDLE_RSS=$(rss_mb "$VENUS_PID")
TOKEN=$(curl -sf -X POST -H "Content-Type: application/json" \
  -d "{\"username\":\"admin\",\"password\":\"${PASS}\"}" \
  "http://127.0.0.1:${PORT}/api/auth/login" | jq -r '.token')

NOW_MS=$(($(date +%s) * 1000))
START_WIN=$((NOW_MS - 30 * 86400 * 1000))
SITE_ID="11111111-1111-4111-8111-111111111101"
Q="startAt=${START_WIN}&endAt=${NOW_MS}&unit=day&timezone=UTC"
UA="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/131.0.0.0 Safari/537.36"

log "Running oha benchmarks (${DURATION}, c=${CONC})..."
IFS='|' read -r VERIFY_RPS VERIFY_P50 VERIFY_P99 VERIFY_CODES < <(
  measure_load verify POST "http://127.0.0.1:${PORT}/api/auth/verify" "Authorization: Bearer ${TOKEN}" ""
)
IFS='|' read -r SEND_RPS SEND_P50 SEND_P99 SEND_CODES < <(
  measure_load send POST "http://127.0.0.1:${PORT}/api/send" "User-Agent: ${UA}" \
  "{\"type\":\"event\",\"payload\":{\"website\":\"${SITE_ID}\",\"hostname\":\"venus.analytics\",\"url\":\"/pricing\"}}"
)
IFS='|' read -r STATS_RPS STATS_P50 STATS_P99 STATS_CODES < <(
  measure_load stats GET "http://127.0.0.1:${PORT}/api/websites/${SITE_ID}/stats?${Q}" "Authorization: Bearer ${TOKEN}" ""
)
IFS='|' read -r PV_RPS PV_P50 PV_P99 PV_CODES < <(
  measure_load pv GET "http://127.0.0.1:${PORT}/api/websites/${SITE_ID}/pageviews?${Q}&compare=prev" "Authorization: Bearer ${TOKEN}" ""
)
IFS='|' read -r MET_RPS MET_P50 MET_P99 MET_CODES < <(
  measure_load metrics GET "http://127.0.0.1:${PORT}/api/websites/${SITE_ID}/metrics?${Q}&type=path" "Authorization: Bearer ${TOKEN}" ""
)

PEAK_RSS=$(rss_mb "$VENUS_PID")
BIN_BYTES=$(wc -c < "$ROOT/target/release/venus" | tr -d ' ')
BIN_MIB=$(python3 -c "print(f'{${BIN_BYTES}/1048576:.2f}')")

kill "$VENUS_PID" 2>/dev/null || true
wait "$VENUS_PID" 2>/dev/null || true

cat <<EOF
VENUS_BENCH_RESULT:
- cold_start_ms: ${START_MS}
- idle_rss_mib: ${IDLE_RSS}
- peak_rss_mib: ${PEAK_RSS}
- bin_bytes: ${BIN_BYTES} (${BIN_MIB} MiB)
- verify: ${VERIFY_RPS} req/s | p50 ${VERIFY_P50} ms | p99 ${VERIFY_P99} ms | ${VERIFY_CODES}
- send: ${SEND_RPS} req/s | p50 ${SEND_P50} ms | p99 ${SEND_P99} ms | ${SEND_CODES}
- stats: ${STATS_RPS} req/s | p50 ${STATS_P50} ms | p99 ${STATS_P99} ms | ${STATS_CODES}
- pageviews: ${PV_RPS} req/s | p50 ${PV_P50} ms | p99 ${PV_P99} ms | ${PV_CODES}
- metrics: ${MET_RPS} req/s | p50 ${MET_P50} ms | p99 ${MET_P99} ms | ${MET_CODES}
EOF
