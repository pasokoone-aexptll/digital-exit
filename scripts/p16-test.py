#!/usr/bin/env python3
"""P-16 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
import os
import secrets
import signal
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
        raise RuntimeError('P-16 SQL 失敗（内容は表示しない）')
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
JPEG = base64.b64decode('/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQAAAABAAAAAaADAAQAAAABAAAAAQAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAAQABAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMAAgICAgICAwICAwUDAwMFBgUFBQUGCAYGBgYGCAoICAgICAgKCgoKCgoKCgwMDAwMDA4ODg4ODw8PDw8PDw8PD//bAEMBAgICBAQEBwQEBxALCQsQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEP/dAAQAAf/aAAwDAQACEQMRAD8A/fyiiigD/9k=')
BUILD = Path(os.environ.get('TASK_BUILD_DIR', ROOT/'.build/P-16'))
BUILD.mkdir(parents=True, exist_ok=True)
SECRET = secrets.token_urlsafe(32)
ANDROID = os.environ.get('P40_ANDROID') == '1'
FAKE = subprocess.Popen(['deno','run','--allow-net','scripts/p16-fake-apns.ts']+(['--android'] if ANDROID else []),cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,text=True)
CONFIG = json.loads(FAKE.stdout.readline())
android_env = []
if ANDROID:
    endpoint='http://host.docker.internal:'+str(CONFIG['fcmPort'])
    service=json.dumps({'client_email':'test@example.invalid','private_key':CONFIG['fcmKey']})
    android_env=['FCM_PROJECT_ID=local-test', "FCM_SERVICE_ACCOUNT_JSON='"+service+"'",
                 'FCM_SEND_URL='+endpoint+'/send','FCM_OAUTH_URL='+endpoint+'/token']
ENVFILE = BUILD/'functions.env'
ENVFILE.write_text('\n'.join(android_env+[
    'MAINTENANCE_SECRET='+SECRET,
    'MAINTENANCE_DB_URL='+STATUS['DB_URL'].replace('127.0.0.1','host.docker.internal'),
    'MAINTENANCE_API_KEY='+STATUS['SECRET_KEY'],
    'APNS_PRIVATE_KEY="'+CONFIG['key'].replace('\n','\\n')+'"',
    'APNS_KEY_ID=test-key', 'APNS_TEAM_ID=test-team',
    'APNS_DEVELOPMENT_URL=http://host.docker.internal:'+str(CONFIG['ports'][0]),
    'APNS_PRODUCTION_URL=http://host.docker.internal:'+str(CONFIG['ports'][1]),
    'REVIEW_IMAGE_BASE64='+base64.b64encode(JPEG).decode(),
])+'\n')
ENVFILE.chmod(0o600)
LOG = (BUILD/'edge.log').open('w')
EDGE = subprocess.Popen(['npx','--no-install','supabase','functions','serve','maintenance','--env-file',str(ENVFILE)],cwd=ROOT/'backend',stdout=LOG,stderr=LOG,start_new_session=True)
FILES = []
SAMPLE_PEOPLE = []
REVIEW_RESTORE = None
JOBS = sql("select coalesce(json_agg(jobid),'[]') from cron.job where jobname like 'p16-%' and active;")
sql("select cron.alter_job(jobid,active:=false) from cron.job where jobname like 'p16-%';")


def worker(task, key=SECRET):
    req = urllib.request.Request(STATUS['API_URL']+'/functions/v1/maintenance', data=json.dumps({'task':task}).encode(),headers={'apikey':key,'Content-Type':'application/json'})
    try:
        with urllib.request.urlopen(req,timeout=60) as response:
            return response.status
    except urllib.error.HTTPError as e:
        return e.code


def fake(mode=None):
    with urllib.request.urlopen('http://127.0.0.1:'+str(CONFIG['control'])+('/state' if mode is None else '/mode/'+mode)) as r:
        return json.load(r)


def notify(kind='mention', person=0):
    return sql(f"select private.notification_create('{PEOPLE[person]}','{kind}');")


def outbox(nid):
    return json.loads(sql(f"select row_to_json(o) from private.push_outbox o where notification_id='{nid}';"))


def admin_request(path, data=None, method='POST'):
    req=urllib.request.Request(STATUS['API_URL']+path,data=None if data is None else json.dumps(data).encode(),method=method,headers={'apikey':STATUS['SECRET_KEY'],'Authorization':'Bearer '+STATUS['SECRET_KEY'],'Content-Type':'application/json'})
    with urllib.request.urlopen(req,timeout=30) as r:
        return json.load(r)

try:
    for _ in range(60):
        try:
            if worker('invalid') == 400:
                break
        except (OSError, TimeoutError):
            pass
        time.sleep(0.5)
    else:
        raise RuntimeError('Edge Function 起動失敗（ログは秘密の値を表示しないで調べる）')
    check(worker('push', 'wrong') == 401, '秘密なしの呼び出し拒否')
    check(worker('invalid') == 400, '未知の処理を拒否')
    # 同じモジュールの署名単体試験。鍵は毎回生成する。
    subprocess.run(['deno','test','--allow-net','--allow-env','scripts/p16-apns-test.ts'],cwd=ROOT,env={**os.environ,'P16_CONSTANTS':json.dumps(C)},check=True)
    streets=json.loads(sql('select json_agg(s) from private.streets s;'))
    street=next(s['id'] for s in streets if not s['review'])
    for n,uid in enumerate(PEOPLE):
        created = admin_request('/auth/v1/admin/users', {'id':uid,'email':uid+'@example.invalid','email_confirm':True})
        check(created['id']==uid,'Auth管理APIで合成ユーザー作成')
        sql(f"insert into auth.sessions(id,user_id) values('{uid}','{uid}');")
        if n==4: continue
        sql(f"""insert into private.members(id) values('{uid}');
        insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());
        insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version,avatar_upload_path) values('{uid}','t{uid[:8]}','t{uid[:8]}','{uid}/avatar.jpg',now(),'{uid}/upload.jpg');
        insert into private.street_icons(owner_id,street_id,path,published,published_at) values('{uid}','{street}','{uid}/icon.jpg',true,now());""")
    for badge, environment in enumerate(('development', 'production'), start=1):
        rpc('push_registration',{'action':'register','environment':environment,'token':'ab12'})
        nid=notify()
        check(worker('push')==200, 'Edgeから偽物APNsにHTTP/2配信')
        check(outbox(nid)['state']=='sent','送信完了を記録')
        state=fake()
        check(state['records'][-1]['environment']==environment,'sandboxと本番の送り先を分離')
        check(state['records'][-1]['body']=={'aps':{'alert':'チャットでメンションされました','sound':'default','badge':badge}},'固定文言と未了解の件数だけを配信し、投稿の本文と名前を含めない')
    for kind in ['pin_joined','pin_changed','pin_deleted','pin_ended','pin_removed','report_handled']:
        nid=notify(kind)
        check(worker('push')==200 and outbox(nid)['state']=='sent',kind+' を配信')
    before=len(fake()['records'])
    nid=notify(); rpc('notification_ack',{'id':nid})
    check(worker('push')==200 and len(fake()['records'])==before,'了解後は配信なし')
    nid=notify()
    sql(f"update private.notifications set created_at=now()-make_interval(days=>{C['notification_days']}) where id='{nid}';")
    check(worker('push')==200 and len(fake()['records'])==before,'7日後は配信なし')
    nid=notify(); sql(f"update private.members set withdrawn_at=now() where id='{PEOPLE[0]}';")
    check(worker('push')==200 and len(fake()['records'])==before and outbox(nid)['state']=='cancelled','会員でなくなれば送信中止')
    sql(f"update private.members set withdrawn_at=null where id='{PEOPLE[0]}';")
    if ANDROID:
        rpc('push_registration',{'action':'register','environment':'fcm','token':'local:synthetic'})
        nid=notify('pin_changed')
        check(worker('push')==200 and outbox(nid)['state']=='sent','FCM HTTP v1 配信完了')
        records=fake()['android']
        check(len(records)==1,'FCM セッションへ一度だけ送る')
        message=records[0]['body']['message']
        check(message['notification']=={'body':'参加中の電信PINが変更されました'} and
              message['data']=={'destination':'inbox','kind':'pin_changed'} and
              set(message)=={'notification','data','android','token'},'FCM には固定文言と遷移先のみ')
        fake('UNREGISTERED'); nid=notify()
        check(worker('push')==200 and sql(f"select count(*) from private.push_devices where person_id='{PEOPLE[0]}';")=='0','FCM 無効登録を削除')
        fake('')
    for reason in ['BadDeviceToken','Unregistered','DeviceTokenNotForTopic']:
        rpc('push_registration',{'action':'register','environment':'development','token':'ab12'})
        fake(reason); nid=notify(); check(worker('push')==200,'APNs拒否を処理')
        check(sql(f"select count(*) from private.push_devices where person_id='{PEOPLE[0]}';")=='0',reason+' で登録削除')
    rpc('push_registration',{'action':'register','environment':'development','token':'ab12'})
    fake('InternalServerError'); nid=notify()
    for i,delay in enumerate(C['push_retry_seconds']):
        check(worker('push')==200,'失敗を記録')
        state=outbox(nid)
        seconds=float(sql(f"select extract(epoch from(next_attempt_at-clock_timestamp())) from private.push_outbox where notification_id='{nid}';"))
        check(state['state']=='pending' and state['attempts']==i+1 and delay-5 < seconds <= delay,'指定間隔 '+str(delay))
        sent=len(fake()['records']); worker('push')
        check(len(fake()['records'])==sent,'次回時刻より前は送らない')
        sql(f"update private.push_outbox set next_attempt_at=now()-interval '1 second' where notification_id='{nid}';")
    check(worker('push')==200 and outbox(nid)['state']=='cancelled','3回の再送後に中止')
    fake(''); time.sleep(0.1)
    check(fake()['opened']==fake()['closed'],'EdgeのHTTP/2接続もすべて終了')
    # pg_net → Edge の秘密付き呼び出し。値はログに出さない。
    sql(f"select vault.create_secret('http://kong:8000/functions/v1/maintenance','maintenance_url'); select vault.create_secret('{SECRET}','maintenance_secret');")
    nid=notify()
    for _ in range(40):
        if outbox(nid)['state']=='sent': break
        time.sleep(0.25)
    check(outbox(nid)['state']=='sent','新規通知からpg_netがEdgeを呼ぶ')
    sql("delete from vault.secrets where name in ('maintenance_url','maintenance_secret');")
    # Storage API で画像を用意し、後始末で実ファイルがなくなることを確認。
    for bucket in ['avatars','street-icons']:
        path=PEOPLE[0]+'/cleanup.jpg' if bucket=='avatars' else str(uuid.uuid4())+'.jpg'
        if bucket=='street-icons':
            sql(f"insert into private.street_icons(owner_id,street_id,path) values('{PEOPLE[0]}','{street}','{path}');")
        req=urllib.request.Request(STATUS['API_URL']+'/storage/v1/object/'+bucket+'/'+path,data=JPEG,headers={'apikey':STATUS['SECRET_KEY'],'Authorization':'Bearer '+STATUS['SECRET_KEY'],'Content-Type':'image/jpeg'},method='POST')
        with urllib.request.urlopen(req) as r: check(r.status==200,'清掃用JPEGを作成')
        FILES.append((bucket,path))
    opaque_path=path
    ticket=rpc('withdraw_prepare')['ticket']; rpc('withdraw_confirm',{'ticket':ticket})
    rpc('time',status=403,word='membership_required')
    check(worker('withdrawals')==200,'後始末を実行')
    check(sql(f"select count(*) from auth.users where id='{PEOPLE[0]}';")=='0','Auth行・セッションをDBで削除')
    check(sql(f"select count(*) from storage.objects where name like '{PEOPLE[0]}/%';")=='0','画像をStorage APIで削除')
    check(sql(f"select count(*) from storage.objects where bucket_id='street-icons' and name='{opaque_path}';")=='0','P-18: 持ち主を含まない画像も退会で削除')
    check(sql(f"select count(*) from private.withdrawals where person_id='{PEOPLE[0]}';")=='0','完了した退会記録を消す')
    # 同じメールアドレスを Auth にもう一度登録でき、新しい人になる。
    recreated=admin_request('/auth/v1/admin/users', {'email':PEOPLE[0]+'@example.invalid','email_confirm':True})
    check(recreated['id']!=PEOPLE[0],'§11-3 同じメールでも新しいID')
    PEOPLE.append(recreated['id'])
    state=json.loads(sql(f"select private.account_access('{recreated['id']}');"))
    check(state['status']=='unregistered' and not state['consented'],'§11-3 新しい会員登録と招待が必要')
    # 通常清掃も実際の Storage API を使う。
    path=PEOPLE[2]+'/unpublished.jpg'
    req=urllib.request.Request(STATUS['API_URL']+'/storage/v1/object/avatars/'+path,data=JPEG,headers={'apikey':STATUS['SECRET_KEY'],'Authorization':'Bearer '+STATUS['SECRET_KEY'],'Content-Type':'image/jpeg'},method='POST')
    with urllib.request.urlopen(req) as r: check(r.status==200,'未公開JPEGを作成')
    sql(f"begin; set local session_replication_role=replica; update storage.objects set updated_at=now()-make_interval(hours=>{C['cleanup_hours']})-interval '1 second' where bucket_id='avatars' and name='{path}'; commit;")
    check(worker('cleanup')==200,'未公開画像をAPIで清掃')
    check(sql(f"select count(*) from storage.objects where bucket_id='avatars' and name='{path}';")=='0','未公開画像のファイル削除')
    # 新規の見本だけを試験後に消せるように、IDを覚える。
    review_street=next(x for x in streets if x['review'])
    if review_street['area_xy'] is None:
        REVIEW_RESTORE=review_street['id']
        sql(f"update private.streets set area_xy='[{{\"x\":-100,\"y\":-100}},{{\"x\":100,\"y\":-100}},{{\"x\":100,\"y\":100}},{{\"x\":-100,\"y\":100}}]' where id='{REVIEW_RESTORE}';")
    existing_samples=set(json.loads(sql("select coalesce(json_agg(person_id),'[]') from private.review_samples;")))
    check(worker('review')==200,'Edgeで見本を再作成し小さなJPEGを送信')
    samples=json.loads(sql("select coalesce(json_agg(person_id),'[]') from private.review_samples;"))
    check(len(samples)==3,'見本3人')
    for sample in samples:
        if sample not in existing_samples: SAMPLE_PEOPLE.append(sample)
    check(sql("select count(*) from storage.objects o where (o.bucket_id='avatars' and exists(select 1 from private.review_samples r join private.profiles p on p.id=r.person_id where p.avatar_path=o.name)) or (o.bucket_id='street-icons' and exists(select 1 from private.review_samples r join private.street_icons i on i.owner_id=r.person_id where i.path=o.name and i.published));")=='6','見本の写真とアイコン6ファイル')
    # 障害は5分後。テスト用トリガーがDBの後始末だけ失敗させる。
    sql("create function private.p16_test_failure() returns trigger language plpgsql as $$ begin raise exception 'synthetic_failure'; end $$; create trigger p16_test_failure before delete on private.members for each row execute function private.p16_test_failure();")
    ticket=rpc('withdraw_prepare',person=1)['ticket']; rpc('withdraw_confirm',{'ticket':ticket},person=1)
    check(worker('withdrawals')==200,'後始末の障害を受理')
    delay=float(sql(f"select extract(epoch from(next_attempt_at-clock_timestamp())) from private.withdrawals where person_id='{PEOPLE[1]}';"))
    check(C['withdraw_retry_seconds']-5<delay<=C['withdraw_retry_seconds'],'5分後を記録')
    sql('drop trigger p16_test_failure on private.members; drop function private.p16_test_failure();')
    worker('withdrawals')
    check(sql(f"select count(*) from auth.users where id='{PEOPLE[1]}';")=='1','時刻前は後始末しない')
    sql(f"update private.withdrawals set next_attempt_at=now()-interval '1 second' where person_id='{PEOPLE[1]}';")
    worker('withdrawals')
    check(sql(f"select count(*) from auth.users where id='{PEOPLE[1]}';")=='0','再試行で完了')
finally:
    # 合成データだけを後始末する。秘密を出力しない。
    sql('drop trigger if exists p16_test_failure on private.members; drop function if exists private.p16_test_failure();')
    sql("delete from vault.secrets where name in ('maintenance_url','maintenance_secret');")
    if REVIEW_RESTORE: sql(f"update private.streets set area_xy=null where id='{REVIEW_RESTORE}';")
    for uid in SAMPLE_PEOPLE:
        sql(f"delete from private.review_samples where person_id='{uid}';")
    for uid in PEOPLE+SAMPLE_PEOPLE:
        sql(f"insert into private.withdrawals(person_id,stage) values('{uid}','data') on conflict(person_id) do update set next_attempt_at=now();")
    try:
        worker('withdrawals')
        for uid in PEOPLE+SAMPLE_PEOPLE:
            check(sql(f"select count(*) from auth.users where id='{uid}';")=='0','合成ユーザーを片付けた')
    finally:
        if json.loads(JOBS): sql('select cron.alter_job(jobid,active:=true) from cron.job where jobid in ('+','.join(str(x) for x in json.loads(JOBS))+');')
        os.killpg(EDGE.pid,signal.SIGTERM)
        EDGE.wait(timeout=15); FAKE.terminate(); FAKE.wait(timeout=15); LOG.close(); ENVFILE.unlink(missing_ok=True)
print(f'P-16 HTTP {COUNT}/{COUNT} 成功')
