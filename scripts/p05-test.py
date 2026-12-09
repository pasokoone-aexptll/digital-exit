#!/usr/bin/env python3
"""P-05 ローカル HTTP・並行実行試験。試験用処理は finally で撤去する。"""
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
STATUS = json.loads(subprocess.check_output(
    ['npx', '--no-install', 'supabase', 'status', '-o', 'json'], cwd=ROOT/'backend', stderr=subprocess.DEVNULL))
assert STATUS['API_URL'] == 'http://127.0.0.1:56321'
COUNT = 0
UID = str(uuid.uuid4())
SID = str(uuid.uuid4())
OPS = ['command_prepare', 'command_execute', 'command_status', 'command_cancel']


def check(condition, label):
    global COUNT
    if not condition:
        raise AssertionError(label)
    COUNT += 1
    print(f'ok {COUNT} - {label}', flush=True)


def sql(statement):
    p = subprocess.run(['docker', 'exec', '-i', 'supabase_db_digital-exit', 'psql',
                        '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'],
                       input=statement, text=True, capture_output=True)
    if p.returncode:
        raise RuntimeError('P-05 SQL 失敗（内容は表示しない）')
    return p.stdout.strip()


def b64(value):
    return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip('=')


signing = b64({'alg': 'HS256', 'typ': 'JWT'})+'.'+b64(
    {'role': 'authenticated', 'sub': UID, 'session_id': SID, 'exp': int(time.time())+600})
TOKEN = signing+'.'+base64.urlsafe_b64encode(hmac.new(
    STATUS['JWT_SECRET'].encode(), signing.encode(), hashlib.sha256).digest()).decode().rstrip('=')


def request(path, data=None, token=TOKEN, method=None):
    headers = {'apikey': STATUS['ANON_KEY'], 'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = 'Bearer '+token
    req = urllib.request.Request(STATUS['API_URL']+path, headers=headers,
                                 data=None if data is None else json.dumps(data).encode(), method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as res:
            return res.status, json.loads(res.read() or '{}')
    except urllib.error.HTTPError as error:
        return error.code, json.loads(error.read() or '{}')


def rpc(op, payload, token=TOKEN):
    return request('/rest/v1/rpc/street_api', {'operation': op, 'payload': payload}, token)


def expect(op, payload, status=200, word=None, token=TOKEN):
    code, body = rpc(op, payload, token)
    check(code == status and (word is None or body.get('message') == word), op+' HTTP '+str(status)+((' '+word) if word else ''))
    return body


original = sql("select pg_get_functiondef('private.command_handlers()'::regprocedure);")
constants = json.loads(sql('select private.constants();'))
try:
    sql(f"insert into auth.users(id) values('{UID}'); insert into auth.sessions(id,user_id) values('{SID}','{UID}');")
    for op in OPS:
        expect(op, {}, 401, 'unauthorized', None)
        expect(op, {}, 403, 'membership_required')
    sql(f"""
      insert into private.members(id) values('{UID}');
      insert into private.consents values('{UID}','18_plus',false,(select version from private.policy),now());
      insert into private.profiles(id,name,avatar_path) values('{UID}','{UID}','fixture/avatar.jpg');
      insert into private.street_icons(owner_id,street_id,path,published)
       select '{UID}',id,'fixture/icon.jpg',true from private.streets where not review;
    """)
    for op in OPS:
        for bad in [None, [], {'unknown': True}, {'x': '😀'*constants['payload_bytes']}]:
            expect(op, bad, 422, 'invalid_input')
    for table in ['commands', 'rate_counters']:
        for method in ['GET', 'POST', 'PATCH', 'DELETE']:
            status, _ = request('/rest/v1/'+table, {} if method in ['POST', 'PATCH'] else None, method=method)
            check(status == 404, table+' 直接 '+method+' 拒否')
    receipt = expect('command_prepare', {'kind': 'pin_create'})
    payload = {'id': receipt['id'], 'body': {}}
    unregistered = expect('command_prepare', {'kind': 'chat_send'})
    # 並行する実行が同じ結果に収束することを実 HTTP 接続で確認する。
    sql("""
      create table private.p05_effects(id uuid primary key default gen_random_uuid());
      create function private.p05_execute(person uuid, body jsonb) returns uuid
      language plpgsql security definer set search_path='' as $$
      declare result uuid; begin
       perform pg_catalog.pg_sleep(0.05);
       insert into private.p05_effects default values returning id into result;
       return result;
      end $$;
      create function private.p05_result(person uuid, result uuid) returns jsonb
      language sql security definer set search_path='' as $$ select pg_catalog.jsonb_build_object('id',result); $$;
      create or replace function private.command_handlers()
      returns table(kind text,execute_function regproc,result_function regproc)
      language sql immutable security definer set search_path='' as $$
       select k,case when k='pin_create' then 'private.p05_execute'::regproc end,
       case when k='pin_create' then 'private.p05_result'::regproc end
       from unnest(array['invite_create','chat_send','pin_create','pin_edit','pin_delete','pin_attend','sticker_create']) k;
      $$;
    """)
    # chat_send の実装有無に依存せず、試験用の未登録ハンドラーを確かめる。
    expect('command_execute', {'id': unregistered['id'], 'body': {}}, 503, 'request_failed')
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(lambda _: rpc('command_execute', payload), range(8)))
    check(all(code == 200 for code, _ in results), '並行する execute はすべて成功')
    check(len({body['id'] for _, body in results}) == 1, '並行再送の結果 ID は1つ')
    check(sql('select count(*) from private.p05_effects;') == '1', '並行実行の副作用は1回')
    expect('command_execute', {**payload, 'body': {'different': True}}, 409, 'body_mismatch')
    result = expect('command_status', {'id': receipt['id']})
    check(result['completed'] and result['result']['id'] == results[0][1]['id'], 'status の結果')
    result = expect('command_cancel', {'id': receipt['id']})
    check(result['completed'] and result['result']['id'] == results[0][1]['id'], '完了後 cancel の結果')
    cancel = expect('command_prepare', {'kind': 'pin_create'})
    expect('command_cancel', {'id': cancel['id']})
    expect('command_execute', {'id': cancel['id'], 'body': {}}, 409, 'attempt_expired')
    # 回数の残り1枠に同時アクセスする。
    sql(f"""delete from private.rate_counters where person_id='{UID}';
      insert into private.rate_counters select '{UID}','command_prepare',clock_timestamp()
      from generate_series(1,{constants['command_rate_limit']-1});""")
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(lambda _: rpc('command_prepare', {'kind': 'chat_send'}), range(8)))
    check(sum(code == 200 for code, _ in results) == 1, '並行受付で上限の残り1枠だけ成功')
    check(all(code == 200 or (code == 429 and body.get('message') == 'rate_limited') for code, body in results), '上限超過は HTTP 429 rate_limited')
finally:
    sql(original)
    sql(f"""
      drop function if exists private.p05_execute(uuid,jsonb);
      drop function if exists private.p05_result(uuid,uuid);
      drop table if exists private.p05_effects;
      delete from private.commands where person_id='{UID}';
      delete from private.rate_counters where person_id='{UID}';
      delete from private.street_icons where owner_id='{UID}';
      delete from private.profiles where id='{UID}';
      delete from private.members where id='{UID}';
      delete from auth.users where id='{UID}';
    """)
check(sql("select pg_get_functiondef('private.command_handlers()'::regprocedure);") == original, '試験用処理の登録を撤去')
print(f'P-05 HTTP: {COUNT}/{COUNT} 成功')
