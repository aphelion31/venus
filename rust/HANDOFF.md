# Handoff — Wave 0 Complete

## Current State

- **Wave completed**: Wave 0 (`VNS-001/chore-repo-bootstrap` -> `develop` via PR #1).
- **Fallback rate**: N/A (standalone Rust binary skeleton initialized; Wave 1 starts endpoint porting).
- **Done in Wave 0**:
  - Cloned `aphelion31/venus`, created `develop` as default branch, set GitHub description & topics.
  - Installed `.githooks/`, `scripts/` (`VNS-NNN` branch + Conventional Commit checks), `.github/workflows/{ci,lint_pr,update-star-history}.yml`, docs (`docs/`), brand marks (`assets/brand/`), and `README.md`.
  - Generated exact PostgreSQL schema `migrations/0001_schema.sql` from all 27 Umami Prisma migrations + `migrations/0002_venus_compat.sql` (`user.password VARCHAR(255)` + default admin seed).
  - Implemented `src/{common,crypto,main}.rs` with Node-verified AES-256-GCM (16B IV) + PBKDF2-SHA512 + HS256 JWT + Argon2id/bcrypt + UUIDv5 parity, `/health`, `/ready`, `/api/heartbeat`, `venus migrate`, `venus seed`, Docker stack, and `tools/smoke.sh`.
- **Next wave**: Wave 1 (`VNS-002/feat-auth-users-teams`) — port Auth, 2FA (TOTP + backup codes), Me & API Keys, Users, Teams, and Admin endpoints (`30` routes), plus `rust-anything app record` baseline against `../umami` for Wave 1 endpoints.

## Read Next

- [MAP.md](MAP.md)
- [DECISIONS.md](DECISIONS.md)
- [GLOSSARY.md](GLOSSARY.md)
- [research/crypto-auth.md](research/crypto-auth.md)
- [research/schema-queries.md](research/schema-queries.md)
