#!/usr/bin/env bash
set -euo pipefail
if [[ -f web/package.json ]]; then
  (cd web && bun install --frozen-lockfile && bun run typecheck && bun run build)
else
  echo "web/ SPA not initialized yet (planned for Wave 6)"
fi
