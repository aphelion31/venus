# Architecture Decisions (`umami` -> `venus`)

## ADR-001: Standalone pure-Rust Axum + sqlx app keeping `../umami` read-only
Status: accepted (2026-12-04)
Context: Upstream Umami (`v3.5.1` @ `71b7be542`) is a Next.js 16 + Prisma 7 + Node.js application with 147 API routes, `/q/:slug`, `/p/:slug`, `/mcp`, `/script.js`, and `/recorder.js`.
Decision: Build `venus` as a standalone pure-Rust `axum` + `sqlx` binary in `/Users/beyondb/Halim/Projects/CEG/prjtss/venus`, keeping `../umami` strictly read-only as the behavioral reference. Track whole-app progress in `rust/` (`MAP.md`, `DECISIONS.md`, `GLOSSARY.md`, `HANDOFF.md`, `research/`, `app-cases/`) and verify HTTP parity with `rust-anything app record` (against Umami) and `rust-anything app replay` (against Venus).
Consequences: Zero Node.js or Next.js runtime dependencies in production; all behavioral parity is verified over real HTTP.

## ADR-002: PostgreSQL-only single binary; ClickHouse, Kafka, Redis, and Cloud telemetry out of scope
Status: accepted (2026-12-04)
Context: Umami optionally connects to ClickHouse, Kafka, Redis, and Umami Cloud (`CLOUD_MODE`, `/api/scripts/telemetry`). Maintaining dual query engines and external brokers defeats the single-binary goal.
Decision: Support PostgreSQL exclusively via `sqlx`. Replace Redis session/entity caching and rate limiting with in-process Rust structures (`dashmap` / `tokio`). Omit `CLOUD_MODE` and telemetry phone-home (`/telemetry.js` / `/api/scripts/telemetry`) intentionally.
Consequences: PostgreSQL is the sole external dependency; multi-node shared session revocation can later use Postgres or an optional store without altering client contracts.

## ADR-003: Static React Router v8 + Tailwind v4 + Bun SPA replacing Next.js UI
Status: accepted (2026-12-04)
Context: Umami's 86 UI `keep` units live in Next.js App Router (`src/app/(main)/*`, `src/app/login/*`, `src/app/share/*`), which requires Node.js SSR.
Decision: Build a static React Router v8 + Vite + Tailwind CSS v4 + Bun (`1.4.4`) SPA under `web/` (matching `pulsar`, `orbit`, and `nova`) served directly by the `venus` binary in Wave 6, while keeping `/script.js` and `/recorder.js` drop-in compatible for tracked sites.
Consequences: Zero Node runtime in production; single binary + static assets on one port.

## ADR-004: Full PostgreSQL v3.5.1 API parity across Waves 0-6
Status: accepted (2026-12-04)
Context: Umami v3.5.1 includes auth, 2FA, API keys, teams, websites, ingestion, core analytics, funnels, goals, retention, attribution, journeys, revenue, UTM, performance (CWV), session replays, heatmaps, error tracking, MCP, and legacy report compat routes.
Decision: Port all PostgreSQL-backed routes across Waves 0-6:
- Wave 0: Repo bootstrap, docs, hooks, CI, PostgreSQL migrations, crypto parity, Axum skeleton (`/health`, `/ready`, `/api/heartbeat`).
- Wave 1 (`VNS-002`): Auth, 2FA (TOTP + backup codes), API keys, Users, Teams, Admin.
- Wave 2 (`VNS-003`): Collection (`/api/send`, `/api/batch`, `/api/record`), `/q/:slug`, `/p/:slug`, GeoIP (`maxminddb`), UA/bot detection, `/script.js`, `/recorder.js`.
- Wave 3 (`VNS-004`): Websites, Stats, Pageviews, Metrics, Breakdown, Sessions, Events, Pivots, Annotations, Segments, Reports, Boards, Links, Pixels, Shares, Export.
- Wave 4 (`VNS-005`): Funnels, Goals, Retention, Attribution, Journeys, Revenue, UTM, Performance (CWV).
- Wave 5 (`VNS-006`): Session Replays, Heatmaps, Error Tracking, MCP (`/mcp`), Legacy `/compat/api/*`.
- Wave 6 (`VNS-007`): React Router v8 SPA (`web/`), `rust-anything app record` / `app replay` HTTP parity suite, Retina screenshots, benchmarks, and `v0.1.0` release.
Consequences: Incremental, testable delivery per wave with clean PR checkpoints.

## ADR-005: Auth, crypto compatibility, and equivalence bar
Status: accepted (2026-12-04)
Context: Existing Umami databases store 60-char `$2b$10$...` bcrypt hashes (including `SYSTEM_USER_PASSWORD_HASH`), encrypted JWT bearer tokens (`64`-byte salt, `16`-byte IV, PBKDF2-SHA512 10k, AES-256-GCM), `sha512` API key hashes (`umami_*`), and deterministic UUIDv5 session IDs (`NAMESPACE_DNS`).
Decision:
- Hash new/updated passwords with Argon2id (`m=19456, t=2, p=1`), widen `"user".password` from `VARCHAR(60)` to `VARCHAR(255)` in `migrations/0002_venus_compat.sql`, verify legacy `$2a$`/`$2b$`/`$2y$` bcrypt hashes, and transparently upgrade non-default bcrypt logins to Argon2id while keeping `SYSTEM_USER_PASSWORD_HASH` detection intact (`has_default_password`).
- Replicate Umami's AES-256-GCM 16-byte IV (`AesGcm<Aes256, U16>`) + HS256 JWT (optional `exp`) + SHA-512 + UUIDv5 (`NAMESPACE_DNS`) bit-for-bit, verified against Node test vectors.
- Equivalence bar for `app record` / `app replay`: exact HTTP status codes and JSON keys/types with normalized `uuids`, `timestamps`, `key-order`, and `1e-9` float tolerance.
Consequences: Existing Umami databases and active tokens/trackers migrate seamlessly.

## ADR-006: Pure-Rust dependency stack and `VNS-NNN` workflow
Status: accepted (2026-12-04)
Context: Sibling repos (`saturn`, `pulsar`, `orbit`, `nova`, `polaris`) enforce `develop`/`master`, `<PREFIX>-NNN/<type>-<description>` branches, Conventional Commits without AI co-author lines, and CI gates (`fmt`, `clippy -D warnings`, `cargo test`, `tools/smoke.sh`).
Decision: Use prefix `VNS-NNN`, target `aphelion31/venus` (`develop` default branch), replicate `.githooks/`, `scripts/`, `.github/workflows/`, `docs/`, and README conventions, and stop for user review at each wave checkpoint.
Consequences: Consistent engineering workflow and CI verification across all waves.

## ADR-007: Logo-matched Copperplate Antique Gold UI Theme (`#C89228`)
Status: accepted (2026-12-04)
Context: User requested that Venus's UI theme color match the copperplate squircle Venus logo (`assets/brand/venus-mark.svg`, primary `#C89228`, ivory `#F5EFE4`, obsidian `#0A0A0A`) while preserving Umami's layout structure, typography, cards, tables, and charts.
Decision: Theme the Wave 6 React Router v8 + Tailwind v4 SPA (`web/`) around the logo palette:
- Primary brand / accent: `#C89228` (hover `#B37E1E`, active `#966615`, highlight `#DFAB3F`, subtle tint `rgba(200, 146, 40, 0.14)`).
- Light theme: canvas `#FAF7F1`, card `#FFFFFF`, muted `#F5EFE4`, border `#E7DFCE`, ink `#14120F` / `#5C5447`.
- Dark theme: canvas `#0D0C0A`, card `#151310`, muted `#1E1B16`, border `#2C2720`, ink `#F5EFE4` / `#B8AE9C`.
- Data visualization series: Antique Gold `#C89228` primary (pageviews/series 1) paired with `#8F6518` / `#E3B963` secondary (visitors/series 2) and muted copper-slate categorical tones, keeping full contrast accessibility across light and dark modes.
Consequences: Cohesive visual identity between README, copperplate app icon, charts, and web UI in Wave 6 screenshots and demo media.
