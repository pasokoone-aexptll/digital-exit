#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SIMULATOR_NAME="${1:-${SIMULATOR_NAME:-iPhone 16 Pro}}"
DESTINATION="${SIMULATOR_DESTINATION:-platform=iOS Simulator,name=$SIMULATOR_NAME,OS=latest}"

cd "$ROOT/backend"
npx --no-install supabase start >/dev/null
npx --no-install supabase migration up --local
# 試験では時刻をずらして関数を直接呼ぶ。Cron の並行実行を止め、終了時に戻す。
P16_ACTIVE_JOBS="$(docker exec supabase_db_digital-exit psql -U postgres -At -c "select string_agg(jobid::text,',') from cron.job where (jobname like 'p16-%' or jobname='p17-signals') and active")"
restore_p16_cron() {
  if [[ -n "$P16_ACTIVE_JOBS" ]]; then
    docker exec supabase_db_digital-exit psql -U postgres -At -c "select cron.alter_job(jobid,active:=true) from cron.job where jobid in ($P16_ACTIVE_JOBS)" >/dev/null
  fi
}
trap restore_p16_cron EXIT
docker exec supabase_db_digital-exit psql -U postgres -At -c "select cron.alter_job(jobid,active:=false) from cron.job where (jobname like 'p16-%' or jobname='p17-signals')" >/dev/null
docker exec -i supabase_db_digital-exit psql -U postgres -v ON_ERROR_STOP=1 < supabase/seed.sql
python3 "$ROOT/scripts/load-filter-words.py"
# P-18 の回帰テスト（p18_audit・p18_mentions_names）も tests/ から自動収集する。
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
python3 -B scripts/p21-test.py
python3 -B scripts/p22-test.py
python3 -B scripts/design/test_app_interface.py
python3 -B scripts/p25-prod-test.py
python3 -B scripts/p26a-test.py
python3 scripts/p14-test.py
python3 scripts/p15-test.py
deno check backend/supabase/functions/maintenance/index.ts
python3 scripts/p16-test.py
python3 scripts/p17-test.py
SIMULATOR_DESTINATION="$DESTINATION" python3 scripts/app-test.py

SIMULATOR_DESTINATION="$DESTINATION" python3 scripts/p19-test.py
SIMULATOR_DESTINATION="$DESTINATION" python3 scripts/p20-test.py

SIMULATOR_DESTINATION="$DESTINATION" python3 scripts/p23-test.py

SIMULATOR_DESTINATION="$DESTINATION" python3 scripts/p24-test.py

SIMULATOR_DESTINATION="$DESTINATION" python3 scripts/p25-test.py

SIMULATOR_DESTINATION="$DESTINATION" python3 -B scripts/p26-test.py

SIMULATOR_DESTINATION="$DESTINATION" python3 -B scripts/p34b-test.py
