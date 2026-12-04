# Handoff — Wave 2 Complete

## Current State

- **Wave completed**: Wave 2 (`VNS-003/feat-ingest-and-geoip` -> `develop` via PR #3).
- **Done in Wave 2**:
  - `assets/tracker/script.js` (`9.9KB` minified IIFE built from Umami `src/tracker/index.ts`) and `assets/tracker/recorder.js` served at `/script.js`, `/recorder.js`, and optional `TRACKER_SCRIPT_NAME` aliases.
  - `src/common.rs`: added ingestion, GeoIP (`GEOLITE_DB_PATH`, `GEOLITE_ASN_DB_PATH`, CDN headers, `IGNORE_IP`, `IGNORE_ASN`, `IGNORE_HOSTNAME`, `TRUSTED_PROXY_PRESETS`, `NUM_PROXIES`, `SALT_ROTATION`, `COLLECT_API_ENDPOINT`), and optional cached `GeoIpState`.
  - `src/detect.rs`: trusted proxy CIDR / `X-Forwarded-For` / `Forwarded` IP resolution, CDN provider geo headers, MaxMind City/ASN lookups, `is_bot`, browser/OS/device (`<=1920px` laptop heuristic), and blocklist filtering.
  - `src/ingest.rs`: `/api/send`, `/api/batch`, `/api/record` (gzip rrweb replay chunks + heatmap events), `/q/{slug}` (`307`), `/p/{slug}` (`GIF89a`), period-rotated session salts, anonymous session claiming via `pg_advisory_xact_lock`, typed `event_data` / `session_data` flattening, `revenue` extraction, UTM/click-id query capture, and error normalization/scrubbing/quota.
  - Extended `tools/smoke.sh` and verified all 17 unit tests plus live Postgres & GeoLite2 City smoke suite.
- **Next wave**: Wave 3 (`VNS-004/feat-core-analytics`) — Websites, Stats, Pageviews, Metrics, Breakdown, Sessions, Events, Pivots, Annotations, Segments, Reports, Boards, Links, Pixels, Shares, Export.

## Read Next

- [MAP.md](MAP.md)
- [DECISIONS.md](DECISIONS.md)
- [research/schema-queries.md](research/schema-queries.md)
