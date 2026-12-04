#!/usr/bin/env bash
# Whole-app parity verification for Venus vs Umami v3.5.1 PostgreSQL contract (Wave 0-6).
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

echo "==> Checking Rust formatting, lints, crypto & route unit tests..."
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test --locked

echo "==> Checking React Router + Tailwind v4 SPA build..."
./scripts/build-web.sh

echo "==> Running end-to-end API + GeoIP + MCP + SPA smoke test..."
MCP_ENABLED=1 SPA_CHECK=1 tools/smoke.sh

echo "✔ VENUS PARITY VERIFIED (Waves 0-6, 140+ routes + SPA + GeoIP + Crypto)"
