# Handoff — Wave 1 Complete

## Current State

- **Wave completed**: Wave 1 (`VNS-002/feat-auth-users-teams` -> `develop` via PR #2).
- **Done in Wave 1**:
  - Copperplate Venus brand marks matching `orbit`/`pulsar`/`saturn` (`assets/brand/venus-mark.svg`, `venus-mark-dark.svg`, `venus-favicon.ico`) + Antique Gold `#C89228` star chart.
  - `src/auth.rs`: Bearer encrypted JWT + `umami_*` API key auth (blocked-path normalization + 5m `last_used_at` throttle) + share token verification + shared permission helpers + `/api/auth/{login,logout,verify,sso,subscription}`.
  - `src/two_factor.rs`: Umami-compatible AES-256-GCM (12B IV hex format) + TOTP (`totp-rs`) + 10 bcrypt backup codes + DB rate limit & OTP replay guard + `/api/2fa/{status,setup/*,verify,disable}`.
  - `src/users.rs`, `src/teams.rs`, `src/admin.rs`: Full `/api/me/*`, `/api/users/*`, `/api/teams/*`, `/api/admin/*` endpoints (36 routes total).
- **Next wave**: Wave 2 (`VNS-003/feat-ingest-and-geoip`) — `/api/send`, `/api/batch`, `/q/:slug`, `/p/:slug`, GeoIP (`maxminddb`), client IP/UA/bot detection, and drop-in `/script.js` + `/recorder.js`.

## Read Next

- [MAP.md](MAP.md)
- [DECISIONS.md](DECISIONS.md)
- [research/geoip-ua-bot.md](research/geoip-ua-bot.md)
