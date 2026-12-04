#!/usr/bin/env bash
# Cut a work branch from the latest origin/develop.
#   scripts/new-branch.sh feat-auth-and-users         -> VNS-<next>/feat-auth-and-users
#   scripts/new-branch.sh VNS-002/feat-auth-and-users -> as given
set -euo pipefail
arg=${1:?usage: scripts/new-branch.sh <type>-<description> | VNS-NNN/<type>-<description>}
if [[ -n "$(git status --porcelain)" ]]; then
  echo "✖ Working tree is not clean. Commit or stash first." >&2
  exit 1
fi
git fetch --prune origin
if [[ "$arg" == VNS-* ]]; then
  name=$arg
else
  last=$(git branch -a | { grep -oE 'VNS-[0-9]+' || true; } | sed 's/VNS-//' | sort -n | tail -1)
  next=$(printf '%03d' $(( 10#${last:-0} + 1 )))
  name="VNS-$next/$arg"
fi
"$(dirname "$0")/check-branch.sh" "$name"
git switch -c "$name" origin/develop
echo "✔ On $name (from origin/develop)"
