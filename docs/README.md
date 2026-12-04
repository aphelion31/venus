# Venus Documentation

Central index for Venus's architecture, Umami compatibility, deployment, and Git/PR workflow.

## Architecture & Operations

| Document | Covers |
| --- | --- |
| [ARCHITECTURE.md](ARCHITECTURE.md) | High-level system routing, invariants, and Mermaid request flow |
| [01.OVERVIEW.md](architectures/01.OVERVIEW.md) | What Venus replaces, request paths, auth & share tokens, limits |
| [02.STRUCTURE-PROJECT.md](architectures/02.STRUCTURE-PROJECT.md) | Folder tree, module roadmap, environment variables, scripts |
| [03.UMAMI-COMPAT.md](architectures/03.UMAMI-COMPAT.md) | PostgreSQL schema parity, Argon2id/bcrypt, AES-256-GCM tokens, API shapes |
| [04.DEPLOY.md](architectures/04.DEPLOY.md) | Building, migrating, seeding, existing Umami DB upgrade, Docker Compose |

## Git & Release Workflow

| Document | Covers |
| --- | --- |
| [01.GIT-COMMIT.md](github/01.GIT-COMMIT.md) | Conventional Commit rules and `.githooks/commit-msg` |
| [02.GIT-BRANCH.md](github/02.GIT-BRANCH.md) | `develop`, `master`, `VNS-NNN/<type>-*` branches, release and hotfix |
| [03.GIT-PR-FLOW.md](github/03.GIT-PR-FLOW.md) | PR flow (`VNS-NNN` -> `develop` -> `release/X.Y.Z` -> `master`), CI & versioning |

## Brand & Charts

- **Brand marks**: [`assets/brand/venus-mark.svg`](../assets/brand/venus-mark.svg) (light) & [`assets/brand/venus-mark-dark.svg`](../assets/brand/venus-mark-dark.svg) (dark)
- **Weekly GitHub stars chart**: [`docs/images/star-history.svg`](images/star-history.svg) updated automatically by `github-actions[bot]` via [`.github/workflows/update-star-history.yml`](../.github/workflows/update-star-history.yml)
