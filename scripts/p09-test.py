#!/usr/bin/env python3
"""P-09 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
PEOPLE = [str(uuid.uuid4()) for _ in range(2)]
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
        raise RuntimeError('P-09 SQL 失敗（内容は表示しない）')
    return result.stdout.strip()


def b64(value):
    return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip('=')


SESSIONS = PEOPLE + [str(uuid.uuid4())]
for uid, sid in zip(PEOPLE + [PEOPLE[0]], SESSIONS):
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
STREET = sql('select id from private.streets where not review;')
SNAPSHOT = base64.b64encode(sql("select row_to_json(s) from private.streets s where id='"+STREET+"';").encode()).decode()
STICKER = 'DX1-'+''.join(secrets.choice('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ') for _ in range(C['sticker_id_length']))

def attempt(person=0):
    return {'attempt_id': rpc('checkin_prepare', {'sticker_id':STICKER}, person)['attempt_id']}


def observe(visit, seq, person=0):
    return {'visit_id':visit['id'], 'seq':seq, 'area_version':1, 'observed_at':time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()), 'accuracy_m':0, 'verdict':'inside', 'mode_version':visit['mode_version'] if 'mode_version' in visit else 0, 'point':{'x':5,'y':5}}


def parallel(op, payloads, person=0):
    with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
        return list(pool.map(lambda p: raw(op,p,person), payloads))


try:
    for uid in PEOPLE:
        sql(f"""insert into auth.users(id) values('{uid}');
        insert into auth.sessions(id,user_id) values('{uid}','{uid}');
        insert into private.members(id) values('{uid}');
        insert into private.profiles(id,name,name_normalized,avatar_path) values('{uid}','試験','{uid}','{uid}/avatar.jpg');
        insert into private.street_icons(owner_id,street_id,path,published) values('{uid}','{STREET}','{uid}/icon.jpg',true);
        insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());""")
    sql(f"""insert into auth.sessions(id,user_id) values('{SESSIONS[2]}','{PEOPLE[0]}');
    update private.streets set area_version=1,area_lat_lon='[{{"lat":36,"lon":139}},{{"lat":36,"lon":140}},{{"lat":37,"lon":140}}]',area_xy='[{{"x":0,"y":0}},{{"x":100,"y":0}},{{"x":0,"y":100}}]' where id='{STREET}';
    insert into private.stickers(sticker_id,street_id,name,place,state) values('{STICKER}','{STREET}','試験','{{"lat":36,"lon":139}}','published');""")
    check(rpc('visit_get',person=1)['visit'] is None,'他人の入街前は滞在なし')
    a = attempt()
    responses = parallel('checkin_commit',[a]*6)
    check(all(code == 200 for code,_ in responses),'同じ試みを並行 commit')
    check(all(clean(data)==clean(responses[0][1]) for _,data in responses),'並行 commit の結果は同じ')
    visit=responses[0][1]['visit']
    check(rpc('street_get')['my_visit_count']==1,'並行 commit の回数1')
    check(sql(f"select count(*) from private.messages where author_id='{PEOPLE[0]}';")=='1','並行 commit の入街行1')
    rpc('checkin_result',a,person=2,status=404,word='not_found')
    b = attempt(2)
    continued=rpc('checkin_commit',b,person=2)
    check(continued['visit']['id']==visit['id'] and not continued['entered'],'別セッションで同じ滞在を継続')
    rpc('visit_observe',observe(visit,1),status=409,word='wrong_writer')
    check(not rpc('visit_get')['visit']['is_writer'],'旧端末は参照のみ')
    check(rpc('checkin_cancel',a)['visit']['state']=='active','交代後の cancel は滞在維持')
    responses=parallel('visit_observe',[observe(visit,n) for n in range(1,7)],person=2)
    check(all(code==200 and data['result'] in ('accepted','ignored') for code,data in responses),'並行観測の順序逆転も受け付ける')
    check(rpc('visit_get',person=2)['visit']['last_seq']==6,'最後の番号は最大値')
    check(sql(f"select count(*) from private.presence where person_id='{PEOPLE[0]}';")=='1','並行観測でも気配1行')
    mode={'ghost':True,'request_id':str(uuid.uuid4()),'mode_version':0}
    responses=parallel('presence_mode_set',[mode]*6,person=2)
    check(all(code==200 for code,_ in responses),'同じモード要求を並行再送')
    check(all(clean(data)==clean(responses[0][1]) for _,data in responses),'モード再送は同じ結果')
    check(rpc('visit_get',person=2)['mode_version']==1,'モードの版は1つだけ増える')
    rpc('presence_mode_set',mode,status=409,word='wrong_writer')
    check(sql(f"select count(*) from private.presence where person_id='{PEOPLE[0]}';")=='0','並行モード変更ですぐ気配削除')
    restore=observe(visit,6)|{'ghost':False,'request_id':str(uuid.uuid4()),'mode_version':1}
    rpc('presence_mode_set',restore,person=2,status=409,word='stale_observation')
    restore['seq']=7
    restored=rpc('presence_mode_set',restore,person=2)
    check(not restored['ghost_preference'] and restored['mode_version']==2,'同じ request_id で新しい観測を再送できる')
    check(clean(rpc('presence_mode_set',restore,person=2))==clean(restored),'解除成功の再送結果')
    rpc('visit_end',{'visit_id':visit['id'],'reason':'logout'},person=2)
    check(rpc('visit_get',person=2)['visit']['level'] is None,'退出後のレベルなし')
    # 2つの受付が同時に新規滞在を作ろうとしても、片方が競合する。
    aa,bb=attempt(),attempt()
    responses=parallel('checkin_commit',[aa,bb])
    check(sorted(code for code,_ in responses)==[200,409],'異なる試みの同時 commit は一方だけ成功')
    check(next(data for code,data in responses if code==409)['message']=='version_conflict','競合の語')
    successful=next(data for code,data in responses if code==200)
    check(successful['visit_count']==2,'同時の新規入街でも回数は1増だけ')
    visit=successful['visit']
    rpc('visit_end',{'visit_id':visit['id'],'reason':'manual'})
    # 同一試みの cancel/commit の競争は、取消先行なら失敗、commit先行なら終了。
    a=attempt()
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        f=pool.submit(raw,'checkin_commit',a)
        g=pool.submit(raw,'checkin_cancel',a)
        cr,ca=f.result(),g.result()
    check(ca[0]==200 and cr[0] in (200,409),'commit と cancel の同時実行')
    check(rpc('visit_get')['visit']['state']!='active','競争の後に滞在が残らない')
    check(rpc('visit_get',person=1)['visit'] is None,'他人が入街済みでも自分の滞在はなし')
    a=attempt(1)
    rpc('checkin_commit',a,person=1)
    sql(f"update private.visits set expires_at=now()-interval '1 second' where person_id='{PEOPLE[1]}';")
    expired=rpc('visit_get',person=1)['visit']
    check(expired['id']!=visit['id'],'別人の滞在 ID は独立')
    check(expired['state']=='expired' and expired['level'] is None,'清掃前に期限切れを表示')
    rpc('visit_observe',observe(expired,1),person=1,status=409,word='inactive_visit')
    check(request('/rest/v1/visits',token=TOKENS[0])[0]==404,'表は REST に公開しない')
finally:
    ids=','.join("'"+p+"'" for p in PEOPLE)
    sql(f"""delete from private.presence_mode_requests where person_id in ({ids});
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
    with x as (select convert_from(decode('{SNAPSHOT}','base64'),'UTF8')::jsonb j)
    update private.streets set area_version=(j->>'area_version')::bigint,area_lat_lon=nullif(j->'area_lat_lon','null'),area_xy=nullif(j->'area_xy','null') from x where id='{STREET}';""")
print(f'P-09 HTTP {COUNT}/{COUNT} 成功')
