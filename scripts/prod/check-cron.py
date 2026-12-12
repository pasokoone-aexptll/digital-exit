#!/usr/bin/env python3
"""本番 Cron 7 本の直近完了を読み取り専用で確認する。秘密は表示しない。"""
import json
from datetime import datetime

from common import db_url, guarded_main, literal, project_ref, sql
from verify import JOBS

# 定期実行の境界や短い遅延を許す。成功した実行がこの秒数より古ければ NG。
MAX_AGE_SECONDS = {
    'p16-cleanup': 180,
    'p16-push': 180,
    'p16-withdrawals': 180,
    'p16-keys': 26 * 3600,
    'p16-review-content': 2 * 3600,
    'p16-review-presence': 12 * 60,
    'p17-signals': 60,
}


def statement():
    names = ','.join(literal(name) for name in JOBS)
    return f"""begin read only;
set local statement_timeout = '30s';
select jsonb_build_object(
  'server_time', now(),
  'jobs', coalesce((
    select jsonb_agg(jsonb_build_object(
      'name', j.jobname, 'active', j.active, 'schedule', j.schedule,
      'status', r.status, 'finished', r.end_time
    ) order by j.jobname)
    from cron.job j
    left join lateral (
      select d.status, d.end_time
      from cron.job_run_details d
      where d.jobid = j.jobid and d.end_time is not null
      order by d.runid desc
      limit 1
    ) r on true
    where j.jobname in ({names})
  ), '[]'::jsonb)
);
rollback;"""


def show(result):
    server_time = datetime.fromisoformat(result['server_time'])
    jobs = result['jobs']
    if not isinstance(jobs, list):
        raise ValueError('Cron の応答形式が違います。')
    all_ok = True
    for name, schedule in JOBS.items():
        found = [row for row in jobs if row.get('name') == name]
        if len(found) != 1:
            print(f'{name}: NG（登録がないか、重複しています）')
            all_ok = False
            continue
        row = found[0]
        finished = datetime.fromisoformat(row['finished']) if row.get('finished') else None
        age = int((server_time - finished).total_seconds()) if finished else None
        status = row.get('status')
        ok = (row.get('active') is True and row.get('schedule') == schedule
              and status == 'succeeded' and age is not None
              and 0 <= age <= MAX_AGE_SECONDS[name])
        all_ok &= ok
        safe_status = status if status in ('succeeded', 'failed', 'running') else 'なし/その他'
        age_text = f'{age}秒前' if age is not None and age >= 0 else 'なし'
        print(f'{name}: {"OK" if ok else "NG"}（有効={row.get("active") is True}、間隔一致={row.get("schedule") == schedule}、直近={safe_status}・{age_text}）')
    print(f'結果: {sum(1 for name in JOBS if any(row.get("name") == name for row in jobs))}/7本を検出。'
          ' これは Cron の SQL 実行結果であり、Edge Function や APNs の配信完了は含みません。')
    return all_ok


def main():
    ref = project_ref()
    url = db_url(ref)
    raw = sql(statement(), url)
    result = json.loads(next(line for line in raw.splitlines() if line.startswith('{')))
    if not show(result):
        raise SystemExit(1)


if __name__ == '__main__':
    guarded_main(main)
