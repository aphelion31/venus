# Handoff — Wave 3 Complete

## Current State

- **Wave completed**: Wave 3 (`VNS-004/feat-core-analytics` -> `develop` via PR #4).
- **Done in Wave 3**:
  - `rust/DECISIONS.md`: added **ADR-007** locking the Copperplate Antique Gold UI theme palette (`#C89228`, ivory `#F5EFE4` light, obsidian `#0A0A0A` dark) matched to `assets/brand/venus-mark.svg` for Wave 6 SPA and screenshots.
  - `src/filters.rs`: whitelisted filter column mapping (`FILTER_COLUMNS`), operators (`eq`, `neq`, `c`, `dnc`, `re`, `nre`), `AnalyticsQuery` parser, timezone-safe `date_trunc_sql`, `compare_range` (`prev` | `yoy`), and parameterized `QueryBuilder` helpers.
  - `src/websites.rs`: Websites CRUD, `/reset`, `/transfer`, `/daterange`, `/active`, `/values`, `/charts`, Annotations CRUD, and Segments/Cohorts CRUD.
  - `src/analytics.rs`: `/stats` (with period comparison), `/pageviews` (timeseries + compare), `/metrics` (session/event/entry/exit/`fullPath`/14-class marketing channels), `/metrics/expanded`, `/breakdown` (multi-dimension up to 5 fields), and `/export` (Deflate PKZIP of 7 formula-sanitized CSVs via stdlib + `flate2`).
  - `src/sessions_events.rs`: Sessions list/`stats`/`weekly` (7x24 grid)/detail/`activity`/`properties`, `session-data/*` & `session-data-pivot`, Events list/`series`/`stats`, `event-data/*` & `event-data-pivot/*`.
  - `src/entities.rs`: Links CRUD + `/charts`, Pixels CRUD + `/charts`, Dashboard (`GET/POST /api/dashboard`), Boards CRUD + `/clone`, Shares (`GET /api/share/{slug}` issuing signed share tokens for website/link/pixel/board + entity share management).
  - Extended `tools/smoke.sh`; all 20/20 unit tests and full live Postgres smoke checks pass.
- **Next wave**: Wave 4 (`VNS-005/feat-product-analytics`) — Funnels, Goals, Retention, Attribution, Journeys, Revenue, UTM, Performance (CWV), and Reports CRUD (`/api/reports/*`).

## Read Next

- [MAP.md](MAP.md)
- [DECISIONS.md](DECISIONS.md)
- [research/schema-queries.md](research/schema-queries.md)
