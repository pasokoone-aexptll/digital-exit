#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SIMULATOR_NAME="${1:-${SIMULATOR_NAME:-iPhone 16 Pro}}"
DESTINATION="${SIMULATOR_DESTINATION:-platform=iOS Simulator,name=$SIMULATOR_NAME,OS=latest}"

cd "$ROOT/backend"
npx --no-install supabase start >/dev/null
npx --no-install supabase migration up --local
npx --no-install supabase test db

cd "$ROOT"
SIMULATOR_DESTINATION="$DESTINATION" python3 scripts/p02-test.py
