<div align="center">

<img src="assets/brand/venus-mark.svg" alt="Venus" width="128">

# Venus

<p>
  <strong>Umami, rewritten in Rust.</strong><br>
  Full Umami 3.5.1 PostgreSQL analytics parity in one ~8 MB Axum binary. Zero Node.js, zero Redis, zero ClickHouse, zero Kafka.
</p>

[![Last Commit](https://img.shields.io/github/last-commit/aphelion31/venus/develop?style=flat-square&logo=github)](https://github.com/aphelion31/venus/commits/develop)
[![GitHub Stars](https://img.shields.io/github/stars/aphelion31/venus?style=flat-square&logo=github)](https://github.com/aphelion31/venus/stargazers)
[![GitHub Release](https://img.shields.io/github/v/release/aphelion31/venus?style=flat-square&logo=github)](https://github.com/aphelion31/venus/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/aphelion31/venus/ci.yml?branch=develop&style=flat-square&logo=githubactions&logoColor=white)](https://github.com/aphelion31/venus/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-C89228?style=flat-square)](LICENSE)

</div>

<div align="center">

  <a href="https://github.com/aphelion31/venus/releases/download/readme-assets/venus-demo.mp4">
    <img src="https://github.com/aphelion31/venus/releases/download/readme-assets/venus-demo.webp" alt="Venus showcase demonstration" width="900">
  </a>

  <p><em>Venus 12-second overview (click for 1080p MP4)</em></p>

</div>

> **Note:** Venus is a Rust rewrite of [Umami](https://github.com/umami-software/umami) (`v3.5.1` @ `71b7be542`),
> the privacy-focused web and product analytics platform. Umami's Next.js + Prisma + Node.js runtime is replaced
> by a single compiled Rust server (`axum` + `sqlx`) and a static React Router v8 + Tailwind CSS v4 SPA themed
> around Venus's Copperplate Antique Gold (`#C89228`) emblem, built with **Bun `1.4.4`** and served directly by
> the same binary. Venus preserves Umami's PostgreSQL schema, `/script.js` and `/recorder.js` drop-in trackers,
> password hashes (Argon2id default with transparent legacy `$2a$`/`$2b$`/`$2y$` bcrypt upgrade), AES-256-GCM +
> HS256 JWT tokens, and API shapes so existing Umami databases work out of the box. Umami is © Umami Software,
> Inc., MIT licensed (see [`LICENSE-UMAMI`](LICENSE-UMAMI)). Venus is not affiliated with Umami Software, Inc.

<div align="center">

## Quick Start

</div>

Run the hardened containerized stack (`postgres` + non-root `axum` + `nginx` reverse proxy):

```bash
cp .env.example .env
# Set POSTGRES_PASSWORD, APP_SECRET (`openssl rand -hex 32`), and WEB_URL in .env
docker compose up -d --build
docker compose exec axum venus seed admin 'Change-me-2026'
```

Or build and run natively without Docker:

```bash
# 1. Database (plain PostgreSQL, no extensions needed). Migrations run on startup.
createdb venus

# 2. Frontend: build the static React Router SPA into web/build/client
scripts/build-web.sh

# 3. Seed first admin user (default login: admin)
DATABASE_URL=postgres://localhost/venus APP_SECRET=$(openssl rand -hex 32) cargo run --release -- seed admin 'Change-me-2026'

# 4. Serve API + static SPA on http://localhost:3000
DATABASE_URL=postgres://localhost/venus APP_SECRET=$(openssl rand -hex 32) cargo run --release
```

| Path | Purpose |
| --- | --- |
| `/` | Venus web app (Copperplate Antique Gold Light & Obsidian Dark themes) |
| `/script.js`, `/recorder.js` | Drop-in browser telemetry & rrweb session/heatmap recorders |
| `/q/:slug`, `/p/:slug` | Trackable short-link redirects and 1×1 GIF pixels |
| `/api/*` | Umami v3.5.1 REST API (`Authorization: Bearer` or `umami_*` API key) |
| `/mcp` | Stateless JSON-RPC 2.0 Model Context Protocol server (`MCP_ENABLED=1`) |

| Env | Default | Purpose |
| --- | --- | --- |
| `DATABASE_URL` | `postgres://localhost/venus` | PostgreSQL connection string |
| `BIND` | `0.0.0.0:3000` | Listen address |
| `APP_SECRET` | **required** | Derives JWT & encrypted token keys (keep stable in production) |
| `WEB_URL` | `http://localhost:3000` | Public origin for short links & share URLs |
| `WEB_DIR` | `web/build/client` | Built static frontend directory |
| `GEOLITE_DB_PATH` | `geo/GeoLite2-City.mmdb` | Optional MaxMind GeoLite2 City `.mmdb` lookup database |
| `MCP_ENABLED` | `0` | Set `1` to enable `/mcp` JSON-RPC 2.0 AI analytics tools |

**Existing Umami v3 database:** point `DATABASE_URL` at a copy first and set `APP_SECRET` to Umami's `APP_SECRET`.
Venus records `0001_schema` as applied automatically and runs only non-destructive compatibility additions
(`0002_venus_compat`: widening `"user".password` to `VARCHAR(255)` for Argon2id). Existing bcrypt passwords,
API keys (`umami_*`), shares, and encrypted tokens remain valid seamlessly.

<div align="center">

## Benchmarks

</div>

<!-- BENCHMARK:START -->
Measured with [`tools/bench.sh`](tools/bench.sh) on 2026-12-04: Apple M3 (8 cores, 8 GB), macOS 27.0.1,
PostgreSQL 18.6 (Homebrew). Seeded with realistic 30-day multi-site traffic (3 websites, 1,200+ sessions,
~3,500 events, CWV telemetry, funnels, goals, revenue, errors). Load:
[oha](https://github.com/hatoo/oha), 15 s, 32 concurrent connections against the `venus` release binary.

| Metric | Venus (Rust single binary) | Notes |
| --- | --- | --- |
| Backend processes | `1` | Zero Node.js, Redis, ClickHouse, or Kafka |
| Cold startup to `/ready` | `23.7 ms` | Embedded SQL migration check + Axum listener |
| Memory at idle (RSS) | `9.84 MiB` | Single native process |
| Memory after load (RSS) | `14.16 MiB` | Sampled immediately after 5×15 s `oha` flood |
| Release binary size | `7.96 MiB` (`8,347,520` bytes) | Stripped LTO binary (`target/release/venus`) |
| `POST /api/send` (pageview ingest) | `10,891 req/s`, p50 `2.61 ms`, p99 `11.78 ms` | `163,358` HTTP `200` responses in 15 s |
| `POST /api/auth/verify` | `1,472 req/s`, p50 `21.77 ms`, p99 `30.49 ms` | Encrypted AES-256-GCM + HS256 JWT verification |
| `GET /api/websites/{id}/stats` | `1,068 req/s`, p50 `28.05 ms`, p99 `63.33 ms` | Current + prior comparison period KPIs |
| `GET /api/websites/{id}/metrics?type=path` | `1,136 req/s`, p50 `26.01 ms`, p99 `63.30 ms` | Path breakdown ordered by unique visitors |
| `GET /api/websites/{id}/pageviews?compare=prev` | `683 req/s`, p50 `45.30 ms`, p99 `80.67 ms` | Time-series pageviews + sessions comparison |

Every request in all five benchmark runs answered HTTP `200` with zero errors. Re-run `./tools/bench.sh` to measure on your hardware.
<!-- BENCHMARK:END -->

### Size & Footprint Comparison (Original Umami vs Venus Rewrite)

Measured directly against `../umami` (`v3.5.1` @ `71b7be542`) and `venus` macOS arm64 release build:

| Metric | Original Umami (`../umami`) | Venus Rewrite (`venus`) | Difference |
| --- | --- | --- | --- |
| **Source LOC (`src/`)** | `62,417` (`.ts`/`.tsx` full-stack Next.js app) | `15,157` (`20` Rust `.rs` backend modules) + compact static SPA | **−75.7% backend/app LOC** (`4.12×` smaller) |
| **Backend source size** | `4.05 MiB` (`umami/src/`) | `0.49 MiB` (`venus/src/`, plus `0.26 MiB` SQL migrations) | **−87.9% source size** |
| **Backend runtime footprint** | Node.js runtime + `node_modules` + `.next` build cache | `7.96 MiB` (`8,347,520` bytes) single release binary | **Single ~8 MiB executable** |
| **Frontend bundle** | Next.js SSR App Router server + client chunks | `1.4 MiB` static React Router v8 + Tailwind v4 SPA (**Bun `1.4.4`**) | Self-contained static assets |
| **Runtime processes** | Node.js server (+ optional Redis, ClickHouse, Kafka) | `2` (`venus` binary + PostgreSQL) | Single app process |
| **Cold startup to `/ready`** | Seconds (Node.js + Prisma Client + Next.js boot) | `23.7 ms` | Instant readiness |
| **Memory RSS** | Hundreds of MiB | `9.84 MiB` idle (`14.16 MiB` peak under load) | Fits in `<15 MiB` |

<div align="center">

## Screenshots

<table>
  <tr>
    <td align="center"><a href="docs/screenshots/login.png"><img src="docs/screenshots/login.png" alt="Venus Sign In" width="440" /></a><br>Sign In (Copperplate Gold on Ivory)</td>
    <td align="center"><a href="docs/screenshots/overview-light.png"><img src="docs/screenshots/overview-light.png" alt="Venus Website Overview Light" width="440" /></a><br>Website Overview (Light)</td>
  </tr>
  <tr>
    <td align="center"><a href="docs/screenshots/overview-dark.png"><img src="docs/screenshots/overview-dark.png" alt="Venus Website Overview Dark" width="440" /></a><br>Website Overview (Obsidian Dark)</td>
    <td align="center"><a href="docs/screenshots/realtime.png"><img src="docs/screenshots/realtime.png" alt="Venus Realtime Monitoring" width="440" /></a><br>Realtime 30-Minute Pulse</td>
  </tr>
  <tr>
    <td align="center"><a href="docs/screenshots/product-analytics.png"><img src="docs/screenshots/product-analytics.png" alt="Venus Core Web Vitals" width="440" /></a><br>Core Web Vitals Performance</td>
    <td align="center"><a href="docs/screenshots/admin.png"><img src="docs/screenshots/admin.png" alt="Venus Instance Admin" width="440" /></a><br>Instance Admin (<code>/admin</code>)</td>
  </tr>
</table>

</div>

## Why & Scope

Self-hosted Umami pulls in a full Node.js/Next.js SSR runtime, Prisma engines, and optional ClickHouse,
Kafka, and Redis infrastructure. Venus runs as a single ~8 MiB binary with plain PostgreSQL as its only dependency.

Ported: full Umami v3.5.1 PostgreSQL parity — Argon2id + legacy bcrypt authentication, encrypted AES-256-GCM
bearer tokens, TOTP 2FA & backup codes, `umami_*` API keys, users/teams/RBAC/admin, `/api/send` & `/api/batch`
ingestion, MaxMind GeoLite2 City & ASN lookup, bot & CIDR/ASN blocklists, drop-in `/script.js` & `/recorder.js`,
`/q/:slug` short links, `/p/:slug` tracking pixels, website KPIs/charts/metrics/breakdown, weekly heatmaps,
Deflate ZIP CSV exports (with formula-injection protection), EAV & pivots, annotations, segments, cohorts,
boards, public share tokens, conversion funnels, goals, retention cohorts, attribution, user journeys, revenue,
UTM analytics, Core Web Vitals percentiles, rrweb session replays (including chunk fragment reassembly), click &
scroll heatmaps, error issue fingerprinting & stacktraces, 30-minute realtime monitoring, legacy `/compat/api/*`,
and the `/mcp` JSON-RPC 2.0 server.

Intentionally out of scope (`ADR-002`): ClickHouse, Kafka, Redis, `CLOUD_MODE`, `/telemetry.js` phone-home, and
Next.js SSR runtime. Unported `/api/*` paths return JSON `501 not-implemented`.

## Layout

```text
src/          Rust backend (axum + sqlx), modularized across auth, ingest, analytics & product intelligence
web/          Venus static React Router v8 + Tailwind v4 SPA built with Bun 1.4.4 (`bun.lock`)
migrations/   Umami v3.5.1 PostgreSQL schema (`0001_schema.sql`) + Venus Argon2id compat (`0002_venus_compat.sql`)
assets/       Copperplate Venus logo SVGs/ICO & minified drop-in tracker/recorder scripts
docker/       Multi-stage production builds (`axum/Dockerfile`, `nginx/{Dockerfile,nginx.conf}`)
rust/         Whole-app architecture decisions (`DECISIONS.md`), port map (`MAP.md`), glossary, handoff & parity summary
tools/        End-to-end API/SPA smoke test (`smoke.sh`), parity check (`parity.sh`), demo seeder, and `oha` benchmark
scripts/      Git hooks, `VNS-NNN` branch helper, and Bun frontend build script
docs/         Process docs, star chart (`docs/images/star-history.svg`), and Retina UI screenshots (`docs/screenshots/`)
```

## Contributing

Read [`AGENTS.md`](AGENTS.md) and [`docs/`](docs/ARCHITECTURE.md) first. Short version:

- `develop` is the default branch; `master` holds released code.
- Work branches are `VNS-<number>/<type>-<description>`, cut from `develop`, for example
  `VNS-003/feat-ingest-and-geoip` or `VNS-007/feat-web-spa-and-parity`. Create one with
  `scripts/new-branch.sh feat-<description>`.
- **Retain merged `VNS-*` branches** on `origin` (always merge PRs without `--delete-branch`, matching `saturn`, `pulsar`, and `orbit`).
- Commits and PR titles are Conventional Commits in English (`feat(analytics): add website stats endpoint`), `<=72` chars, lowercase, no trailing period, and **zero AI co-author lines**.
- Install the hooks once: `git config core.hooksPath .githooks`.

How to commit on a feature branch:

```bash
git switch develop && git pull origin develop
scripts/new-branch.sh feat-custom-report            # -> VNS-<next>/feat-custom-report
# ... edit ...
git add src/analytics.rs tools/smoke.sh             # stage files explicitly, never `git add -A`
git commit -m "feat(analytics): add custom funnel breakdown filter"
git push -u origin VNS-008/feat-custom-report       # open PR into develop, squash merge (retain branch)
```

Details: [commit](docs/github/01.GIT-COMMIT.md), [branch](docs/github/02.GIT-BRANCH.md),
[pull request and release](docs/github/03.GIT-PR-FLOW.md).

## Tests

```bash
cargo test --locked                                         # unit tests (crypto, TOTP, GeoIP/detect, filters, funnels, rrweb)
MCP_ENABLED=1 SPA_CHECK=1 tools/smoke.sh                    # live Postgres + GeoIP + MCP + SPA smoke suite
./tools/parity.sh                                           # full Wave 0-6 verification gate
./scripts/build-web.sh                                      # frontend typecheck & static SPA build
./tools/bench.sh                                            # live oha performance benchmark
```

<div align="center">

## Star History

<a href="https://github.com/aphelion31/venus/stargazers">
  <img src="docs/images/star-history.svg" alt="Venus GitHub star history" width="760">
</a>

</div>

## License

MIT (see [`LICENSE`](LICENSE)). Venus is derived from Umami (MIT, © Umami Software, Inc. — see [`LICENSE-UMAMI`](LICENSE-UMAMI)), retaining its PostgreSQL schema, tracker scripts, and API compatibility.
