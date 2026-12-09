#!/usr/bin/env python3
"""P-14 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
PEOPLE = [str(uuid.uuid4()) for _ in range(5)]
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
        raise RuntimeError('P-14 SQL 失敗（内容は表示しない）')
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


JPEG = base64.b64decode('/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQAAAABAAAAAaADAAQAAAABAAAAAQAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAAQABAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMAAgICAgICAwICAwUDAwMFBgUFBQUGCAYGBgYGCAoICAgICAgKCgoKCgoKCgwMDAwMDA4ODg4ODw8PDw8PDw8PD//bAEMBAgICBAQEBwQEBxALCQsQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEP/dAAQAAf/aAAwDAQACEQMRAD8A/fyiiigD/9k=')
FILES = []

def upload(bucket, path, person):
    FILES.append((bucket, path))
    check(request('/storage/v1/object/'+bucket+'/'+path, JPEG, TOKENS[person], 'POST', 'image/jpeg', True)[0] == 200, '画像アップロード')


def download(bucket, path, person):
    return request('/storage/v1/object/authenticated/'+bucket+'/'+path, token=TOKENS[person])[0]


try:
    for n, uid in enumerate(PEOPLE):
        if n == 4:
            sql(f"insert into auth.users(id) values('{uid}'); insert into auth.sessions(id,user_id) values('{uid}','{uid}');")
            continue
        street = REVIEW if n == 3 else STREET
        sql(f"""insert into auth.users(id) values('{uid}');
        insert into auth.sessions(id,user_id) values('{uid}','{uid}');
        insert into private.members(id,review,operator) values('{uid}',{'true' if n == 3 else 'false'},{'true' if n == 2 else 'false'});
        insert into private.profiles(id,name,name_normalized,avatar_path,avatar_upload_path) values('{uid}','試験','{uid}','{uid}/avatar.jpg','{uid}/14000000-1111-1111-1111-000000000001.jpg');
        insert into private.street_icons(owner_id,street_id,path,published,published_at) values('{uid}','{street}','{uid}/icon.jpg',true,now());
        insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());""")
    # 公開と差し替えは Storage と API を通す。
    avatars = []
    icons = []
    for n in (1, 3):
        p = rpc('profile_get', person=n)
        upload('avatars', p['avatar_upload_path'], n)
        p = rpc('profile_avatar_set', {'path':p['avatar_upload_path']}, n)
        avatars.append(p)
        i = rpc('street_icon_prepare', person=n)
        upload('street-icons', i['upload_path'], n)
        rpc('street_icon_publish', {'id':i['id']}, n)
        i['version'] = rpc('street_icon_get', person=n)['contribution_version']
        icons.append(i)
    old = avatars[0]
    old_icon = icons[0]
    image_reports = [
        {'target_kind':'avatar', 'target_id':PEOPLE[1], 'version':old['avatar_version'], 'reason':'other'},
        {'target_kind':'street_icon', 'target_id':old_icon['id'], 'version':old_icon['version'], 'reason':'harassment'},
    ]
    reports = [rpc('report_create', p)['id'] for p in image_reports]
    for p, rid in zip(image_reports, reports):
        check(rpc('report_create', p)['id'] == rid, '画像の再送は同ID')
    upload('avatars', old['avatar_upload_path'], 1)
    rpc('profile_avatar_set', {'path':old['avatar_upload_path']}, 1)
    new_icon = rpc('street_icon_prepare', person=1)
    upload('street-icons', new_icon['upload_path'], 1)
    rpc('street_icon_publish', {'id':new_icon['id']}, 1)
    for bucket, path in [('avatars', old['avatar_path']), ('street-icons', old_icon['upload_path'])]:
        check(download(bucket,path,0) != 200, '一般会員は差し替えた旧版をGET不可')
        check(download(bucket,path,1) != 200, '所有者も旧版をGET不可')
        check(download(bucket,path,2) == 200, '運営は通報が指す旧版をStorage GETできる')
        check(download(bucket,path,3) != 200, '審査から本番の証拠はGET不可')
        check(request('/storage/v1/object/sign/'+bucket+'/'+path, {'expiresIn':60}, TOKENS[2])[0] != 200, '運営も署名URLを作れない')
    sql(f"update private.reports set state='handled',resolved_at=now() where reporter_id='{PEOPLE[0]}';")
    check(download('avatars',old['avatar_path'],2) == 200, '対応済みでも通報が残れば読める')
    check(rpc('report_create',image_reports[0])['id'] != reports[0], '対応済み後は新ID')
    sql(f"delete from private.reports where target_owner_id='{PEOPLE[1]}';")
    check(download('avatars',old['avatar_path'],2) != 200, '通報を消すと運営の旧版GET不可')
    check(download('street-icons',old_icon['upload_path'],2) != 200, '通報を消すと運営の旧アイコンGET不可')
    # 審査の中だけで報告でき、通常の運営の Storage 権限を越えない。
    sql(f"update private.members set review=true where id='{PEOPLE[0]}'; update private.street_icons set street_id='{REVIEW}' where owner_id='{PEOPLE[0]}';")
    review_report = {'target_kind':'avatar','target_id':PEOPLE[3],'version':avatars[1]['avatar_version'],'reason':'other'}
    rpc('report_create',review_report)
    sql(f"update private.profiles set avatar_hidden=true where id='{PEOPLE[3]}';")
    check(download('avatars',avatars[1]['avatar_path'],2) != 200, '運営も審査の証拠にはアクセス不可')
    sql(f"update private.members set review=false where id='{PEOPLE[0]}'; update private.street_icons set street_id='{STREET}' where owner_id='{PEOPLE[0]}';")
    # 実入口を使う並行再送・回数上限。
    mids = [str(uuid.uuid4()) for _ in range(C['report_rate_limit']+2)]
    for mid in mids:
        sql(f"insert into private.messages(id,street_id,author_id,kind,body) values('{mid}','{STREET}','{PEOPLE[1]}','post','合成の本文');")
    sql(f"delete from private.rate_counters where person_id='{PEOPLE[0]}' and kind='report_create';")
    report = {'target_kind':'message','target_id':mids[0],'reason':'spam','description':'😀'*C['report_description_max']}
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        answers = list(pool.map(lambda _: raw('report_create',report), range(2)))
    check(all(code==200 for code,_ in answers), '同じ通報の並行再送成功・絵文字の上限')
    check(answers[0][1]['id']==answers[1][1]['id'], '並行再送のID一致')
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(mids)-1) as pool:
        answers = list(pool.map(lambda mid: raw('report_create',report|{'target_id':mid,'description':''}), mids[1:]))
    check(sum(code==200 for code,_ in answers)==C['report_rate_limit']-1, '並行通報でも上限までだけ受け付ける')
    check(sum(code==429 and value['message']=='rate_limited' for code,value in answers)==2, '超過分は rate_limited')
    check(sql(f"select count(*) from private.rate_counters where person_id='{PEOPLE[0]}' and kind='report_create';")==str(C['report_rate_limit']), '実際の回数は上限内')
    rpc('report_create',report)
    rpc('report_create',report|{'description':'😀'*(C['report_description_max']+1)},status=422,word='invalid_input')
    # 相互ブロックを同時に実行してもデッドロックせず、それぞれの行を保持する。
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        answers = list(pool.map(lambda n: raw('block_set',{'id':PEOPLE[1-n],'blocked':True},n),range(2)))
    check(all(code==200 for code,_ in answers),'相互ブロックを並行実行')
    for n in range(2):
        rpc('profile_view',{'id':PEOPLE[1-n]},n,status=404,word='not_found')
        check(len(rpc('block_list',person=n)['people'])==1,'本人のブロック一覧だけ')
    for n in range(2):
        rpc('block_set',{'id':PEOPLE[1-n],'blocked':False},n)
    # block_set と PIN 参加の並行処理。どちらの順で完了しても参加は残らない。
    pin = str(uuid.uuid4())
    sql(f"insert into private.pins(id,host_id,street_id,body,place,recruiting,expires_at) values('{pin}','{PEOPLE[0]}','{STREET}','合成のPIN','{{\"lat\":35,\"lon\":139}}',true,now()+interval '1 hour');")
    cid = prepare('pin_attend',1)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        futures = [pool.submit(raw,'block_set',{'id':PEOPLE[1],'blocked':True}), pool.submit(raw,'command_execute',{'id':cid,'body':{'id':pin,'action':'join'}},1)]
        answers = [f.result() for f in futures]
    check(answers[0][0]==200 and answers[1][0] in (200,404),'ブロックと参加の並行実行')
    check(sql(f"select count(*) from private.attendances where pin_id='{pin}';")=='0','並行参加もブロック後に残らない')
    check(sql(f"select count(*) from private.notifications where pin_id='{pin}';")=='0','並行参加の通知も残らない')
    rpc('block_set',{'id':PEOPLE[1],'blocked':False})
    # メンション送信との競合でも、相手由来のお知らせが後から残らない。
    mention_name = None
    for _ in range(100):
        candidate = uuid.uuid4().hex[:8]
        if sql("select private.content_blocked('@"+candidate+"');") == 'f':
            mention_name = candidate
            break
    check(mention_name is not None, '試験用メンションを用意')
    sql(f"update private.profiles set name='{mention_name}',name_normalized='{mention_name}' where id='{PEOPLE[0]}';")
    sql(f"update private.messages set created_at=now()-make_interval(secs=>{C['chat_long_seconds']}+1) where author_id='{PEOPLE[1]}';")
    cid = prepare('chat_send',1)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        futures = [pool.submit(raw,'block_set',{'id':PEOPLE[1],'blocked':True}), pool.submit(raw,'command_execute',{'id':cid,'body':{'body':'@'+mention_name,'mentions':[PEOPLE[0]]}},1)]
        answers = [f.result() for f in futures]
    check(answers[0][0]==200 and (answers[1][0]==200 or (answers[1][0]==422 and answers[1][1]['message']=='invalid_input')), 'ブロックとメンションの並行実行')
    check(sql(f"select count(*) from private.notifications where recipient_id='{PEOPLE[0]}' and person_id='{PEOPLE[1]}';")=='0','並行メンションの通知も残らない')
    rpc('block_set',{'id':PEOPLE[1],'blocked':False})
    # 門・入力形・非公開表を4操作すべてで確認。
    operations = [('profile_view',{'id':PEOPLE[1]}),('block_list',{}),('block_set',{'id':PEOPLE[1],'blocked':False}),('report_create',report)]
    for op, body in operations:
        rpc(op,body,person=4,status=403,word='membership_required')
        code,value=request('/rest/v1/rpc/street_api',{'operation':op,'payload':body})
        check(code==401 and value['message']=='unauthorized',op+' 未ログイン')
        rpc(op,body|{'extra':True},status=422,word='invalid_input')
        rpc(op,[],status=422,word='invalid_input')
        for col in ('suspended_at','withdrawn_at'):
            sql(f"update private.members set {col}=now() where id='{PEOPLE[0]}';")
            rpc(op,body,status=403,word='membership_required')
            sql(f"update private.members set {col}=null where id='{PEOPLE[0]}';")
        sql(f"delete from private.consents where id='{PEOPLE[0]}';")
        rpc(op,body,status=403,word='membership_required')
        sql(f"insert into private.consents select '{PEOPLE[0]}','18_plus',false,version,now() from private.policy; update private.profiles set name=null where id='{PEOPLE[0]}';")
        rpc(op,body,status=403,word='membership_required')
        sql(f"update private.profiles set name='試験' where id='{PEOPLE[0]}';")
    rpc('report_create',report|{'description':'a'*C['payload_bytes']},status=422,word='invalid_input')
    for table in ('blocks','reports'):
        for method in ('GET','POST','PATCH','DELETE'):
            check(request('/rest/v1/'+table,None if method=='GET' else {},TOKENS[0],method)[0]==404,table+' '+method+' 非公開')
finally:
    # ローカルのテスト用ファイルも残さない。service role はメモリ内だけで使う。
    for bucket in ('avatars','street-icons'):
        paths=[path for b,path in FILES if b==bucket]
        if paths:
            code,_=request('/storage/v1/object/'+bucket,{'prefixes':paths},STATUS['SERVICE_ROLE_KEY'],'DELETE')
            if code!=200:
                raise RuntimeError('試験画像の削除に失敗')
    ids=','.join("'"+p+"'" for p in PEOPLE)
    sql(f"""delete from private.reports where reporter_id in ({ids}) or target_owner_id in ({ids});
    delete from private.blocks where blocker_id in ({ids}) or blocked_id in ({ids});
    delete from private.notifications where recipient_id in ({ids});
    delete from private.mention_notices where sender_id in ({ids}) or recipient_id in ({ids});
    delete from private.messages where author_id in ({ids});
    delete from private.attendances where person_id in ({ids});
    delete from private.commands where person_id in ({ids});
    delete from private.rate_counters where person_id in ({ids});
    delete from private.pins where host_id in ({ids});
    delete from private.pin_daily_counts where person_id in ({ids});
    delete from private.retired_avatars where owner_id in ({ids});
    delete from private.daily_icons where person_id in ({ids});
    delete from private.street_icons where owner_id in ({ids});
    delete from private.profiles where id in ({ids});
    delete from private.members where id in ({ids});
    delete from auth.sessions where user_id in ({ids});
    delete from auth.users where id in ({ids});""")
print(f'P-14 HTTP {COUNT}/{COUNT} 成功')
