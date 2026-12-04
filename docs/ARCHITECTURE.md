# Architecture

Short index. The details live in numbered documents under [`architectures/`](architectures/):

| Doc | Covers |
| --- | --- |
| [01.OVERVIEW.md](architectures/01.OVERVIEW.md) | What Venus replaces, request paths, auth, limits |
| [02.STRUCTURE-PROJECT.md](architectures/02.STRUCTURE-PROJECT.md) | Folder tree, Rust modules, env vars, scripts |
| [03.UMAMI-COMPAT.md](architectures/03.UMAMI-COMPAT.md) | Schema, crypto tokens, Argon2id/bcrypt, API shapes, porting waves |
| [04.DEPLOY.md](architectures/04.DEPLOY.md) | Building the release binary, migrations, Docker Compose |

Process docs (commit, branch, PR, release) live in [`github/`](github/):

| Doc | Covers |
| --- | --- |
| [01.GIT-COMMIT.md](github/01.GIT-COMMIT.md) | Conventional Commit format and hook checks |
| [02.GIT-BRANCH.md](github/02.GIT-BRANCH.md) | `develop`, `master`, `VNS-NNN/<type>-*` branches, release and hotfix |
| [03.GIT-PR-FLOW.md](github/03.GIT-PR-FLOW.md) | PR titles, review, merge, versioning, release |

## Rules that must not break

- **Authorization in every handler.** Every website, team, board, link, pixel, share, or admin endpoint checks ownership/role/share-token scope before touching data.
- **Values are bound, never formatted into SQL.** Only whitelisted column/interval names are interpolated.
- **Umami schema and wire compatibility.** Existing Umami PostgreSQL databases, `script.js` trackers, encrypted JWTs, and API keys keep working.
- **Zero Node, ClickHouse, Kafka, or Redis.** One Rust binary plus PostgreSQL.

## Request paths

```mermaid
flowchart LR
    T["Tracked Site (/script.js, /recorder.js)"] -->|"POST /api/send, /api/batch, /api/record"| V["Venus binary (axum)"]
    B["Browser / API Client"] -->|"/, /api/*, /q/:slug, /p/:slug, /mcp"| V
    V -->|"Static assets (Wave 6)"| SPA["React Router v8 SPA"]
    V -->|"Auth / Ownership / Share Token"| H["Axum handlers"]
    H -->|sqlx| PG[(PostgreSQL)]
    H -->|"Optional local MMDB"| GEO[(GeoLite2 City / ASN)]
```
