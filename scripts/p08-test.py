#!/usr/bin/env python3
"""P-08 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
PEOPLE = [str(uuid.uuid4()) for _ in range(3)]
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
        raise RuntimeError('P-08 SQL 失敗（内容は表示しない）')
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


def prepare():
    return rpc('command_prepare', {'kind': 'sticker_create'})['id']


def clean(result):
    return {k: v for k, v in result.items() if k != 'server_time'}


def raw(op, payload, person=0):
    return request('/rest/v1/rpc/street_api', {'operation': op, 'payload': payload}, TOKENS[person])


C = json.loads(sql('select private.constants();'))
PREFIX = 'P08-' + PEOPLE[0][:8]
# ローカルの公開状態は試験前の値に戻す。
SNAPSHOT = base64.b64encode(sql("select row_to_json(s) from private.streets s where not review;").encode()).decode()
STICKER_SNAPSHOT = base64.b64encode(sql("select coalesce(jsonb_agg(to_jsonb(s)), '[]'::jsonb) from private.stickers s;").encode()).decode()
try:
    for n, uid in enumerate(PEOPLE):
        sql(f"""insert into auth.users(id) values('{uid}');
        insert into auth.sessions(id,user_id) values('{uid}','{uid}');
        insert into private.members(id,operator) values('{uid}',{'true' if n < 2 else 'false'});
        insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version) values('{uid}','試験','{uid}','{uid}/avatar.jpg',now());
        insert into private.street_icons(owner_id,street_id,path,published) select '{uid}',id,'{uid}/icon.jpg',true from private.streets where not review;
        insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());""")
    cmd = prepare()
    body = {'name': PREFIX+' A', 'place': {'lat': 36, 'lon': 139.8333333}, 'reason': 'fixture'}
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        responses = list(pool.map(lambda _: raw('command_execute', {'id': cmd, 'body': body}), range(6)))
    check(all(code == 200 for code, _ in responses), '同じ受付の並行実行')
    check(len({data.get('id') for _, data in responses}) == 1, '並行登録は1件')
    first = clean(responses[0][1])
    check(sql(f"select count(*) from private.operator_log where operator_id='{PEOPLE[0]}';") == '1', '受付の記録は1行だけ')
    check(first['sticker_id'].startswith('DX1-') and len(first['sticker_id']) == C['sticker_id_length']+4 and all(x in '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ' for x in first['sticker_id'][4:]), 'NFC ID の形式')
    check(rpc('command_status', {'id': cmd})['result'] == first, 'status から結果復元')
    check(rpc('command_cancel', {'id': cmd})['result'] == first, '完了後 cancel も結果復元')
    rpc('command_execute', {'id': cmd, 'body': dict(body, name='changed')}, status=409, word='body_mismatch')
    ids = [first['id']]
    for name, lat, lon in [('B',36,139.835),('C',36.002,139.8333333),('D',36.0001,139.8335)]:
        ids.append(rpc('command_execute', {'id': prepare(), 'body': dict(body, name=PREFIX+' '+name, place={'lat':lat,'lon':lon})})['id'])
    for ident in ids:
        rpc('op_sticker_step', {'id':ident,'step':'installed','reason':'fixture'}, status=422, word='invalid_input')
        for step in ['verified_locked', 'installed']:
            rpc('op_sticker_step', {'id':ident,'step':step,'reason':'fixture'})
    log_before = sql('select count(*) from private.operator_log;')
    rpc('op_stickers')
    preview = rpc('op_area_preview', {'ids':ids})['area']
    check(len(preview) == 3, '平面の凸包は内側の点を除く')
    check(sql('select count(*) from private.operator_log;') == log_before, '§10-12 一覧・仮表示は記録なし')
    version = rpc('op_stickers')['area_version'] or 0
    # 別運営の同時公開も版を失わない。
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        responses = list(pool.map(lambda n: raw('op_area_publish', {'ids':ids,'reason':'fixture'}, n), [0,1]))
    check(all(code == 200 for code, _ in responses), '別運営の同時公開')
    check(sorted(data['area_version'] for _, data in responses) == [version+1,version+2], '同時公開で版が1ずつ増える')
    snapshot = clean(rpc('street_get'))
    check(snapshot['area'] == preview, '公開した範囲と仮表示が一致')
    rpc('op_sticker_move', {'id':ids[0], 'place':{'lat':36.004,'lon':139.832},'reason':'fixture'})
    check(clean(rpc('street_get')) == snapshot, '移設後も公開範囲と場所を維持')
    rpc('op_sticker_suspend', {'id':ids[1], 'reason':'fixture'})
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        responses = list(pool.map(lambda n: raw('op_sticker_replace', {'id':ids[1],'reason':'fixture'}, n), [0,1]))
    check(all(code == 200 for code, _ in responses) and len({data.get('id') for _, data in responses}) == 1, '停止から同時交換でも交換先1件')
    check(clean(rpc('street_get')) == snapshot, '停止・交換後も公開範囲を維持')
    rpc('op_area_publish', {'ids':ids,'reason':'fixture'}, status=422, word='invalid_input')
    check(clean(rpc('street_get')) == snapshot, '失敗した公開は範囲・版を維持')
    for op in ['op_stickers','op_sticker_step','op_sticker_move','op_sticker_replace','op_sticker_suspend','op_area_preview','op_area_publish']:
        rpc(op, person=2, status=403, word='operator_required')
    nonop_cmd = rpc('command_prepare', {'kind':'sticker_create'}, person=2)['id']
    rpc('command_execute', {'id':nonop_cmd,'body':body}, person=2, status=403, word='operator_required')
    check(rpc('command_status', {'id':nonop_cmd}, person=2)['completed'] is False, '権限エラーの受付は未完了')
    # 登録結果の再送も運営の印を再検査。
    sql(f"update private.members set operator=false where id='{PEOPLE[0]}';")
    rpc('command_status', {'id':cmd}, status=403, word='operator_required')
    sql(f"update private.members set operator=true where id='{PEOPLE[0]}';")
    for field in ['suspended_at','withdrawn_at']:
        sql(f"update private.members set {field}=now() where id='{PEOPLE[0]}';")
        rpc('street_get', status=403, word='membership_required')
        rpc('op_stickers', status=403, word='membership_required')
        sql(f"update private.members set {field}=null where id='{PEOPLE[0]}';")
    for op in ['street_get','op_stickers']:
        status, _ = request('/rest/v1/rpc/street_api', {'operation':op,'payload':{}})
        check(status == 401, '未ログイン '+op)
    # 入口以外から業務表にはアクセスできない。
    status, _ = request('/rest/v1/stickers?select=*', token=TOKENS[0])
    check(status == 404, 'ステッカー表は REST に公開しない')
finally:
    people = ','.join("'"+uid+"'" for uid in PEOPLE)
    sql(f"""update private.stickers set replacement_id=null where name like '{PREFIX}%';
      delete from private.stickers where name like '{PREFIX}%';
      delete from private.operator_log where operator_id in ({people});
      update private.stickers s set state=r.state,published_place=r.published_place,updated_at=r.updated_at
       from jsonb_populate_recordset(null::private.stickers,convert_from(decode('{STICKER_SNAPSHOT}','base64'),'UTF8')::jsonb) r where s.id=r.id;
      update private.streets s set area_version=r.area_version,area_lat_lon=r.area_lat_lon,area_xy=r.area_xy
       from jsonb_populate_record(null::private.streets,convert_from(decode('{SNAPSHOT}','base64'),'UTF8')::jsonb) r where s.id=r.id;
      delete from private.commands where person_id in ({people});
      delete from private.rate_counters where person_id in ({people});
      delete from private.street_icons where owner_id in ({people});
      delete from private.profiles where id in ({people});
      delete from private.members where id in ({people});
      delete from auth.users where id in ({people});""")
print(f'P-08 HTTP: {COUNT}/{COUNT} 成功')
