# AGENTS.md

Guidance for AI agents working in this repository.

## What this is

Venus is a lightweight rewrite of [Umami](https://github.com/umami-software/umami) (`v3.5.1`): the Next.js + Prisma + Node + ClickHouse/Kafka/Redis stack is replaced by one Rust binary (`axum` + `sqlx`), with PostgreSQL as the only required dependency. A static React Router v8 SPA (built with Bun into `web/build/client`) will be served directly by the binary in Wave 6, alongside drop-in `/script.js` and `/recorder.js` tracking scripts. Venus keeps Umami's PostgreSQL schema, token formats, and API shapes so an existing Umami PostgreSQL database and tracked websites keep working.

| Path | Role |
| --- | --- |
| `src/` | Rust backend (`axum` HTTP + `sqlx` Postgres), one module per Umami API area |
| `migrations/` | Umami PostgreSQL schema (`0001_schema.sql`) + Venus compatibility (`0002_venus_compat.sql`) |
| `rust/` | `rust-anything` whole-app port tracking (`MAP.md`, `DECISIONS.md`, `GLOSSARY.md`, `HANDOFF.md`, `research/`) |
| `docker/` | Container builds and reverse proxy config (`axum/Dockerfile`, `nginx/{Dockerfile,nginx.conf}`) |
| `tools/` | HTTP API smoke tests (`smoke.sh`) and verification helpers |
| `scripts/` | Git hook checks, branch helper (`new-branch.sh`), frontend build (`build-web.sh`) |
| `docs/` | Architecture, compatibility, deployment, and Git/PR workflow docs |

Read [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) and [`rust/MAP.md`](rust/MAP.md) before making structural changes. Keep `../umami` strictly read-only as the reference implementation.

## Non-negotiables

1. **Enforce authorization on every route.** Every website, team, board, link, pixel, share, or admin handler must verify user/API-key/share-token permissions (`ROLES`, `ROLE_PERMISSIONS`, team memberships, and `x-umami-share-token` + `x-umami-share-context`) before reading or mutating data.
2. **Bind every SQL parameter.** Use `sqlx::query(...).bind(...)` / `sqlx::QueryBuilder`. The only text ever interpolated into SQL is a fixed column whitelist (`FILTER_COLUMNS`, `ORDER BY`, `date_trunc` units). Never interpolate request input into SQL.
3. **Match Umami JSON and error shapes.** Error responses follow `{"error": {"message": "...", "code": "...", "status": N}}` (`src/common.rs`). Keep exact field names, UUID strings, ISO timestamps, and pagination envelopes.
4. **Argon2id default + legacy bcrypt compatibility.** New and updated passwords hash with Argon2id (`m=19456, t=2, p=1`). Existing `$2a$`/`$2b$`/`$2y$` Umami bcrypt hashes verify cleanly and transparently upgrade to Argon2id on login—except `SYSTEM_USER_PASSWORD_HASH` for `SYSTEM_USER_ID` so `hasDefaultPassword` remains accurate until the admin changes password.
5. **Exact AES-256-GCM token parity.** `encrypt` / `decrypt` in `src/crypto.rs` uses Umami's `64`-byte salt, `16`-byte IV (`AesGcm<Aes256, U16>`), `16`-byte auth tag, PBKDF2-HMAC-SHA512 (10,000 rounds), `salt || iv || tag || ciphertext` layout, and HS256 JWT inside.
6. **PostgreSQL-only, zero telemetry.** ClickHouse, Kafka, Redis, `CLOUD_MODE`, and `telemetry.js` phone-home are intentionally out of scope.

## Commands

```bash
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo build --release --locked
cargo test --locked

APP_SECRET=$(openssl rand -hex 32) DATABASE_URL=postgres://localhost/venus cargo run --release -- migrate
APP_SECRET=$(openssl rand -hex 32) DATABASE_URL=postgres://localhost/venus cargo run --release -- seed admin 'Change-me-2026'
APP_SECRET=$(openssl rand -hex 32) DATABASE_URL=postgres://localhost/venus cargo run --release

BASE=http://127.0.0.1:3000 tools/smoke.sh
scripts/build-web.sh
```

Verification before claiming work is done: `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test --locked`, then exercise the running binary over real HTTP (`tools/smoke.sh` and `rust-anything app replay` when app cases exist).

## Conventions

Branches are `VNS-<number>/<type>-<description>` cut from `origin/develop` (`scripts/new-branch.sh`). Keep merged `VNS-*` branches intact on `origin` (merge PRs with `gh pr merge --squash`, never `--delete-branch`, matching `saturn`, `pulsar`, and `orbit`).
Commits are Conventional Commits in English without AI co-author trailers. Both are enforced by `.githooks/` and `.github/workflows/lint_pr.yml`. See [`docs/github/`](docs/github/).

Rust: `cargo fmt` style, `max_width = 120`.

## Traps worth knowing

- **`user.password` column width.** Upstream Umami defines `password VARCHAR(60)` for bcrypt. `migrations/0002_venus_compat.sql` widens it to `VARCHAR(255)` so Argon2id PHC strings fit without breaking existing rows.
- **`APP_SECRET` is required and validated.** Empty `APP_SECRET` or `"replace-me-with-a-random-string"` fails fast on startup (`src/common.rs`), matching `umami/src/lib/app-secret.ts`.
- **16-byte AES-GCM IV.** Node's `aes-256-gcm` uses a 16-byte IV (`IV_LENGTH = 16`), whereas `aes_gcm::Aes256Gcm` defaults to 12 bytes (`U12`). Always use `AesGcm<Aes256, U16>`.
- **JWT `exp` claim is optional in Umami.** Umami session and share tokens omit `exp`; configure `jsonwebtoken::Validation` with `validate_exp = false` and empty `required_spec_claims`.
- **UUID v5 namespace.** `crypto::uuid_v5` hashes concatenated parts + `derive_secret(app_secret)` with SHA-512 hex, then derives `Uuid::new_v5(&Uuid::NAMESPACE_DNS, ...)`, matching `umami/src/lib/crypto.ts`.
