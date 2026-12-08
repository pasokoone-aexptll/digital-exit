#!/usr/bin/env python3
"""P-12 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
        raise RuntimeError('P-12 SQL 失敗（内容は表示しない）')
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
    check(rpc('notification_list')['items']==[], '初期の空一覧')
    pin=str(uuid.uuid4())
    sql(f"""insert into private.pins(id,host_id,street_id,body,place,recruiting,capacity,expires_at)
    values('{pin}','{PEOPLE[0]}','{STREET}','試験','{{"lat":36,"lon":139.833333333333}}',true,3,now()+interval '1 hour');""")
    target={'id':pin}
    command('pin_attend',target|{'action':'join'},1)
    joined=rpc('notification_list')['items']
    check(len(joined)==1 and joined[0]['kind']=='pin_joined' and joined[0]['actor']['id']==PEOPLE[1],'参加はホストに通知')
    nid=joined[0]['id']
    check(sql(f"select count(*) from private.push_pending() where notification_id='{nid}';")=='1','参加のPush記録')
    command('pin_attend',target|{'action':'arrive'},1)
    check(len(rpc('notification_list')['items'])==1,'到着は通知しない')
    command('pin_attend',target|{'action':'leave'},1)
    check(len(rpc('notification_list')['items'])==1,'取り消しは通知しない')
    command('pin_attend',target|{'action':'join'},1)
    command('pin_edit',target|{'version':1,'body':'変更の本文'})
    before=rpc('notification_list',person=1)['items'][0]
    command('pin_edit',target|{'version':2,'body':'再変更の本文'})
    changed=rpc('notification_list',person=1)['items']
    check(len(changed)==1 and changed[0]['id']!=before['id'] and changed[0]['pin_body']=='再変更の本文','PIN編集で通知と本文を置換')
    changed_id=changed[0]['id']
    check(sql(f"select count(*) from private.push_pending() o join private.notifications n on n.id=o.notification_id where n.recipient_id='{PEOPLE[1]}';")=='1','置換後のPush候補は1件')
    command('pin_edit',target|{'version':3,'body':'再変更の本文'})
    check(rpc('notification_list',person=1)['items'][0]['id']==changed_id,'同値編集は通知を増やさない')
    command('pin_edit',target|{'version':4,'capacity':1})
    kinds=[n['kind'] for n in rpc('notification_list',person=1)['items']]
    check(kinds==['pin_removed','pin_changed'],'定員で外れた人にはremovedだけ追加')
    command('pin_edit',target|{'version':5,'capacity':3})
    command('pin_attend',target|{'action':'join'},1)
    command('pin_edit',target|{'version':6,'recruiting':False})
    check(rpc('notification_list',person=1)['items'][0]['kind']=='pin_ended','募集終了の通知')
    command('pin_edit',target|{'version':7,'recruiting':True})
    command('pin_attend',target|{'action':'join'},1)
    command('pin_delete',target)
    notices=rpc('notification_list',person=1)['items']
    check(notices[0]['kind']=='pin_deleted' and all(n['pin_body'] is None for n in notices),'削除後は全通知の本文がnull')
    # 同じ了解を並行して送る。本人以外には変更させない。
    rpc('notification_ack',{'id':nid},1,status=404,word='not_found')
    check(sql(f"select count(*) from private.push_pending() where notification_id='{nid}';")=='1','他人の了解でPush候補は変わらない')
    check(sql(f"select acknowledged_at is null from private.notifications where id='{nid}';")=='t','他人の了解は行を変更しない')
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        answers=list(pool.map(lambda _:raw('notification_ack',{'id':nid}),range(2)))
    check(all(status==200 and data['acked'] for status,data in answers),'並行した了解は両方成功')
    check(all(n['id']!=nid for n in rpc('notification_list')['items']),'了解済みが一覧にない')
    check(sql(f"select count(*) from private.push_pending() where notification_id='{nid}';")=='0','了解済みが送信候補にない')
    check(rpc('notification_ack',{'id':nid})['acked'] is True,'本人の了解済みIDは再送成功')
    rpc('notification_ack',{'id':nid},1,status=404,word='not_found')
    sql(f"delete from private.notifications where id='{nid}';")
    check(rpc('notification_ack',{'id':nid})['acked'] is True,'本人の物理削除済みIDは再送成功')
    check(rpc('notification_ack',{'id':str(uuid.uuid4())})['acked'] is True,'不存在の了解も成功')
    sql(f"update private.notifications set created_at=now()-make_interval(days=>(private.constants()->>'notification_days')::int) where recipient_id='{PEOPLE[1]}';")
    check(rpc('notification_list',person=1)['items']==[],'期限ちょうどを過ぎた通知は清掃前でも消える')
    check(sql(f"select count(*) from private.push_pending() o join private.notifications n on n.id=o.notification_id where n.recipient_id='{PEOPLE[1]}';")=='0','期限切れはPush候補から消える')
    rpc('notification_ack',{'id':changed_id},status=404,word='not_found')
    check(rpc('notification_ack',{'id':changed_id},1)['acked'] is True,'本人の期限切れIDも了解成功')
    check(rpc('notification_list',person=3)['items']==[],'審査側へ通知が漏れない')
    for bad in ({},{'id':None},{'id':4},{'id':'bad'},{'id':nid,'extra':True}):
        rpc('notification_ack',bad,status=422,word='invalid_input')
    rpc('notification_list',{'extra':True},status=422,word='invalid_input')
    for op in ('notification_list','notification_ack'):
        payload={} if op=='notification_list' else {'id':nid}
        check(request('/rest/v1/rpc/street_api',{'operation':op,'payload':payload})[0]==401,op+' 未ログイン拒否')
        for column in ('suspended_at','withdrawn_at'):
            sql(f"update private.members set {column}=now() where id='{PEOPLE[0]}';")
            rpc(op,payload,status=403,word='membership_required')
            sql(f"update private.members set {column}=null where id='{PEOPLE[0]}';")
    for table in ('notifications','push_outbox'):
        for method in ('GET','POST','PATCH','DELETE'):
            check(request('/rest/v1/'+table,None if method=='GET' else {},TOKENS[0],method)[0]==404,table+' '+method+' 非公開')
finally:
    ids=','.join("'"+p+"'" for p in PEOPLE)
    sql(f"""delete from private.push_outbox where notification_id in (select id from private.notifications where recipient_id in ({ids}));
    delete from private.notifications where recipient_id in ({ids});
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
print(f'P-12 HTTP {COUNT}/{COUNT} 成功')
