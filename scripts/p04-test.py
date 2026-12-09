#!/usr/bin/env python3
"""P-04 ローカル HTTP 試験。秘密とメール内容はメモリ内だけで扱う。"""
import base64
import hashlib
import hmac
import json
import re
import secrets
import subprocess
import time
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STATUS = json.loads(subprocess.check_output(
    ['npx', '--no-install', 'supabase', 'status', '-o', 'json'], cwd=ROOT/'backend', stderr=subprocess.DEVNULL))
assert STATUS['API_URL'] == 'http://127.0.0.1:56321', 'ローカル限定'
BASE = STATUS['API_URL']
COUNT = 0
USERS = []
MAIL_IDS = []


def check(condition, label):
    global COUNT
    if not condition:
        raise AssertionError(label)  # 応答・秘密を出さない。
    COUNT += 1
    print(f'ok {COUNT} - {label}', flush=True)


def sql(statement):
    result = subprocess.run(['docker', 'exec', '-i', 'supabase_db_digital-exit', 'psql',
                             '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'],
                            input=statement, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError('ローカル DB 試験の SQL が失敗（内容は表示しない）')
    return result.stdout.strip()


def request(path, data=None, token=None, method=None, admin=False):
    headers = {'apikey': STATUS['ANON_KEY'], 'Content-Type': 'application/json'}
    if admin:
        headers['apikey'] = STATUS['SERVICE_ROLE_KEY']
        headers['Authorization'] = 'Bearer ' + STATUS['SERVICE_ROLE_KEY']
    elif token:
        headers['Authorization'] = 'Bearer ' + token
    req = urllib.request.Request(BASE+path, headers=headers,
                                 data=None if data is None else json.dumps(data).encode(), method=method)
    try:
        with urllib.request.urlopen(req, timeout=20) as res:
            return res.status, json.loads(res.read() or '{}')
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or '{}')


def mail_request(path, method=None, data=None):
    with urllib.request.urlopen(urllib.request.Request('http://127.0.0.1:56324'+path, method=method, data=None if data is None else json.dumps(data).encode(), headers={'Content-Type':'application/json'}), timeout=10) as res:
        raw = res.read()
        return json.loads(raw) if raw and 'application/json' in res.headers.get('Content-Type', '') else {}


def otp_login(expired=False):
    email = 'p04-'+secrets.token_hex(10)+'@example.invalid'
    status, _ = request('/auth/v1/otp', {'email': email, 'create_user': True})
    check(status == 200, 'OTP の送信')
    message = None
    for _ in range(50):
        messages = mail_request('/api/v1/messages').get('messages', [])
        for item in messages:
            if any(recipient.get('Address') == email for recipient in item.get('To', [])):
                message = mail_request('/api/v1/message/'+item['ID'])
                MAIL_IDS.append(item['ID'])
                break
        if message:
            break
        time.sleep(.1)
    check(message is not None, '手元のメールの受信')
    status, _ = request('/auth/v1/otp', {'email': email, 'create_user': True})
    check(status == 429, 'コード再送の間隔内は拒否')
    text = message.get('Text', '') or message.get('HTML', '')
    code = re.search(r'(?<!\d)\d{'+str(AUTH['otp_length'])+r'}(?!\d)', text)
    check(code is not None, '設定した桁数のコード')
    check(message['Subject'] == '電信出口の確認コード'
          and 'アプリに次の確認コードを入力してください。' in text
          and 'このコードを他の人に渡さないでください。' in text, 'txt.mail.code の件名と本文')
    if expired:
        uid = sql("select id from auth.users where email='"+email+"';")
        USERS.append(uid)
        sql("update auth.users set confirmation_sent_at=now()-make_interval(secs => "+str(AUTH['otp_expiry'])+")+interval '-1 second' where id='"+uid+"';")
    status, session = request('/auth/v1/verify', {'email': email, 'token': code.group(), 'type': 'email'})
    if expired:
        check(status == 403 and 'access_token' not in session, '有効時間を過ぎた OTP は拒否')
        return email, None
    check(status == 200 and 'access_token' in session, 'OTP でログイン')
    USERS.append(session['user']['id'])
    return email, session


def rpc(op, payload, token, expected=200, error=None):
    status, body = request('/rest/v1/rpc/street_api', {'operation': op, 'payload': payload}, token)
    check(status == expected and (error is None or body.get('message') == error), op+' HTTP '+str(expected)+((' '+error) if error else ''))
    if expected == 200:
        check(re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d\.\d{3}Z', body.get('server_time', '')) is not None, op+' UTC ミリ秒')
    return body


def check_email_change_expiry(email, token, uid):
    new_email = 'p04-change-'+secrets.token_hex(10)+'@example.com'
    status, _ = request('/auth/v1/user', {'email': new_email}, token, 'PUT')
    check(status == 200, '§2-14 メール変更のコードを送る')
    codes = {}
    for _ in range(50):
        for item in mail_request('/api/v1/messages').get('messages', []):
            if item['ID'] in MAIL_IDS:
                continue
            for recipient in item.get('To', []):
                address = recipient.get('Address')
                if address not in (email, new_email) or address in codes:
                    continue
                message = mail_request('/api/v1/message/'+item['ID'])
                MAIL_IDS.append(item['ID'])
                code = re.search(r'\b[0-9]{'+str(AUTH['otp_length'])+r'}\b', message.get('Text', ''))
                if code:
                    codes[address] = code.group()
        if len(codes) == 2:
            break
        time.sleep(.1)
    check(len(codes) == 2, '§2-14 メール変更の両方のコードを受け取る')
    status, _ = request('/auth/v1/verify', {'type': 'email_change', 'email': email, 'token': codes[email]})
    check(status == 200, '§2-14 今のメールのコードを確認する')
    sql(f"update auth.users set email_change_sent_at=now()-make_interval(secs=>{AUTH['otp_expiry'] + 1}) where id='{uid}';")
    status, _ = request('/auth/v1/verify', {'type': 'email_change', 'email': new_email, 'token': codes[new_email]})
    check(status == 403, '§2-14 期限を過ぎた残りの変更コードを拒否する')
    status, user = request('/auth/v1/user', token=token, method='GET')
    check(status == 200 and user['email'] == email, '§2-14 期限切れの確認でメールアドレスは変わらない')


CONSTANTS = json.loads(sql('select private.constants();'))
# Auth の数の正本は CLI 設定。テスト側には数を書き写さない。
CONFIG = (ROOT/'backend/supabase/config.jsonc').read_text()
def setting(name):
    return json.loads(re.search(r'^\s*"'+name+r'":\s*("[^"]*"|true|false|[0-9]+)', CONFIG, re.M).group(1))
AUTH = {key: setting(key) for key in ['otp_length', 'otp_expiry', 'jwt_expiry', 'max_frequency']}
OPS = ['time', 'account_access', 'policy_get', 'consent_accept', 'consent_decline', 'invite_accept']
try:
    for op in OPS:
        rpc(op, {}, None, 401, 'unauthorized')
    status, _ = request('/rest/v1/rpc/street_api', {'operation': 'time', 'payload': {}}, 'broken')
    check(status == 401, '壊れた JWT は入口より前で HTTP 401')
    # 署名は正しいが期限切れのローカル JWT。鍵は status からメモリ内だけで使う。
    def b64(value):
        return base64.urlsafe_b64encode(value).decode().rstrip('=')
    header = b64(json.dumps({'alg':'HS256','typ':'JWT'}).encode())
    claims = b64(json.dumps({'role':'authenticated','exp':int(time.time())-1}).encode())
    signing = header+'.'+claims
    expired = signing+'.'+b64(hmac.new(STATUS['JWT_SECRET'].encode(),signing.encode(),hashlib.sha256).digest())
    status, _ = request('/rest/v1/rpc/street_api', {'operation':'time','payload':{}}, expired)
    check(status == 401, '期限切れ JWT は入口より前で HTTP 401')
    email, session = otp_login()
    token = session['access_token']
    uid = session['user']['id']
    check(session['expires_in'] == AUTH['jwt_expiry'], 'アクセストークン有効時間')
    access = rpc('account_access', {}, token)
    check(access['status'] == 'unregistered' and not access['consented'], '§2-1 新規ログインは未登録')
    rpc('time', {}, token)
    policy = rpc('policy_get', {}, token)
    check(policy['version'] == 'local-dev', 'ローカル seed')
    code = 'A'*CONSTANTS['invite_length']
    rpc('invite_accept', {'code': code}, token, 403, 'membership_required')
    consent = {'age_band': '18_plus', 'guardian_declared': False, 'policy_version': policy['version'], 'terms_accepted': True}
    rpc('consent_accept', {**consent, 'age_band': '13_17'}, token, 422, 'invalid_input')
    rpc('consent_accept', {**consent, 'policy_version': 'old'}, token, 409, 'version_conflict')
    for key, wrong in [('age_band', None), ('guardian_declared', 'true'), ('policy_version', None), ('terms_accepted', 'true')]:
        rpc('consent_accept', {**consent, key: wrong}, token, 422, 'invalid_input')
    rpc('consent_accept', consent, token)
    check(rpc('account_access', {}, token)['consented'], '§2-12 未登録でも同意済み')
    for invalid in [code.lower(), code[:-1], code+'A', code[:-1]+'!', None, 1, []]:
        rpc('invite_accept', {'code': invalid}, token, 422, 'invalid_input')
    rpc('invite_accept', {'code': code}, token, 422, 'invalid_input')
    for op in OPS:
        for bad in [None, [], False, {'unknown': True}]:
            rpc(op, bad, token, 422, 'invalid_input')
    rpc('time', {'x': '😀'*CONSTANTS['payload_bytes']}, token, 422, 'invalid_input')
    rpc('not_implemented', {}, token, 422, 'invalid_input')
    # 予期しない DB エラーは本文を出さず request_failed に変換。
    sql('delete from private.policy;')
    try:
        rpc('policy_get', {}, token, 503, 'request_failed')
    finally:
        sql((ROOT/'backend/supabase/seed.sql').read_text())
    # テーブル／内部関数は公開スキーマにない。HTTP の各動詞も通らない。
    for table in ['members','consents','filter_words','policy','streets','profiles','street_icons','restrictions']:
        for method in ['GET','POST','PATCH','DELETE']:
            status, _ = request('/rest/v1/'+table, {} if method in ['POST','PATCH'] else None, token, method)
            check(status == 404, table+' 直接 '+method+' 不可')
    status, _ = request('/rest/v1/rpc/custom_access_token', {'event': {}}, token)
    check(status == 404, 'Auth hook をアプリから呼べない')
    # B1: OTP ユーザーが自分にパスワードを設定してもトークンは出ない。
    password = secrets.token_urlsafe(32)
    status, _ = request('/auth/v1/user', {'password': password}, token, 'PUT')
    check(status == 200, 'B1 普通の人が自分にパスワードを設定')
    status, denied = request('/auth/v1/token?grant_type=password', {'email': email, 'password': password})
    check(status == 403 and 'access_token' not in denied, 'B1 普通の人は password で入れない')
    sql("insert into private.members(id,review) values ('"+uid+"',true);")
    status, review_session = request('/auth/v1/token?grant_type=password', {'email': email, 'password': password})
    check(status == 200 and 'access_token' in review_session, 'B1 審査用の印があれば password で入れる')
    sql("update private.members set review=false where id='"+uid+"';")
    status, refreshed = request('/auth/v1/token?grant_type=refresh_token', {'refresh_token': session['refresh_token']})
    check(status == 200 and 'access_token' in refreshed, 'B1 token_refresh は通る')
    check(refreshed.get('refresh_token') != session['refresh_token'], 'リフレッシュトークンの入れ替え')
    token = refreshed['access_token']
    rpc('invite_accept', {'code': code}, token)
    rpc('consent_decline', {}, token, 403, 'membership_required')
    # hook が実行不能のときの実測。必ず権限を戻す。
    sql('revoke execute on function private.custom_access_token(jsonb) from supabase_auth_admin;')
    try:
        status, failed = request('/auth/v1/token?grant_type=refresh_token', {'refresh_token': refreshed['refresh_token']})
        check(status == 500 and 'access_token' not in failed, 'B1 hook 実行失敗は HTTP 500、トークンなし')
    finally:
        sql('grant execute on function private.custom_access_token(jsonb) to supabase_auth_admin;')
    # 辞退は会員でない人。Auth・同意・セッションの削除まで確認。
    _, declining = otp_login()
    dt = declining['access_token']; did = declining['user']['id']
    rpc('consent_accept', consent, dt)
    rpc('consent_decline', {}, dt)
    check(sql("select not exists(select 1 from auth.users where id='"+did+"') and not exists(select 1 from private.consents where id='"+did+"');") == 't', '§2-10 Auth と同意が消える')
    rpc('time', {}, dt, 401, 'unauthorized')
    otp_login(expired=True)
    check_email_change_expiry(email, token, uid)
    # セッションをログアウトで失効させ、署名は有効な JWT の拒否を確認。
    status, _ = request('/auth/v1/logout?scope=local', {}, token)
    check(status == 204, 'Auth local logout')
    rpc('time', {}, token, 401, 'unauthorized')
finally:
    # テストで作った人とメールだけを消す。秘密を標準出力へ出さない。
    for uid in USERS:
        sql("delete from private.members where id='"+uid+"'; delete from auth.users where id='"+uid+"';")
    for mid in MAIL_IDS:
        mail_request('/api/v1/messages', 'DELETE', {'IDs': [mid]})
print(f'P-04 HTTP: {COUNT}/{COUNT} 成功')
