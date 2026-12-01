#!/usr/bin/env python3
"""オーナー専用。本番を変更する各段で「はい」が必要。"""
import argparse
import json
import os
import secrets
import tempfile
from pathlib import Path
from common import (WORK, ROOT, VERSION, SITE, EMAIL_LIMIT, SMTP, cli, config,
                    confirm, db_url, generate, guarded_main, hidden, literal,
                    preview, project_ref, sql)


def bootstrap_sql(ref, secret):
    url = f'https://{ref}.supabase.co/functions/v1/maintenance'
    statements = ["begin; set local standard_conforming_strings=on;",
                  "lock table private.policy in exclusive mode;",
                  "do $$ begin if exists(select 1 from private.policy where version<>"+literal(VERSION)+") then raise exception 'policy already initialized'; end if; end $$;"]
    for name, value in (('maintenance_url', url), ('maintenance_secret', secret)):
        statements.append(f"do $$ declare key_id uuid; begin select id into key_id from vault.secrets where name={literal(name)}; "
                          f"if key_id is null then perform vault.create_secret({literal(value)},{literal(name)}); "
                          f"else perform vault.update_secret(key_id,{literal(value)}); end if; end $$;")
    statements += [f"insert into private.policy(singleton,version,terms_url,privacy_url) values(true,{literal(VERSION)},{literal(SITE+'terms/')},{literal(SITE+'privacy/')}) on conflict(singleton) do update set terms_url=excluded.terms_url,privacy_url=excluded.privacy_url;",
                   f"insert into private.policy_versions values({literal(VERSION)}) on conflict do nothing;",
                   "do $$ begin if not exists(select 1 from vault.secrets where name='invite_key_1') or "
                   "(select count(*) from private.streets where (name='池袋' and not review) or (name='審査用の街' and review))<>2 "
                   "then raise exception 'migration preparation missing'; end if; end $$;", 'commit;']
    return '\n'.join(statements)


def set_secrets(ref, url):
    # 再実行時は Vault の値を再利用。段6だけ成功して停止した場合は新しい値で両側を修復する。
    secret = sql("select decrypted_secret from vault.decrypted_secrets where name='maintenance_secret';", url)
    if not secret:
        secret = secrets.token_hex(32)
    if not all(c in '0123456789abcdef' for c in secret):
        raise ValueError('Vault の値の形式を確認してください。')
    confirm('段6: maintenance の秘密を設定します。APNS_* は設定しません。')
    name = None
    try:
        fd, name = tempfile.mkstemp(prefix='maintenance-', suffix='.env', dir=WORK)
        with os.fdopen(fd, 'w') as stream:
            os.fchmod(stream.fileno(), 0o600)
            stream.write(f'MAINTENANCE_SECRET={secret}\nMAINTENANCE_DB_URL={url}\n')
        cli('secrets', 'set', '--remote='+ref, '--yes', '--env-file', name, secrets=(secret, url))
    finally:
        if name:
            Path(name).unlink(missing_ok=True)
    return secret


def dashboard():
    c = config()['auth']
    print('段8: Dashboard で対象 ref と Tokyo (ap-northeast-1) を確認して、次を設定・再確認してください。')
    print('Realtime > Settings > Allow public access: OFF（private のみ）')
    print('Authentication > URL Configuration > Site URL:', SITE)
    print('Authentication > SMTP Settings: Custom SMTP ON')
    for key in ('host', 'port', 'user', 'admin_email', 'sender_name'):
        print(' ', key, '=', SMTP[key])
    print('  Password: Resend API キーを管理画面で入力（ここには表示しません）')
    print('Authentication > Rate Limits > Email sent:', EMAIL_LIMIT, '/ hour')
    print('Authentication > Hooks > Custom Access Token: private.custom_access_token を有効化')
    print('Authentication > Sign In / Providers > Email: コード桁数', c['email']['otp_length'],
          '、期限（秒）', c['email']['otp_expiry'], '、再送間隔', c['email']['max_frequency'], '、両方のメール変更確認 ON')
    print('Authentication > Sessions: JWT expiry', c['jwt_expiry'], '、refresh rotation ON')
    print('匿名ログイン・電話/SMS・MFA: OFF')
    print('Authentication > Email Templates: Confirm signup と Magic Link は code.html、Change Email は change.html。')
    print('  件名と HTML は .build/P-21/production/supabase/config.jsonc と templates/ にあります。')
    print('config diff に出なかった項目も管理画面で照合してください。')
    print('Integrations > Cron: migration が登録した p16-* 6件と p17-signals 1件の active・実行履歴を確認。追加登録は不要。')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--from-step', type=int, choices=range(1, 9), default=1, help='この段から8まで（7は秘密同期のため6も実行）')
    parser.add_argument('--step', type=int, choices=range(1, 9), help='この段だけ（7は6も実行）')
    parser.add_argument('--ref', help='省略時に入力。20文字の英小文字')
    args = parser.parse_args()
    steps = [args.step] if args.step else range(args.from_step, 9)
    if list(steps) == [8]:
        dashboard()
        return
    ref = project_ref(args.ref)
    generate()
    print('対象 ref:', ref, '（地域・新規プロジェクトであることは Dashboard で確認）')
    print('段1: CLI のログイン状態を確認します。未ログインなら backend で npx --no-install supabase login を実行してください。')
    cli('projects', 'list', '--output', 'json')  # 応答には他プロジェクトがあるため表示しない。
    url = secret = None
    for step in steps:
        print(f'段{step}を開始します。')
        if step == 2:
            password = hidden('DB のパスワード')
            confirm('本番専用の作業ディレクトリをこの ref に link します。')
            cli('link', '--project-ref', ref, '--yes', env={'SUPABASE_DB_PASSWORD': password})
            del password
        elif step == 3:
            password = hidden('DB のパスワード')
            env = {'SUPABASE_DB_PASSWORD': password}
            preview(cli('db', 'push', '--remote='+ref, '--dry-run', env=env), (password,))
            confirm('表示した migration を本番に反映します。seed は投入しません。')
            cli('db', 'push', '--remote='+ref, '--yes', env=env)
            del password, env
        elif step == 4:
            key = hidden('Resend の API キー')
            env = {'RESEND_API_KEY': key}
            preview(cli('config', 'diff', '--remote='+ref, env=env), (key,))
            confirm('表示した設定差分を本番へ反映します。秘密項目は非表示です。')
            cli('config', 'push', '--remote='+ref, '--yes', env=env)
            del key, env
        elif step == 5:
            confirm('maintenance を deploy します（verify_jwt=false）。')
            cli('functions', 'deploy', 'maintenance', '--remote='+ref, '--no-verify-jwt', '--yes')
        elif step in (6, 7):
            if url is None:
                url = db_url(ref)
            if secret is None:
                secret = set_secrets(ref, url)
            if step == 7:
                source = ROOT/'backend/supabase/filter_words.local.txt'
                if not source.is_file():
                    raise ValueError('禁止語ファイルがありません。')
                confirm('段7: Vault・規約の版・禁止語を本番に投入し、招待鍵と街を確認します。Cron が Edge を呼び始めます。')
                sql(bootstrap_sql(ref, secret), url)
                # --db-url の値は argv に出さず、stdin から読むモードを使用。
                import subprocess
                result = subprocess.run(['python3', '-B', str(ROOT/'scripts/load-filter-words.py'), '--db-url'],
                                        input=url+'\n', text=True, capture_output=True)
                if result.returncode:
                    preview(result.stderr + result.stdout, (url, secret), diagnostics=True)
                    raise ValueError('禁止語の投入に失敗しました。段7から再開してください。')
        elif step == 8:
            dashboard()
    print('選んだ段が完了しました。Dashboard の確認後、verify.py を実行してください。')


if __name__ == '__main__':
    guarded_main(main)
