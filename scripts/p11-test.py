#!/usr/bin/env python3
"""P-11 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
import secrets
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
        raise RuntimeError('P-11 SQL 失敗（内容は表示しない）')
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
SNAPSHOT = base64.b64encode(json.dumps(STREETS).encode()).decode()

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
    sql("""update private.streets set area_version=1,area_xy='[{"x":-100,"y":-100},{"x":100,"y":-100},{"x":100,"y":100},{"x":-100,"y":100}]';""")
    body={'body':'HTTP試験','duration_min':C['pin_durations_min'][0],'place':{'lat':36,'lon':139.833333333333},'recruiting':True,'capacity':C['pin_capacity_min']+1}
    creation=prepare('pin_create')
    # 同じ受付を同時に送っても1個だけ作る。
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        results=list(pool.map(lambda _:raw('command_execute',{'id':creation,'body':body}),range(2)))
    check(all(code==200 for code,_ in results),'同時の作成再送が成功')
    pin=results[0][1]
    check(all(clean(data)==clean(pin) for _,data in results),'同時の再送は同じPIN')
    check(sql(f"select count(*) from private.pins where host_id='{PEOPLE[0]}';")=='1','同時再送でPINは1個')
    target={'id':pin['id']}
    check(rpc('pin_get',target)['host']['id']==PEOPLE[0],'ホストのperson')
    rpc('pin_get',target,3,404,'not_found')
    check(rpc('pin_list',person=3)['pins']==[],'審査には本番PINなし')
    a,b=prepare('pin_attend',1),prepare('pin_attend',2)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        results=list(pool.map(lambda x:raw('command_execute',{'id':x[0],'body':target|{'action':'join'}},x[1]),[(a,1),(b,2)]))
    check(sorted(code for code,_ in results)==[200,409],'§5-5 最後の1枠は1人だけ成功')
    check(next(data for code,data in results if code==409)['message']=='full','満員の誤り')
    winner=1 if results[0][0]==200 else 2
    check(rpc('pin_get',target)['counts']=={'arrived':0,'planned':1},'定員を越えない')
    command('pin_attend',target|{'action':'arrive'},winner)
    check(rpc('pin_get',target)['counts']=={'arrived':1,'planned':0},'満員でも到着')
    check(sql(f"select count(*) from private.notifications where pin_id='{pin['id']}' and kind='pin_joined';")=='1','同時参加で通知も1件')
    # 版の競合も二つの受付のうち一つだけ成功。
    commands=[prepare('pin_edit'),prepare('pin_edit')]
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        edits=list(pool.map(lambda x:raw('command_execute',{'id':x[0],'body':target|{'version':pin['version'],'body':'編集試験'+str(x[1])}}),zip(commands,range(2))))
    check(sorted(code for code,_ in edits)==[200,409],'同時編集は1回だけ')
    check(next(data for code,data in edits if code==409)['message']=='version_conflict','同時編集の版競合')
    current=rpc('pin_get',target)
    check(clean(execute(creation,body))==clean(current),'作成再送は最新内容')
    execute(creation,body|{'body':'異なる'},status=409,word='body_mismatch')
    for table in ('pins','pin_daily_counts','attendances','notifications','blocks'):
        for method in ('GET','POST','PATCH','DELETE'):
            check(request('/rest/v1/'+table,None if method=='GET' else {},TOKENS[0],method)[0]==404,table+' '+method+' は非公開')
    check(request('/rest/v1/rpc/street_api',{'operation':'pin_list','payload':{}})[0]==401,'未ログインを拒否')
    command('pin_delete',target)
    check(execute(creation,body)['deleted'] is True,'削除後の受付結果')
    rpc('pin_get',target,status=404,word='not_found')
    # 同じ人の別受付を並行して作っても募集上限を超えない。
    commands=[prepare('pin_create'),prepare('pin_create')]
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        results=list(pool.map(lambda a:raw('command_execute',{'id':a,'body':body}),commands))
    check(sorted(code for code,_ in results)==[200,429],'並行する別受付でも募集上限')
    check(next(data for code,data in results if code==429)['message']=='recruit_limit','並行時の募集上限の語')
    # PINロックを待つ間に期限が過ぎた参加は拒否する。
    expiring=next(data for code,data in results if code==200)
    waiting=prepare('pin_attend',1)
    locker=subprocess.Popen(['docker','exec','-i','supabase_db_digital-exit','psql','-U','postgres','-At','-v','ON_ERROR_STOP=1'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    locker.stdin.write(f"begin; update private.pins set expires_at=clock_timestamp()+interval '0.5 seconds' where id='{expiring['id']}'; select 'locked'; select pg_sleep(1); commit;\n")
    locker.stdin.close()
    while locker.stdout.readline().strip()!='locked':
        if locker.poll() is not None:
            raise RuntimeError('P-11 ロック試験の準備失敗')
    execute(waiting,{'id':expiring['id'],'action':'join'},1,404,'not_found')
    check(locker.wait(timeout=5)==0,'期限境界のロック試験終了')
    check(sql(f"select count(*) from private.attendances where pin_id='{expiring['id']}';")=='0','ロック待ち後に期限を越えた参加は保存しない')
finally:
    ids=','.join("'"+p+"'" for p in PEOPLE)
    sql(f"""delete from private.notifications where recipient_id in ({ids});
    delete from private.attendances where person_id in ({ids});
    delete from private.commands where person_id in ({ids});
    delete from private.rate_counters where person_id in ({ids});
    delete from private.pins where host_id in ({ids});
    delete from private.pin_daily_counts where person_id in ({ids});
    delete from private.street_icons where owner_id in ({ids});
    delete from private.profiles where id in ({ids});
    delete from private.members where id in ({ids});
    delete from auth.sessions where user_id in ({ids});
    delete from auth.users where id in ({ids});
    with x as (select jsonb_array_elements(convert_from(decode('{SNAPSHOT}','base64'),'UTF8')::jsonb) j)
    update private.streets set area_version=(j->>'area_version')::bigint,area_lat_lon=nullif(j->'area_lat_lon','null'),area_xy=nullif(j->'area_xy','null') from x where id=(j->>'id')::uuid;""")
print(f'P-11 HTTP {COUNT}/{COUNT} 成功')
