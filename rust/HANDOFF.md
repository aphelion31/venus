# Handoff — Wave 5 Complete

## Current State

- **Wave completed**: Wave 5 (`VNS-006/feat-replay-errors-mcp` -> `develop` via PR #6, branch retained on `origin`).
- **Done in Wave 5**:
  - `src/common.rs`: added `MCP_ENABLED` config flag (`mcp_enabled`).
  - `src/replays_heatmaps.rs`: public `/api/websites/{id}/recorder`, visit-grouped `/replays`, gzip chunk decompression + rrweb fragment reassembly `/replays/{replayId}`, `/replays/saved` CRUD, `/sessions/{sessionId}/replays`, and `/heatmaps` (click coordinates & scroll depth buckets).
  - `src/errors_realtime.rs`: `/errors` grouped issues + filters, `/errors/stats`, `/errors/values`, `/errors/{issueId}` GET/POST/DELETE, `/errors/{issueId}/events`, `/errors/{issueId}/events/{eventId}`, `/errors/{issueId}/values`, and `/api/realtime/{websiteId}` (30m live window).
  - `src/mcp_compat.rs`: stateless JSON-RPC 2.0 `/mcp` (`initialize`, `ping`, `tools/list`, `tools/call` across 5 permission-checked tools) and `/compat/api/reports*` compatibility endpoints.
  - `src/main.rs`: added `router_builds_without_route_conflicts` unit test alongside full Waves 0-5 route wiring.
  - Updated `.github/workflows/ci.yml` (`MCP_ENABLED: "1"`) and `tools/smoke.sh` (Waves 1-5 live Postgres + GeoLite2 + MCP smoke).
- **Next wave**: Wave 6 (`VNS-007/feat-web-spa-and-parity`) — Static React Router v8 + Tailwind v4 SPA (`web/`) visually matching Umami with Copperplate Antique Gold `#C89228` theme (`ADR-007`), `rust-anything app record` / `app replay` HTTP parity, Retina screenshots (`docs/screenshots/*.png`), demo `.mp4`/`.gif`/`.webp` (`readme-assets`), benchmarks, `README.md` matching `saturn`/`pulsar`/`orbit`, Docker prod stack verification, and `v1.0.0` release on `master`.

## Read Next

- [MAP.md](MAP.md)
- [DECISIONS.md](DECISIONS.md)
- [HANDOFF.md](HANDOFF.md)
