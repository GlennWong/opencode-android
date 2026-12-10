#!/usr/bin/env bash
# Lint's NewApi with this port's @SuppressLint("NewApi") taken away.
#
# The Android 12 fallbacks live inside upstream classes, so those classes cannot be `@RequiresApi`;
# they suppress NewApi and guard at runtime instead. That suppression also hides every Android 13
# API upstream adds to the same class later: `BitmapShader.setFilterMode` in
# ConnectionScopeRenderer crashed Settings on Android 12 while lint stayed green. This script
# strips the suppressions, runs lint, and fails on anything the suppressions were hiding.
#
# Four files are exempt, because the whole object is only built on Android 13+: `make()` (or the
# `if (SDK_INT >= TIRAMISU)` next to the constructor) returns null before it, so the class body
# never runs on Android 12. Anything else that shows up here is a real Android 12 crash.
#
#   scripts/api31-audit.sh
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ "$(uname -s)" == Darwin ]]; then
  export JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17}"
fi

exempt=(
  "feature/transcript/src/main/kotlin/ai/opencode/feature/transcript/user/AgentMessageReveal.kt"
  "feature/voice/src/main/kotlin/ai/opencode/feature/voice/DotScopeView.kt"
  "feature/voice/src/main/kotlin/ai/opencode/feature/voice/LivingOrbView.kt"
  "feature/session/src/main/kotlin/ai/opencode/feature/session/agentactivity/AgentActivityOrb.kt"
)

files=$(grep -rl '@SuppressLint("NewApi")' --include='*.kt' . | grep -v '/build/' | sed 's|^\./||' || true)
if [[ -z "$files" ]]; then
  echo "api31-audit: no @SuppressLint(\"NewApi\") in the tree; nothing to audit."
  exit 0
fi

backup=$(mktemp -d)
report=$(mktemp)
restore() {
  while IFS= read -r f; do
    cp -p "$backup/$f" "$f"
  done <<<"$files"
  rm -rf "$backup" "$report"
}
trap restore EXIT INT TERM

while IFS= read -r f; do
  mkdir -p "$backup/$(dirname "$f")"
  cp -p "$f" "$backup/$f"
done <<<"$files"

python3 - $files <<'PY'
import sys
from pathlib import Path

for name in sys.argv[1:]:
    path = Path(name)
    kept = [l for l in path.read_text().splitlines(True) if '@SuppressLint("NewApi")' not in l]
    path.write_text("".join(kept))
PY

echo "api31-audit: linting $(wc -l <<<"$files" | tr -d ' ') suppressed files without their suppressions."
status=0
./gradlew lintDebug >"$report" 2>&1 || status=$?

findings=$(grep -E 'Error: .*\[NewApi\]' "$report" \
  | sed -E 's|^[[:space:]]*||; s|^/Users/[^ ]*/tools/opencode-android/||' | sort -u || true)
if [[ -z "$findings" ]]; then
  if [[ $status -ne 0 ]]; then
    cat "$report"
    echo "api31-audit: lint failed for a reason other than NewApi." >&2
    exit "$status"
  fi
  echo "api31-audit: clean."
  exit 0
fi

unexpected=""
while IFS= read -r line; do
  file=${line%%:*}
  skip=false
  for allowed in "${exempt[@]}"; do
    [[ "$file" == "$allowed" ]] && skip=true
  done
  $skip || unexpected+="$line"$'\n'
done <<<"$findings"

if [[ -z "${unexpected//[$'\n']/}" ]]; then
  echo "api31-audit: clean (only the Android 13-only classes report)."
  exit 0
fi

echo "api31-audit: Android 13 API reachable on Android 12:" >&2
printf '%s' "$unexpected" >&2
exit 1
