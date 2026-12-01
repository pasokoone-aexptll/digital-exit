"""P-21 の端末実行用共通処理。秘密を例外・標準出力へ含めない。"""
import getpass
import importlib.util
import json
import os
from pathlib import Path
import re
import subprocess
import urllib.parse

ROOT = Path(__file__).resolve().parents[2]
WORK = ROOT / '.build/P-21/production'
CLI = ROOT / 'backend/node_modules/.bin/supabase'
VERSION = '2026-12-01'
SITE = 'https://hello.dreamcloud.sh/'
EMAIL_LIMIT = 100
SMTP = dict(enabled=True, host='smtp.resend.com', port=465, user='resend',
            admin_email='no-reply@dreamcloud.sh', sender_name='電信出口',
            **{'pass': 'env(RESEND_API_KEY)'})


def read_jsonc(path):
    # 文字列内の //、カンマは保持する。
    text = re.sub(r'("(?:\\.|[^"\\])*"|//[^\n]*|/\*[\s\S]*?\*/)',
                  lambda m: m[0] if m[0].startswith('"') else '', path.read_text())
    text = re.sub(r'("(?:\\.|[^"\\])*"|,\s*(?=[}\]]))',
                  lambda m: m[0] if m[0].startswith('"') else '', text)
    return json.loads(text)


def config():
    source = read_jsonc(ROOT / 'backend/supabase/config.jsonc')
    auth = source['auth']
    auth['site_url'] = SITE
    auth['additional_redirect_urls'] = []
    auth['rate_limit']['email_sent'] = EMAIL_LIMIT
    auth['email']['smtp'] = SMTP.copy()
    return {'project_id': source['project_id'], 'auth': auth,
            'functions': source['functions']}


def generate():
    import shutil
    target = WORK / 'supabase'
    target.mkdir(parents=True, exist_ok=True)
    os.chmod(WORK, 0o700)
    (target / 'config.jsonc').write_text(json.dumps(config(), ensure_ascii=False, indent=2)+'\n')
    for name in ('templates', 'migrations', 'functions'):
        shutil.copytree(ROOT / 'backend/supabase' / name, target / name,
                        dirs_exist_ok=True, ignore=shutil.ignore_patterns('.env', '.env.*'))
    return WORK


def confirm(message):
    if input(message + ' 続ける場合は「はい」: ') != 'はい':
        raise ValueError('操作を中止しました。')


def hidden(prompt):
    # 非端末で getpass が echo 付き stdin へ落ちるのを防ぐ。
    import warnings
    with warnings.catch_warnings():
        warnings.simplefilter('error', getpass.GetPassWarning)
        value = getpass.getpass(prompt + ': ')
    if not value or any(c in value for c in '\r\n\x00'):
        raise ValueError('秘密の入力が空または不正です。')
    return value


def project_ref(value=None):
    value = value or input('東京の新しいプロジェクト ref: ').strip()
    if not re.fullmatch('[a-z]{20}', value):
        raise ValueError('ref は20文字の英小文字で指定してください。')
    return value


def cli(*args, env=None):
    child = os.environ.copy()
    child.pop('SUPABASE_YES', None)
    child.pop('SUPABASE_DEBUG', None)
    if env:
        child.update(env)
    result = subprocess.run([str(CLI), '--workdir', str(WORK), *args],
                            env=child, text=True, capture_output=True)
    if result.returncode:
        raise ValueError('Supabase CLI が失敗しました。段と入力・権限・接続を確認してください（出力は非表示）。')
    return result.stdout if '--output' in args else result.stdout + result.stderr


def preview(output, secrets=()):
    # diff は旧 SMTP のパスワードを含む可能性があるため、秘密項目の行を隠す。
    for value in secrets:
        output = output.replace(value, '[非表示]')
    output = re.sub(r'(?im)^.*(?:password|smtp_pass|"pass"|secret|token|api_key|postgres(?:ql)?://).*(?:\n|$)',
                    '[秘密に関わる行は非表示]\n', output)
    output = re.sub(r'[A-Za-z0-9_.+%-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
                    lambda m: m[0] if m[0] == SMTP['admin_email'] else '[メールアドレス非表示]', output)
    print(output)


def db_url(ref):
    value = hidden('Dashboard > Connect > Direct connection の URI（パスワード入力済み）')
    parsed = urllib.parse.urlsplit(value)
    if (parsed.scheme not in ('postgres', 'postgresql') or
            parsed.hostname != f'db.{ref}.supabase.co' or parsed.port not in (None, 5432) or
            parsed.username != 'postgres' or not parsed.password or parsed.path != '/postgres' or
            parsed.query or parsed.fragment):
        raise ValueError('選んだ ref の Direct connection URI を指定してください（query 不可）。')
    # dotenv が $ や # を展開・解釈しない形にする。接続先は検査済みの値だけで再構成。
    password = urllib.parse.quote(urllib.parse.unquote(parsed.password), safe='')
    return f'{parsed.scheme}://postgres:{password}@{parsed.hostname}:5432/postgres?sslmode=require'


def loader_module():
    spec = importlib.util.spec_from_file_location('filter_loader', ROOT/'scripts/load-filter-words.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def sql(statement, url=None):
    return loader_module().database_sql(statement, url)


def literal(value):
    return "'" + value.replace("'", "''") + "'"


def guarded_main(fn):
    import signal
    def interrupted(signum, frame):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM, interrupted)
    try:
        fn()
    except (Exception, KeyboardInterrupt):
        # 外部プロセス・HTTP の例外には秘密や応答本文が含まれ得る。
        print('中止しました。入力・接続・設定と実行中の段を確認してください。秘密と例外の詳細は表示しません。')
        raise SystemExit(1)
