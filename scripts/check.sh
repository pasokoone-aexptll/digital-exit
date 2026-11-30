#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SIMULATOR_NAME="${1:-${SIMULATOR_NAME:-iPhone 16 Pro}}"
DESTINATION="${SIMULATOR_DESTINATION:-platform=iOS Simulator,name=$SIMULATOR_NAME,OS=latest}"

cd "$ROOT/backend"
npx --no-install supabase start >/dev/null
npx --no-install supabase migration up --local
docker exec -i supabase_db_digital-exit psql -U postgres -v ON_ERROR_STOP=1 < supabase/seed.sql
python3 "$ROOT/scripts/load-filter-words.py"
npx --no-install supabase test db

cd "$ROOT"
python3 scripts/p04-test.py
python3 scripts/p05-test.py
python3 scripts/p06-test.py
python3 scripts/p07-test.py
python3 scripts/p08-test.py
python3 scripts/p09-test.py
python3 scripts/p10-test.py
python3 scripts/p11-test.py
python3 scripts/p12-test.py
python3 scripts/p13-test.py
python3 scripts/p13-loader-test.py
python3 scripts/p14-test.py
python3 scripts/p15-test.py
SIMULATOR_DESTINATION="$DESTINATION" python3 scripts/p04-probe-test.py
