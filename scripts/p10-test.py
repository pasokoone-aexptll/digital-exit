#!/usr/bin/env python3
"""P-10 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
        raise RuntimeError('P-10 SQL 失敗（内容は表示しない）')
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
STICKER = 'DX1-'+''.join(secrets.choice('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ') for _ in range(C['sticker_id_length']))
try:
    for n, uid in enumerate(PEOPLE):
        street = REVIEW if n == 2 else STREET
        sql(f"""insert into auth.users(id) values('{uid}');
        insert into auth.sessions(id,user_id) values('{uid}','{uid}');
        insert into private.members(id,review) values('{uid}',{'true' if n == 2 else 'false'});
        insert into private.profiles(id,name,name_normalized,avatar_path) values('{uid}','試験','{uid}','{uid}/avatar.jpg');
        insert into private.street_icons(owner_id,street_id,path,published,published_at) values('{uid}','{street}','{uid}/icon.jpg',true,now());
        insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());""")
    sql(f"""update private.streets set area_version=1,area_lat_lon='[{{"lat":36,"lon":139}},{{"lat":36,"lon":140}},{{"lat":37,"lon":140}}]',area_xy='[{{"x":-100,"y":-100}},{{"x":100,"y":-100}},{{"x":100,"y":100}},{{"x":-100,"y":100}}]';
    insert into private.stickers(sticker_id,street_id,name,place,state) values('{STICKER}','{STREET}','review-test','{{"lat":36,"lon":139}}','published');
    delete from private.presence_cache;""")
    rpc('checkin_prepare_review',status=403,word='membership_required')
    rpc('checkin_prepare',{'sticker_id':STICKER},person=2,status=404,word='not_found')
    review = rpc('checkin_prepare_review',person=2)
    check(review['sticker_name']=='review','審査のステッカー名')
    rv=rpc('checkin_commit',{'attempt_id':review['attempt_id']},person=2)['visit']
    check(rv['street_id']==REVIEW,'審査の街へ入街')
    visits=[]
    for person in range(2):
        a=rpc('checkin_prepare',{'sticker_id':STICKER},person)
        visit=rpc('checkin_commit',{'attempt_id':a['attempt_id']},person)['visit']
        visits.append(visit)
        rpc('visit_observe',{'visit_id':visit['id'],'seq':1,'area_version':1,'observed_at':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),'accuracy_m':0,'verdict':'inside','mode_version':0,'point':{'x':5,'y':5}},person)
    # 別の呼び出し元が同時に割り当てても、1人1行で固定する。
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        responses=list(pool.map(lambda n:raw('presence_get',{},n%2),range(6)))
    check(all(code==200 for code,_ in responses),'別人の並行 presence_get')
    check(all(data['count']==2 and len(data['groups'])==1 and len(data['groups'][0]['members'])==2 for _,data in responses),'並行取得でも本番だけのまとまり')
    check(sql(f"select count(*) from private.daily_icons where person_id in ('{PEOPLE[0]}','{PEOPLE[1]}');")=='2','並行割り当ては1人1行')
    check(all(set(data)=={'count','groups','server_time'} and set(data['groups'][0])=={'center','members'} and all(set(m)=={'icon_id','icon_path','icon_version','expires_at'} for m in data['groups'][0]['members']) for _,data in responses),'HTTP の公開キーに人物情報なし')
    check(rpc('presence_get',person=2)['count']==1,'審査人数は独立')
    check(rpc('presence_get',person=2)['groups']==[],'点なしの審査滞在はまとまりなし')
    orders=set()
    for _ in range(16):
        code,data=raw('presence_get',{})
        check(code==200,'順序の取得')
        orders.add(tuple(m['icon_id'] for m in data['groups'][0]['members']))
    check(len(orders)>1,'members の順序を無作為に混ぜる')
    rpc('presence_mode_set',{'ghost':True,'mode_version':0,'request_id':str(uuid.uuid4())},person=1)
    result=rpc('presence_get')
    check(result['count']==2 and sum(len(g['members']) for g in result['groups'])==1,'ゴーストは人数に残り気配から消える')
    # 通信を待たず、各「まだいる」の間に点とキャッシュを経過時間の分だけ古くする。
    interval = C['presence_seconds'] // 2
    initial_center = result['groups'][0]['center']
    for seq, elapsed in enumerate(range(interval, C['level_seconds'] + 1, interval), start=2):
        sql(f"""update private.presence
          set received_at=received_at-make_interval(secs=>{interval}),
              expires_at=expires_at-make_interval(secs=>{interval})
          where person_id='{PEOPLE[0]}';
          update private.presence_cache set built_at=built_at-make_interval(secs=>{interval}) where street_id='{STREET}';""")
        observation = {'visit_id':visits[0]['id'], 'seq':seq, 'area_version':1,
                       'observed_at':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),
                       'accuracy_m':0, 'verdict':'inside', 'mode_version':0}
        check(rpc('visit_observe', observation)['result']=='accepted', f'§3-19 {elapsed}秒の点なし観測')
        groups = rpc('presence_get')['groups']
        check(len(groups)==1 and len(groups[0]['members'])==1 and groups[0]['center']==initial_center,
              f'§3-19 {elapsed}秒でも同じ点の気配が取得できる')
    rpc('visit_end',{'visit_id':visits[0]['id'],'reason':'manual'})
    check(rpc('presence_get')['groups']==[],'退出はキャッシュ中でも消える')
    check(request('/rest/v1/presence_cache',token=TOKENS[0])[0]==404,'キャッシュ表は非公開')
    check(request('/rest/v1/rpc/street_api',{'operation':'presence_get','payload':{}})[0]==401,'HTTP 未ログインを拒否')
    rpc('presence_get',{'street_id':REVIEW},status=422,word='invalid_input')
    # 退会した審査用の会員にも共通の門を適用する。
    sql(f"update private.members set withdrawn_at=now() where id='{PEOPLE[2]}';")
    rpc('checkin_prepare_review',person=2,status=403,word='membership_required')
finally:
    ids=','.join("'"+p+"'" for p in PEOPLE)
    sql(f"""delete from private.presence_cache;
    delete from private.daily_icons where person_id in ({ids}) or icon_id in (select id from private.street_icons where owner_id in ({ids}));
    delete from private.presence_mode_requests where person_id in ({ids});
    delete from private.presence where person_id in ({ids});
    delete from private.checkin_attempts where person_id in ({ids});
    update private.members set latest_visit_id=null where id in ({ids});
    delete from private.visits where person_id in ({ids});
    delete from private.visit_counts where person_id in ({ids});
    delete from private.messages where author_id in ({ids});
    delete from private.street_icons where owner_id in ({ids});
    delete from private.profiles where id in ({ids});
    delete from private.members where id in ({ids});
    delete from auth.sessions where user_id in ({ids});
    delete from auth.users where id in ({ids});
    delete from private.stickers where sticker_id='{STICKER}';
    with x as (select jsonb_array_elements(convert_from(decode('{SNAPSHOT}','base64'),'UTF8')::jsonb) j)
    update private.streets set area_version=(j->>'area_version')::bigint,area_lat_lon=nullif(j->'area_lat_lon','null'),area_xy=nullif(j->'area_xy','null') from x where id=(j->>'id')::uuid;""")
print(f'P-10 HTTP {COUNT}/{COUNT} 成功')
