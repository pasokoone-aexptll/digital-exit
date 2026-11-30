#!/usr/bin/env python3
"""P-07 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
import base64
import concurrent.futures
import hashlib
import hmac
import json
import subprocess
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STATUS = json.loads(subprocess.check_output(['npx', '--no-install', 'supabase', 'status', '-o', 'json'], cwd=ROOT/'backend', stderr=subprocess.DEVNULL))
assert STATUS['API_URL'] == 'http://127.0.0.1:56321'
COUNT = 0
PEOPLE = [str(uuid.uuid4()) for _ in range(6)]
TOKENS = []


def check(value, label):
    global COUNT
    if not value:
        raise AssertionError(label)
    COUNT += 1
    print(f'ok {COUNT} - {label}', flush=True)


def sql(statement):
    result = subprocess.run(['docker', 'exec', '-i', 'supabase_db_digital-exit', 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'], input=statement, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError('P-07 SQL 失敗（内容は表示しない）')
    return result.stdout.strip()


def b64(value):
    return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip('=')


for uid in PEOPLE:
    signing = b64({'alg': 'HS256', 'typ': 'JWT'})+'.'+b64({'role': 'authenticated', 'sub': uid, 'session_id': uid, 'exp': int(time.time())+600})
    TOKENS.append(signing+'.'+base64.urlsafe_b64encode(hmac.new(STATUS['JWT_SECRET'].encode(), signing.encode(), hashlib.sha256).digest()).decode().rstrip('='))


def request(path, data=None, token=None, method=None, mime='application/json', upsert=False):
    headers = {'apikey': STATUS['ANON_KEY'], 'Content-Type': mime}
    if token:
        headers['Authorization'] = 'Bearer '+token
    if upsert:
        headers['x-upsert'] = 'true'
    payload = data if isinstance(data, bytes) else (None if data is None else json.dumps(data).encode())
    req = urllib.request.Request(STATUS['API_URL']+path, headers=headers, data=payload, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as res:
            raw = res.read()
            return res.status, json.loads(raw or '{}') if 'application/json' in res.headers.get('Content-Type','') else raw
    except urllib.error.HTTPError as err:
        raw = err.read()
        return err.code, json.loads(raw or '{}') if 'application/json' in err.headers.get('Content-Type','') else raw


def rpc(op, payload=None, person=0, status=200, word=None):
    code, result = request('/rest/v1/rpc/street_api', {'operation':op, 'payload': {} if payload is None else payload}, TOKENS[person])
    check(code == status and (word is None or result.get('message') == word), op+' HTTP '+str(status)+((' '+word) if word else ''))
    return result


def execute(cmd, body=None):
    return request('/rest/v1/rpc/street_api', {'operation': 'command_execute', 'payload': {'id': cmd, 'body': body or {}}}, TOKENS[0])


def prepare():
    return rpc('command_prepare', {'kind': 'invite_create'})['id']


C = json.loads(sql('select private.constants();'))
try:
    for uid in PEOPLE:
        sql(f"insert into auth.users(id) values('{uid}'); insert into auth.sessions(id,user_id) values('{uid}','{uid}');")
    for uid in PEOPLE[:2]:
        sql(f"""insert into private.members(id) values('{uid}');
        insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version) values('{uid}','試験','{uid}','{uid}/avatar.jpg',now());
        insert into private.street_icons(owner_id,street_id,path,published) select '{uid}',id,'{uid}/icon.jpg',true from private.streets where not review;
        """)
    for uid in PEOPLE[:5]:
        sql(f"insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());")
    cmd = prepare()
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        responses = list(pool.map(lambda _: execute(cmd), range(6)))
    check(all(code == 200 for code, _ in responses), '同じ受付の同時実行はすべて成功')
    results = [data for _, data in responses]
    check(len({(x['id'], x['code']) for x in results}) == 1, '同じ受付は同じ招待を返す')
    first = results[0]
    check(sql(f"select count(*) from private.invitations where issuer_id='{PEOPLE[0]}';") == '1', '同時実行でも招待は1行')
    check(len(first['code']) == C['invite_length'] and all(c in '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ' for c in first['code']), '§8-1 QR の形')
    check(rpc('invite_list')['current']['code'] == first['code'], '一覧から QR を再構成')
    renewal = rpc('command_execute', {'id': prepare(), 'body': {'id': first['id']}})
    check(renewal['code'] != first['code'], '再発行で中身が変わる')
    check(rpc('command_status', {'id': cmd})['result']['code'] == renewal['code'], '§8-6 受付は今の QR を返す')
    rpc('invite_accept', {'code': first['code']}, 2, 422, 'invalid_input')
    rpc('invite_accept', {'code': renewal['code']}, 5, 403, 'membership_required')
    # 2人が同じ QR を同時に使っても、会員になるのは1人。
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        accepted = list(pool.map(lambda n: request('/rest/v1/rpc/street_api', {'operation': 'invite_accept', 'payload': {'code': renewal['code']}}, TOKENS[n]), [2, 3]))
    check(sorted(code for code, _ in accepted) == [200, 422], '§2-3 同時利用は1人だけ成功')
    check(all(code == 200 or data.get('message') == 'invalid_input' for code, data in accepted), '2人目は invalid_input')
    winner = 2 + next(n for n, (code, _) in enumerate(accepted) if code == 200)
    access = rpc('account_access', person=winner)
    check(access['status'] == 'setup_required' and access['missing'] == ['name', 'avatar', 'street_icon'], '§2-2 会員化後の初期設定')
    rpc('invite_accept', {'code': renewal['code']}, winner)
    rpc('invite_revoke', {'id': first['id']}, status=422, word='invalid_input')
    check(rpc('command_status', {'id': cmd})['result'] == {'id': first['id'], 'state': 'used'}, '使用後の受付には状態だけ')
    # 発行上限の最後の1枠を別々の受付が競う。
    sql(f"update private.invitations set created_at=now()-make_interval(days=>{C['invite_days']})-interval '1 day' where issuer_id='{PEOPLE[0]}'; insert into private.invite_policies(person_id,weekly_limit) values('{PEOPLE[0]}',1);")
    cmds = [prepare() for _ in range(6)]
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        limited = list(pool.map(execute, cmds))
    check(sum(code == 200 for code, _ in limited) == 1, '§8-2 並行発行でも残り1枠だけ成功')
    check(all(code == 200 or (code == 429 and body.get('message') == 'invite_limit') for code, body in limited), '上限超過は invite_limit')
    check(rpc('invite_list')['remaining'] == 0, '上限到達の残数')
    second = next(body for code, body in limited if code == 200)
    failed_cmd = next(cmds[n] for n, (code, _) in enumerate(limited) if code != 200)
    check(rpc('command_status', {'id': failed_cmd})['completed'] is False, '上限エラーは受付未完了')
    rpc('invite_revoke', {'id': second['id']})
    check(rpc('invite_list')['remaining'] == 1, '§8-2 取消で枠が戻る')
    third = rpc('command_execute', {'id': failed_cmd, 'body': {}})
    for state in ['suspended_at', 'withdrawn_at']:
        sql(f"update private.members set {state}=now() where id='{PEOPLE[0]}';")
        rpc('invite_accept', {'code': third['code']}, 4, 422, 'invalid_input')
        sql(f"update private.members set {state}=null where id='{PEOPLE[0]}';")
    rpc('invite_accept', {'code': second['code']}, 4, 422, 'invalid_input')
    sql(f"update private.invitations set expires_at=now()-interval '1 second' where id='{third['id']}';")
    rpc('invite_accept', {'code': third['code']}, 4, 422, 'invalid_input')
    for person in [2, 3, 5]:
        rpc('invite_list', person=person, status=403, word='membership_required')
    rpc('invite_revoke', {'id': third['id']}, 1, 404, 'not_found')
    for code in ['', 'a'*C['invite_length'], 'A'*(C['invite_length']-1), 'A'*(C['invite_length']+1), '!'*C['invite_length']]:
        rpc('invite_accept', {'code': code}, 4, 422, 'invalid_input')
    # 公開の試験文字列から導く合成鍵。実鍵を読み出さず独立した標準ライブラリで照合。
    fixture = b'P-07 public deterministic fixture'
    fixture_key = hashlib.sha256(fixture).digest()
    target = uuid.UUID('07000000-0000-0000-0000-000000000099')
    for generation in [1, 255]:
        for token in [1, 256, 65536, 4294967295]:
            message = b'dx-invite-v1' + bytes([generation]) + target.bytes + token.to_bytes(4, 'big')
            expected = ''
            counter = 0
            while len(expected) < C['invite_length']:
                digest = hmac.new(fixture_key, message + (bytes([counter]) if counter else b''), hashlib.sha256).digest()
                expected += ''.join('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'[x % 36] for x in digest if x < 252)
                counter += 1
            expected = expected[:C['invite_length']]
            output = sql(f"""begin;
              delete from vault.secrets where name='invite_key_{generation}';
              do $$ begin perform vault.create_secret(encode(extensions.digest('P-07 public deterministic fixture','sha256'),'hex'),'invite_key_{generation}'); end $$;
              select private.invite_code('{target}',{generation},{token});
              rollback;""")
            check(expected in output.splitlines(), f'§8-10 独立 HMAC 照合 鍵世代{generation} 中身世代{token}')
    # 16文字では極めてまれな「次の HMAC ブロック」を、試験トランザクションだけ
    # 出力長を延ばして通す。実際の QR の定数は rollback で元に戻す。
    extended_length = C['invite_length'] * 4
    message = b'dx-invite-v1' + bytes([1]) + target.bytes + (1).to_bytes(4, 'big')
    expected = ''
    counter = 0
    rejected = 0
    while len(expected) < extended_length:
        digest = hmac.new(fixture_key, message + (bytes([counter]) if counter else b''), hashlib.sha256).digest()
        rejected += sum(x >= 252 for x in digest)
        expected += ''.join('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'[x % 36] for x in digest if x < 252)
        counter += 1
    output = sql(f"""begin;
      delete from vault.secrets where name='invite_key_1';
      do $$ begin
       perform vault.create_secret(encode(extensions.digest('P-07 public deterministic fixture','sha256'),'hex'),'invite_key_1');
       execute replace(pg_get_functiondef('private.constants()'::regprocedure),'"invite_length":{C['invite_length']}','"invite_length":{extended_length}');
      end $$;
      select private.invite_code('{target}',1,1);
      rollback;""")
    check(counter > 1 and rejected > 0 and expected[:extended_length] in output.splitlines(), '§16 252以上を捨て、末尾の連番で HMAC を継続')
    check(json.loads(sql('select private.constants();')) == C, '試験後の定数を復元')
finally:
    ids = ','.join("'"+uid+"'" for uid in PEOPLE)
    sql(f"""delete from private.invitations where issuer_id in ({ids});
      delete from private.invite_policies where person_id in ({ids});
      delete from private.commands where person_id in ({ids});
      delete from private.rate_counters where person_id in ({ids});
      delete from private.street_icons where owner_id in ({ids});
      delete from private.profiles where id in ({ids});
      delete from private.members where id in ({ids});
      delete from auth.users where id in ({ids});""")
print(f'P-07 HTTP: {COUNT}/{COUNT} 成功')
