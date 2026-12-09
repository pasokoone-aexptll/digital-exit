#!/usr/bin/env python3
"""本番の OTP・API・初期準備・Cron をオーナーが確認する。秘密は表示しない。"""
import argparse
import json
import re
import urllib.request
from common import (VERSION, SITE, cli, config, confirm, db_url, generate,
                    guarded_main, hidden, literal, project_ref, sql)

# 名前・間隔は既存 migration の登録値。成功だけでなく直近完了・active を確認する。
JOBS = {'p16-cleanup': '* * * * *', 'p16-push': '* * * * *',
        'p16-withdrawals': '* * * * *', 'p16-keys': '0 0 * * *',
        'p16-review-content': '0 * * * *', 'p16-review-presence': '*/5 * * * *',
        'p17-signals': '2 seconds'}


def checks_sql(ref, production=True):
    policy = (f"version={literal(VERSION)} and terms_url={literal(SITE+'terms/')} and privacy_url={literal(SITE+'privacy/')}"
              if production else "version='local-dev'")
    return f"""select jsonb_build_object(
      'policy', (select count(*) from private.policy where {policy}),
      'policy_history', (select count(*) from private.policy_versions where version={literal(VERSION)}),
      'filter_words', (select count(*) from private.filter_words),
      'invite_generation', private.invite_current_key(),
      'invite_generation_1', (select count(*) from vault.secrets where name='invite_key_1'),
      'streets', (select count(*) from private.streets where (name='池袋' and not review) or (name='審査用の街' and review)),
      'streets_without_area', (select count(*) from private.streets where area_version is null and area_lat_lon is null and area_xy is null),
      'maintenance_secret', (select count(*) from vault.decrypted_secrets where name='maintenance_secret' and length(decrypted_secret)>0),
      'maintenance_url', (select count(*) from vault.decrypted_secrets where name='maintenance_url' and decrypted_secret={literal('https://'+ref+'.supabase.co/functions/v1/maintenance')}),
      'cron', (select jsonb_agg(jsonb_build_object('name',j.jobname,'active',j.active,'schedule',j.schedule,
        'succeeded',r.status='succeeded','finished',r.end_time is not null,
        'recent',r.end_time >= case j.jobname
          when 'p16-keys' then current_date
          when 'p16-review-content' then date_trunc('hour',now())
          when 'p16-review-presence' then date_trunc('hour',now()) + floor(extract(minute from now())/5)*interval '5 minutes'
          when 'p17-signals' then now()-interval '1 minute'
          else date_trunc('minute',now()) end))
        from cron.job j left join lateral (select status,end_time from cron.job_run_details d
          where d.jobid=j.jobid and d.end_time is not null order by d.runid desc limit 1) r on true
        where j.jobname like 'p16-%' or j.jobname='p17-signals'));
    """


def database_checks(ref, url=None, production=True):
    result = json.loads(sql(checks_sql(ref, production), url))
    expected = {'policy': 1, 'streets': 2, 'streets_without_area': 2, 'invite_generation_1': 1}
    if production:
        expected.update(policy_history=1, maintenance_secret=1, maintenance_url=1)
    passed = True
    for name, count in expected.items():
        ok = result[name] == count
        print(name, ':', result[name], 'OK' if ok else 'NG')
        passed &= ok
    for name in ('filter_words', 'invite_generation'):
        value = result[name]
        ok = isinstance(value, int) and value > 0
        print(name, ':', value, 'OK' if ok else 'NG')
        passed &= ok
    if production:
        jobs = result['cron'] or []
        passed &= len(jobs) == len(JOBS)
        for name, schedule in JOBS.items():
            matches = [j for j in jobs if j['name'] == name]
            ok = len(matches) == 1 and all(matches[0][k] for k in ('active', 'succeeded', 'finished', 'recent')) and matches[0]['schedule'] == schedule
            print(name, ':', 'OK' if ok else 'NG（次の定期実行後に再確認。日次は翌UTC 00:00以降）')
            passed &= ok
    if not passed:
        raise ValueError('DB の確認が未完了です。')


def public_key(value):
    # Management API/CLI の公開鍵のみ選択。secret は要求しない。
    for item in value:
        key = item.get('api_key', '')
        if item.get('type') == 'publishable' and key.startswith('sb_publishable_'):
            return key
    raise ValueError('公開鍵が取得できません。')


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        raise ValueError('リダイレクトは許可しません。')


def request(base, key, path, body=None, token=None):
    headers = {'apikey': key, 'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer ' + token
    req = urllib.request.Request(base+path, data=json.dumps(body).encode() if body is not None else b'', headers=headers)
    with urllib.request.build_opener(NoRedirect).open(req, timeout=30) as response:
        data = response.read()
        return json.loads(data) if data else {}


def login_checks(ref, key):
    base = f'https://{ref}.supabase.co'
    email = hidden('まだ会員にしていないオーナーのメールアドレス')
    confirm('このプロジェクトから確認コードを送ります（初回は未登録の Auth ユーザーが作られます）。')
    request(base, key, '/auth/v1/otp', {'email': email, 'create_user': True})
    print('届いたメールの送信元・件名・本文を確認してください。')
    print('件名:', config()['auth']['email']['template']['magic_link']['subject'])
    from common import ROOT
    print((ROOT/'backend/supabase/templates/code.html').read_text())
    confirm('送信元が指定の Resend SMTP、件名・本文が上記 txt.mail.* と一致しますか。')
    code = hidden('メールのコード')
    if not re.fullmatch(r'[0-9]{'+str(config()['auth']['email']['otp_length'])+'}', code):
        raise ValueError('コードの形式が違います。')
    session = request(base, key, '/auth/v1/verify', {'email': email, 'token': code, 'type': 'email'})
    token = session['access_token']
    try:
        for op in ('time', 'account_access'):
            answer = request(base, key, '/rest/v1/rpc/street_api', {'operation': op, 'payload': {}}, token)
            if not re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z', answer.get('server_time', '')):
                raise ValueError('時刻が不正です。')
            if op == 'account_access' and answer.get('status') != 'unregistered':
                raise ValueError('未登録ではありません。')
            print(op, ': OK')
    finally:
        request(base, key, '/auth/v1/logout?scope=local', token=token)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ref')
    parser.add_argument('--db-only', action='store_true', help='メールを再送せず DB/Cron だけ再確認')
    parser.add_argument('--local-db-only', action='store_true', help='手元の DB で初期準備の一部だけ確認。外部通信なし')
    args = parser.parse_args()
    if args.local_db_only:
        if args.ref:
            parser.error('--local-db-only と --ref は併用できません')
        database_checks('local', production=False)
        return
    ref = project_ref(args.ref)
    generate()
    if not args.db_only:
        keys = json.loads(cli('projects', 'api-keys', '--remote='+ref, '--output', 'json'))
        login_checks(ref, public_key(keys))
    database_checks(ref, db_url(ref))
    confirm('Dashboard > Realtime > Settings の Allow public access は OFF ですか。')
    print('確認完了。メールと Realtime の管理画面の確認はオーナー申告です。Cron は SQL の成功確認で、Edge/APNs の完了保証ではありません。')


if __name__ == '__main__':
    guarded_main(main)
