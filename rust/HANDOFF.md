# Handoff — Wave 6 & v1.0.0 Production Complete

## Current State

- **Completed through Wave 6 (`VNS-007/feat-web-spa-and-parity` -> `develop`, release `v1.0.0` on `master`)**:
  - **Rust Backend + Static SPA Serving (`src/main.rs`, `src/common.rs`, `Cargo.toml`, `docker/axum/Dockerfile`)**:
    - Added `tower-http` `fs` feature (`ServeDir::new(&web_dir).fallback(ServeFile::new(.../index.html))`), `WEB_DIR` configuration (`web/build/client` default), and multi-stage `oven/bun:1.4.4-slim` SPA build inside `docker/axum/Dockerfile`.
  - **Static React Router v8 + Tailwind CSS v4 + Bun SPA (`web/`)**:
    - Copperplate Antique Gold (`#C89228`) palette (`ADR-007`) across Ivory Light (`#FAF7F1`) and Obsidian Dark (`#0D0C0A`) modes.
    - Full UI coverage matching Umami layout & navigation (`login`, `share/:slug`, `dashboard`, `websites`, `overview`, `realtime`, `sessions`, `events`, `breakdown`, `goals`, `funnels`, `journeys`, `retention`, `replays`, `heatmaps`, `segments`, `utm`, `revenue`, `attribution`, `performance`, `errors`, `settings`, `links`, `pixels`, `boards`, `teams`, `admin`).
  - **Tooling, Verification & Showcase Media**:
    - `tools/seed-demo.sh`, `tools/parity.sh`, `tools/bench.sh`, extended `tools/smoke.sh` (`SPA_CHECK=1`), `rust/app-cases/summary.json`.
    - 6 Retina screenshots (`docs/screenshots/*.png`), 1080p MP4 & animated WebP uploaded to `readme-assets` release, real `oha` benchmarks & full production `README.md`.

## Read Next

- [MAP.md](MAP.md)
- [DECISIONS.md](DECISIONS.md)
- [README.md](../README.md)
