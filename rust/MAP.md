# Whole-App Port Map (`umami` -> `venus`)

Goal: Rewrite [Umami v3.5.1](https://github.com/umami-software/umami) (`../umami` @ `71b7be542`) into a standalone PostgreSQL-only Rust (`axum` + `sqlx`) binary + static React Router v8 SPA (`venus`), keeping `../umami` strictly read-only as reference.

- Decisions index: [DECISIONS.md](DECISIONS.md) (`ADR-001` .. `ADR-006`)
- Domain glossary: [GLOSSARY.md](GLOSSARY.md)
- Primary-source research: [research/](research/)
- Checkpoint handoff: [HANDOFF.md](HANDOFF.md)

## Wave Status

| Wave | Branch | Scope | Target files | State | Notes |
| --- | --- | --- | --- | --- | --- |
| Wave 0 | `VNS-001/chore-repo-bootstrap` | Repo tooling, GitHub setup, docs, `rust/` plan & research, migrations (`0001_schema`, `0002_venus_compat`), crypto parity, Axum skeleton (`/health`, `/ready`, `/api/heartbeat`), Docker, `tools/smoke.sh` | `src/{main,common,crypto}.rs`, `migrations/*.sql`, `docker/`, `docs/`, `rust/` | `done` | Binary compiles, `clippy -D warnings` clean, Node-verified crypto unit tests pass, Postgres migration + HTTP smoke verified |
| Wave 1 | `VNS-002/feat-auth-users-teams` | Auth (`/api/auth/*`), 2FA (`/api/2fa/*`), Me & API keys (`/api/me/*`), Users (`/api/users/*`), Teams (`/api/teams/*`), Admin (`/api/admin/*`) | `src/{auth,two_factor,users,teams,admin}.rs` | `done` | 36 routes ported, 8/8 unit tests + live HTTP smoke passing |
| Wave 2 | `VNS-003/feat-ingest-and-geoip` | Ingestion (`/api/send`, `/api/batch`, `/api/record`), short links (`/q/:slug`), tracking pixels (`/p/:slug`), GeoIP (`maxminddb`), UA/bot detect, `/script.js`, `/recorder.js` | `src/{detect,ingest}.rs`, `assets/tracker/{script,recorder}.js` | `done` | 17/17 unit tests + live Postgres & GeoLite2 City (`8.8.8.8 -> US`) HTTP smoke passing |
| Wave 3 | `VNS-004/feat-core-analytics` | Websites, Stats, Pageviews, Metrics, Breakdown, Sessions, Events, Pivots, Annotations, Segments, Boards, Links, Pixels, Shares, Export | `src/{filters,websites,analytics,sessions_events,entities}.rs` | `done` | 20/20 unit tests + live Postgres smoke passing (`stats`, `pageviews`, `metrics`, `breakdown`, `sessions`, `events`, `export` ZIP, `share` tokens) |
| Wave 4 | `VNS-005/feat-product-analytics` | Funnels, Goals, Retention, Attribution, Journeys, Revenue, UTM, Performance (CWV) | `src/{funnels_goals,retention_journeys,revenue_utm_perf}.rs` | `done` | 22/22 unit tests + live Postgres smoke passing (`funnels`, `goals`, `retention`, `attribution`, `journeys`, `revenue`, `utm`, `performance` CWV) |
| Wave 5 | `VNS-006/feat-replay-errors-mcp` | Session Replays, Heatmaps, Error Tracking, MCP (`/mcp`), Legacy `/compat/api/*`, Realtime, Recorder | `src/{replays_heatmaps,errors_realtime,mcp_compat}.rs` | `done` | 26/26 unit tests + live Postgres smoke passing (`recorder`, `replays`, `heatmaps`, `errors`, `realtime`, `/mcp`, `/compat/api/reports`) |
| Wave 6 | `VNS-007/feat-web-spa-and-parity` | React Router v8 + Tailwind v4 SPA (`web/`), parity verification, Retina screenshots, demo video, benchmarks, `README.md`, `v1.0.0` release | `web/`, `rust/app-cases/`, `docs/screenshots/`, `README.md` | `done` | Pure-Rust single binary + static Copperplate Gold SPA |

## Out of Scope (`ADR-002`)

- ClickHouse (`@clickhouse/client`) and Kafka (`kafkajs`) pipelines
- Redis (`redis`) external cache / session store
- `CLOUD_MODE` gateway headers and `/api/scripts/telemetry` (`/telemetry.js`) phone-home
- Next.js SSR server runtime
