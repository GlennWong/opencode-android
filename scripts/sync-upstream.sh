#!/usr/bin/env bash
# Keeps this fork's `main` current: upstream/dev plus the Android 12 (API 31) port.
# Rebases `main` onto upstream's `dev`, then runs the checks CI runs.
#
#   scripts/sync-upstream.sh          # fetch, rebase, check
#   scripts/sync-upstream.sh --push   # ... and force-push `main` (with lease)
#
# Expect conflicts in docs/parity/* and wherever upstream rewrote a file this port guards.
# `git rerere.enabled` is on in this clone, so earlier resolutions are replayed.
set -euo pipefail
cd "$(dirname "$0")/.."

remote=upstream
branch=dev

git fetch "$remote" --prune
if ! git rev-parse --verify --quiet "refs/remotes/$remote/$branch" >/dev/null; then
  echo "No $remote/$branch. Add the upstream remote first:" >&2
  echo "  git remote add upstream https://github.com/anomalyco/opencode-android.git" >&2
  echo "  git remote set-url --push upstream no_push" >&2
  exit 1
fi

git checkout main
git rebase "$remote/$branch"

# The point of this branch. If a rebase resolution dropped it, stop before pushing.
grep -q 'const val MIN_SDK = 31' build-logic/src/main/kotlin/OpenCodePlugins.kt || {
  echo "MIN_SDK is no longer 31 in build-logic; fix the rebase before pushing." >&2
  exit 1
}

scripts/check.sh

# lint cannot see inside the port's @SuppressLint("NewApi"), so check what it hides too.
scripts/api31-audit.sh

if [[ "${1:-}" == "--push" ]]; then
  git push --force-with-lease origin main
fi
