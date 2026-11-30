#!/usr/bin/env python3
"""P-13 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
PEOPLE = [str(uuid.uuid4()) for _ in range(4)]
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
        raise RuntimeError('P-13 SQL 失敗（内容は表示しない）')
    return result.stdout.strip()


def b64(value):
    return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip('=')


SESSIONS = PEOPLE
for uid, sid in zip(PEOPLE, SESSIONS):
    signing = b64({'alg': 'HS256', 'typ': 'JWT'})+'.'+b64({'role': 'authenticated', 'sub': uid, 'session_id': sid, 'exp': int(time.time())+600})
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


def clean(result):
    return {k: v for k, v in result.items() if k != 'server_time'}


def raw(op, payload, person=0):
    return request('/rest/v1/rpc/street_api', {'operation': op, 'payload': payload}, TOKENS[person])


C = json.loads(sql('select private.constants();'))
STREETS = json.loads(sql('select json_agg(s) from private.streets s;'))
STREET = next(s['id'] for s in STREETS if not s['review'])
REVIEW = next(s['id'] for s in STREETS if s['review'])

def prepare(kind, person=0):
    return rpc('command_prepare', {'kind':kind}, person)['id']

def execute(command, body, person=0, status=200, word=None):
    return rpc('command_execute', {'id':command,'body':body}, person, status, word)

def command(kind, body, person=0):
    return execute(prepare(kind,person),body,person)

try:
    for n, uid in enumerate(PEOPLE):
        street = REVIEW if n == 3 else STREET
        sql(f"""insert into auth.users(id) values('{uid}');
        insert into auth.sessions(id,user_id) values('{uid}','{uid}');
        insert into private.members(id,review) values('{uid}',{'true' if n == 3 else 'false'});
        insert into private.profiles(id,name,name_normalized,avatar_path) values('{uid}','試験','{uid}','{uid}/avatar.jpg');
        insert into private.street_icons(owner_id,street_id,path,published,published_at) values('{uid}','{street}','{uid}/icon.jpg',true,now());
        insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());""")
    # HTTP の入力値も一覧に照らして、禁止語に当たらない合成文を選ぶ。
    body = None
    for _ in range(100):
        candidate = str(uuid.uuid4())
        if sql("select private.content_blocked('"+candidate+"');") == 'f':
            body = candidate
            break
    check(body is not None, '試験用本文を用意')
    payload = {'body': body, 'mentions': []}
    cid = prepare('chat_send')
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        answers = list(pool.map(lambda _: raw('command_execute', {'id': cid, 'body': payload}), range(2)))
    check(all(code == 200 for code, _ in answers), '同じ受付を並行実行')
    check(answers[0][1]['id'] == answers[1][1]['id'], '並行再送は同じ投稿')
    mid = answers[0][1]['id']
    check(sql(f"select count(*) from private.messages where author_id='{PEOPLE[0]}';") == '1', '投稿は1つだけ')
    check(rpc('chat_list')['messages'][0]['id'] == mid, 'HTTP一覧に投稿')
    check(rpc('chat_levels', {'author_ids': [PEOPLE[0]]})['levels'][0]['level_since'] is None, '街の外のレベル')
    rpc('chat_delete', {'id': mid}, 1, status=404, word='not_found')
    check(rpc('chat_list', person=3)['messages'] == [], '審査への投稿漏れなし')
    check(rpc('member_search', {'query': '試'}, 3)['people'] == [], '審査への候補漏れなし')
    check(len(rpc('member_search', {'query': ''}, 1)['people']) == 1, '空検索は最近の投稿者')
    rpc('chat_delete', {'id': mid})
    check(rpc('command_status', {'id': cid})['result'] == {'id': mid, 'deleted': True}, '削除後の結果再構成')
    execute(cid, payload)
    execute(cid, payload | {'body': body+'x'}, status=409, word='body_mismatch')
    # 別々の受付を同時に送っても短時間の上限を超えない（削除した1件も数える）。
    commands = [prepare('chat_send') for _ in range(C['chat_short_limit'])]
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(commands)) as pool:
        results = list(pool.map(lambda command: raw('command_execute', {'id': command, 'body': payload}), commands))
    check(sum(code == 200 for code, _ in results) == C['chat_short_limit']-1, '並行送信でも上限まで')
    check(sum(code == 429 and result['message'] == 'rate_limited' for code, result in results) == 1, '超過した送信はrate_limited')
    sql(f"update private.messages set created_at=now()-make_interval(secs=>{C['chat_long_seconds']}+1) where author_id='{PEOPLE[0]}';")
    name = body[:8]
    sql(f"update private.profiles set name='{name}',name_normalized='{name}' where id='{PEOPLE[1]}';")
    mention = {'body': '@'+name, 'mentions': [PEOPLE[1]]}
    commands = [prepare('chat_send') for _ in range(2)]
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        results = list(pool.map(lambda command: raw('command_execute', {'id': command, 'body': mention}), commands))
    check(all(code == 200 for code, _ in results), '並行メンションは両方保存')
    check(sql(f"select count(*) from private.notifications where recipient_id='{PEOPLE[1]}' and kind='mention';") == '1', '並行でも同じ組の通知は1件')
    check(sql(f"select count(*) from private.push_pending() o join private.notifications n on n.id=o.notification_id where n.recipient_id='{PEOPLE[1]}';") == '1', '並行でもPush待ちは1件')
    for op, value in [('chat_list', {}), ('chat_levels', {'author_ids': []}), ('chat_delete', {'id': mid}), ('member_search', {'query': ''})]:
        check(request('/rest/v1/rpc/street_api', {'operation': op, 'payload': value})[0] == 401, op+' 未ログイン')
        rpc(op, value | {'extra': True}, status=422, word='invalid_input')
        for column in ('suspended_at', 'withdrawn_at'):
            sql(f"update private.members set {column}=now() where id='{PEOPLE[0]}';")
            rpc(op, value, status=403, word='membership_required')
            sql(f"update private.members set {column}=null where id='{PEOPLE[0]}';")
    for table in ('messages', 'mention_notices'):
        for method in ('GET', 'POST', 'PATCH', 'DELETE'):
            check(request('/rest/v1/'+table, None if method=='GET' else {}, TOKENS[0], method)[0] == 404, table+' '+method+' 非公開')
finally:
    ids=','.join("'"+p+"'" for p in PEOPLE)
    sql(f"""delete from private.push_outbox where notification_id in (select id from private.notifications where recipient_id in ({ids}));
    delete from private.notifications where recipient_id in ({ids});
    delete from private.mention_notices where sender_id in ({ids}) or recipient_id in ({ids});
    delete from private.messages where author_id in ({ids});
    delete from private.attendances where person_id in ({ids});
    delete from private.commands where person_id in ({ids});
    delete from private.rate_counters where person_id in ({ids});
    delete from private.pins where host_id in ({ids});
    delete from private.pin_daily_counts where person_id in ({ids});
    delete from private.street_icons where owner_id in ({ids});
    delete from private.profiles where id in ({ids});
    delete from private.members where id in ({ids});
    delete from auth.sessions where user_id in ({ids});
    delete from auth.users where id in ({ids});""")
print(f'P-13 HTTP {COUNT}/{COUNT} 成功')
