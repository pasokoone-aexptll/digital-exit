#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SIMULATOR_NAME="${1:-${SIMULATOR_NAME:-iPhone 16 Pro}}"
DESTINATION="${SIMULATOR_DESTINATION:-platform=iOS Simulator,name=$SIMULATOR_NAME,OS=latest}"

cd "$ROOT/backend"
npx --no-install supabase start
npx --no-install supabase test db

cd "$ROOT"
xcodebuild test \
  -project app/DigitalExit.xcodeproj \
  -scheme DigitalExit \
  -destination "$DESTINATION" \
  -derivedDataPath "$ROOT/.build/P-01" \
  CODE_SIGNING_ALLOWED=NO
