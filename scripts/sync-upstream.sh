#!/usr/bin/env bash
# Keeps this fork's `main` current: the official android/ tree from
# anomalyco/opencode-mobile plus the Android 12 port.
#
#   scripts/sync-upstream.sh          # import, reapply the port, and check
#   scripts/sync-upstream.sh --push   # ... and force-push main (with lease)
#
# The Android app moved out of anomalyco/opencode-android. Git-fetching the whole mobile
# monorepo is unnecessarily large here, so this uses the official dev commit tarball and
# preserves the fork-only root CI/docs. The previous import commit is the three-way base for
# reapplying the port; conflicts mean upstream touched a guarded Android 12 area and need review.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ -n "$(git status --porcelain)" ]]; then
  echo "Working tree is not clean; commit or stash it before syncing." >&2
  exit 1
fi

official_url=https://github.com/anomalyco/opencode-mobile.git
official_sha=$(git ls-remote --exit-code "$official_url" refs/heads/dev | awk '{print $1}')
if [[ ! "$official_sha" =~ ^[0-9a-f]{40}$ ]]; then
  echo "Could not resolve anomalyco/opencode-mobile/dev." >&2
  exit 1
fi

base=$(git log --format=%H --grep='^chore(sync): import ' -1)
if [[ -z "$base" ]]; then
  echo "No previous opencode-mobile import commit found." >&2
  exit 1
fi

if [[ -d /private/var/folders/ws/v4xc8hq17px5060y4v21h_rm0000gp/T/opencode ]]; then
  tmp=$(mktemp -d /private/var/folders/ws/v4xc8hq17px5060y4v21h_rm0000gp/T/opencode/mobile-sync.XXXXXX)
else
  tmp=$(mktemp -d)
fi
trap 'rm -rf "$tmp"' EXIT INT TERM

archive="$tmp/mobile.tar.gz"
tree="$tmp/mobile"
mkdir -p "$tree"
curl --fail --silent --show-error --location --max-time 600 \
  -o "$archive" "https://github.com/anomalyco/opencode-mobile/archive/$official_sha.tar.gz"
tar -xzf "$archive" -C "$tree" --strip-components=1
src="$tree/android"
[[ -d "$src" ]] || { echo "Official tarball has no android/ tree." >&2; exit 1; }

# Save the Android 12 port and this fork's README customization. The files preserved during the
# import are excluded because they already carry the current result into the new import commit.
port_patch="$tmp/android12.patch"
git diff --binary "$base"..HEAD -- \
  . \
  ':(exclude).github' \
  ':(exclude)LICENSE' \
  ':(exclude)docs/android12.md' \
  ':(exclude)scripts/api31-audit.sh' \
  ':(exclude)scripts/sync-upstream.sh' > "$port_patch"

python3 - "$src" <<'PY'
from pathlib import Path
import shutil
import subprocess
import sys

src = Path(sys.argv[1])
repo = Path.cwd()
preserve = {
    '.git', '.github', 'LICENSE', 'docs/android12.md',
    'scripts/api31-audit.sh', 'scripts/sync-upstream.sh',
}
tracked = subprocess.check_output(['git', 'ls-files', '-z']).decode().split('\0')
official = {p.relative_to(src).as_posix() for p in src.rglob('*') if p.is_file()}

for rel in tracked:
    if not rel or rel in preserve or any(rel == p or rel.startswith(p + '/') for p in preserve):
        continue
    if rel not in official:
        path = repo / rel
        if path.is_file() or path.is_symlink():
            path.unlink()

for path in src.rglob('*'):
    if path.is_dir():
        continue
    rel = path.relative_to(src)
    dest = repo / rel
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(path, dest)
PY

# Keep the fork's API-31-testable emulator selector while retaining upstream's script changes.
sed -i '' 's/^AVD=OpenCode_API_36$/AVD=${OPENCODE_AVD:-OpenCode_API_36}/' scripts/emu.sh
chmod +x scripts/emu.sh scripts/api31-audit.sh scripts/sync-upstream.sh

git add -A
if ! git diff --cached --quiet; then
  git commit -m "chore(sync): import opencode-mobile android $official_sha"
fi

if [[ -s "$port_patch" ]]; then
  git apply --3way --whitespace=fix "$port_patch"
fi

grep -q 'const val MIN_SDK = 31' build-logic/src/main/kotlin/OpenCodePlugins.kt || {
  echo "MIN_SDK is no longer 31; fix the port before pushing." >&2
  exit 1
}

scripts/check.sh
scripts/api31-audit.sh

if [[ -n "$(git status --porcelain)" ]]; then
  git add -A
  git commit -m "feat(app): adapt the opencode-mobile Android tree to Android 12"
fi

if [[ "${1:-}" == "--push" ]]; then
  git push --force-with-lease origin main
fi
