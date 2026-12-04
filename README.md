<div align="center">

<img src="assets/brand/venus-mark.svg" alt="Venus" width="128">

# Venus

<p>
  <strong>Umami, rewritten in Rust.</strong><br>
  Single-binary web &amp; product analytics in Axum + SQLx. Zero Node, zero Next.js, zero ClickHouse, zero Redis.
</p>

[![Last Commit](https://img.shields.io/github/last-commit/aphelion31/venus/develop?style=flat-square&logo=github)](https://github.com/aphelion31/venus/commits/develop)
[![GitHub Stars](https://img.shields.io/github/stars/aphelion31/venus?style=flat-square&logo=github)](https://github.com/aphelion31/venus/stargazers)
[![GitHub Release](https://img.shields.io/github/v/release/aphelion31/venus?style=flat-square&logo=github)](https://github.com/aphelion31/venus/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/aphelion31/venus/ci.yml?branch=develop&style=flat-square&logo=githubactions&logoColor=white)](https://github.com/aphelion31/venus/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-C89228?style=flat-square)](LICENSE)

</div>

> **Note:** Venus is a pure-Rust rewrite of [Umami](https://github.com/umami-software/umami) (`v3.5.1` @ `71b7be542`, MIT © Umami Software, Inc., see [`LICENSE-UMAMI`](LICENSE-UMAMI); Venus is not affiliated with Umami Software, Inc.). Umami's Next.js + Prisma + Node + ClickHouse/Kafka/Redis stack is replaced by one compiled Rust binary (`axum` + `sqlx`) with PostgreSQL as the only external dependency, while preserving Umami's PostgreSQL schema, AES-256-GCM/JWT token formats, Argon2id + transparent legacy `bcrypt` authentication, and drop-in `/script.js` &amp; `/recorder.js` compatibility.

<div align="center">

## Quick Start

</div>

Run the containerized stack (`postgres` + hardened `axum` + non-root `nginx` reverse proxy):

```bash
cp .env.example .env
# Edit .env with strong POSTGRES_PASSWORD, APP_SECRET, and WEB_URL
docker compose up -d --build
docker compose exec axum venus seed admin 'Change-me-2026'
```

Or build and run natively without Docker:

```bash
# 1. Database (plain PostgreSQL). Migrations run automatically on startup, or explicitly:
createdb venus
export APP_SECRET=$(openssl rand -hex 32)
DATABASE_URL=postgres://localhost/venus cargo run --release -- migrate

# 2. Seed or reset admin user (or log in with default admin / umami and change password)
DATABASE_URL=postgres://localhost/venus cargo run --release -- seed admin 'Change-me-2026'

# 3. Serve
DATABASE_URL=postgres://localhost/venus cargo run --release    # http://localhost:3000
```

| Path | Endpoint |
| --- | --- |
| `/health` | Process liveness probe (`{"ok":true}`) |
| `/ready` | PostgreSQL readiness probe (`SELECT 1`) |
| `/api/heartbeat` | Umami compatibility heartbeat (`{"ok":true}`) |
| `/api/*` | Umami API (Waves 1–5; unported paths answer `501`) |
| `/` | Static React Router v8 dashboard SPA (Wave 6) |

| Env | Default | Purpose |
| --- | --- | --- |
| `DATABASE_URL` | `postgres://localhost/venus` | PostgreSQL connection string |
| `APP_SECRET` | **required** | Signs/encrypts tokens &amp; deterministic UUIDv5 (`openssl rand -hex 32`) |
| `BIND` | `0.0.0.0:3000` | HTTP listen address |
| `WEB_URL` | `http://localhost:3000` | Public origin URL |
| `DB_POOL` | `20` | Max PostgreSQL connections |
| `RUST_LOG` | `info,tower_http=warn` | Tracing log filter |

An existing Umami v3 PostgreSQL database works out of the box: point `DATABASE_URL` at a copy, keep the same `APP_SECRET`, and run `venus migrate`. Venus detects `"user"` and `website_event`, skips schema creation, widens `"user".password` to `VARCHAR(255)` for Argon2id, and continues verifying existing `bcrypt` hashes transparently on login.

<div align="center">

## Benchmarks &amp; Footprint

</div>

Wave 0 baseline measured directly against `../umami` (`v3.5.1` @ `71b7be542`) and `venus` macOS `arm64` `--release` build (HTTP throughput, RSS, and UI screenshots will be populated across Waves 1–6):

| Metric | Original Umami (`../umami`) | Venus (`venus`, Wave 0) | Notes |
| --- | --- | --- | --- |
| **Source footprint** | `731` files · `144,727` LOC (Next.js / TS / Prisma) | `3` `.rs` files · `745` LOC (+ SQL migrations) | Skeleton + crypto parity + migrations |
| **Runtime binary** | Node.js + Next.js standalone + Prisma engine | `2.92 MiB` (`3,061,824` bytes) release binary | Zero Node runtime in production |
| **External dependencies** | PostgreSQL + optional Redis / ClickHouse / Kafka | PostgreSQL only | In-memory cache &amp; rate limiting |

## Why &amp; Scope

Self-hosted Umami pulls Next.js, Node.js, Prisma, and for larger setups Redis, ClickHouse, and Kafka. Venus compiles to one static-friendly Rust binary backed solely by PostgreSQL.

Whole-app port progress is tracked in [`rust/MAP.md`](rust/MAP.md) and [`rust/DECISIONS.md`](rust/DECISIONS.md):

| Wave | Scope | Status |
| --- | --- | --- |
| **Wave 0** | Repo tooling, docs, Umami PostgreSQL migrations, crypto parity, Axum skeleton | `done` |
| **Wave 1** | Auth, Users, Teams, 2FA (TOTP + backup codes), API Keys, Admin (`VNS-002`) | `open` |
| **Wave 2** | Event ingestion (`/api/send`, `/api/batch`), `/q/:slug`, `/p/:slug`, GeoIP &amp; `/script.js` | `open` |
| **Wave 3** | Websites, Stats, Pageviews, Metrics, Breakdown, Sessions, Events, Pivots, Boards, Shares, Export | `open` |
| **Wave 4** | Funnels, Goals, Retention, Attribution, Journeys, Revenue, UTM, Performance (CWV) | `open` |
| **Wave 5** | Session Replays, Heatmaps, Error Tracking, MCP (`/mcp`), Legacy `/compat/api/*` | `open` |
| **Wave 6** | React Router v8 + Tailwind v4 SPA (`web/`), `app record` / `app replay` parity, screenshots, benchmarks | `open` |

Intentionally out of scope: `CLOUD_MODE`, telemetry phone-home (`/telemetry.js`), ClickHouse, Kafka, and Redis.

## Layout

```text
src/          Rust backend (axum + sqlx)
migrations/   Umami v3.5.1 PostgreSQL schema (`0001_schema.sql`) + Venus compat (`0002_venus_compat.sql`)
rust/         rust-anything whole-app tracking (`MAP.md`, `DECISIONS.md`, `GLOSSARY.md`, `HANDOFF.md`, `research/`)
docker/       Container builds and reverse proxy config (`axum/Dockerfile`, `nginx/{Dockerfile,nginx.conf}`)
tools/        API smoke test (`smoke.sh`)
scripts/      Git hook checks, branch helper (`new-branch.sh`), frontend build (`build-web.sh`)
assets/       Venus brand SVGs (`assets/brand/venus-mark*.svg`)
docs/         Architecture, compatibility, deployment, Git/PR guides, and star chart
```

## Contributing

Read [`AGENTS.md`](AGENTS.md) and [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) first. Short version:

- `develop` is the default branch; `master` holds released code.
- Work branches are `VNS-<number>/<type>-<description>`, cut from `develop`, for example `VNS-001/chore-repo-bootstrap` or `VNS-002/feat-auth-and-users`. Create one with `scripts/new-branch.sh feat-<description>`.
- Commits and PR titles are Conventional Commits in English (`feat(auth): add login and 2fa endpoints`). No AI co-author lines.
- Install the hooks once: `git config core.hooksPath .githooks`.

How to commit on a feature branch:

```bash
git switch develop && git pull origin develop
scripts/new-branch.sh feat-auth-and-users        # -> VNS-<next>/feat-auth-and-users
# ... edit ...
git add src/auth.rs tools/smoke.sh               # stage files explicitly, never `git add -A`
git commit -m "feat(auth): add login and session verification"
git push -u origin VNS-002/feat-auth-and-users   # then open a PR into develop, squash merge
```

Details: [commit](docs/github/01.GIT-COMMIT.md), [branch](docs/github/02.GIT-BRANCH.md), [pull request and release](docs/github/03.GIT-PR-FLOW.md).

## Tests

```bash
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test --locked
BASE=http://127.0.0.1:3000 tools/smoke.sh
scripts/build-web.sh
```

<div align="center">

## Star History

<a href="https://github.com/aphelion31/venus/stargazers">
  <img src="docs/images/star-history.svg" alt="Venus GitHub star history" width="760">
</a>

</div>

## License

MIT (see [`LICENSE`](LICENSE)). Venus is derived from Umami (MIT, © Umami Software, Inc., see [`LICENSE-UMAMI`](LICENSE-UMAMI)): it preserves Umami's PostgreSQL schema, token formats, and API contracts.
