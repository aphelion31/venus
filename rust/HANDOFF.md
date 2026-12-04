# Handoff — Wave 4 Complete

## Current State

- **Wave completed**: Wave 4 (`VNS-005/feat-product-analytics` -> `develop` via PR #5).
- **Done in Wave 4**:
  - Restored merged `VNS-001`..`VNS-004` branches on `origin` and updated `AGENTS.md` + `docs/github/02.GIT-BRANCH.md` so all merged `VNS-*` branches stay intact on `origin` (matching `saturn`, `pulsar`, `orbit`).
  - `src/funnels_goals.rs`: Funnels CRUD + `/funnels/stats` + `/funnels/{funnelId}/{stats,chart,times,breakdown}` (time-windowed sequential step evaluation, `strict` mode, `*` wildcard matching) and Goals CRUD + `/goals/stats` + `/goals/{goalId}/{stats,summary,chart,breakdown}`.
  - `src/retention_journeys.rs`: `/retention` cohort day-offset matrix, `/attribution` (`first-click` | `last-click`, referrer/paidAds/UTMs), and `/journeys` top visit step sequences.
  - `src/revenue_utm_perf.rs`: Revenue `{stats,chart,metrics,sessions}`, UTM `/utm/metrics`, and Core Web Vitals Performance `{stats,chart,metrics}` (`p50`/`p75`/`p95` percentiles for `lcp`, `inp`, `cls`, `fcp`, `ttfb`).
  - Extended `tools/smoke.sh` and verified all 22/22 unit tests + full live Postgres & GeoLite2 smoke suite.
- **Next wave**: Wave 5 (`VNS-006/feat-replay-errors-mcp`) — Session Replays, Heatmaps, Error Tracking, Realtime (`/api/realtime/:websiteId`), Recorder config (`/api/websites/:websiteId/recorder`), and `/mcp`.

## Read Next

- [MAP.md](MAP.md)
- [DECISIONS.md](DECISIONS.md)
- [HANDOFF.md](HANDOFF.md)
