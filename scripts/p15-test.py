#!/usr/bin/env python3
"""P-15 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
        raise RuntimeError('P-15 SQL 失敗（内容は表示しない）')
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
    operations = {
        'op_members': {}, 'op_member_suspend': {'id':PEOPLE[1],'suspended':False},
        'op_member_restrict': {'id':PEOPLE[1],'until':None},
        'op_invite_policy': {'id':PEOPLE[1],'weekly_limit':C['invite_weekly_limit'],'paused':False},
        'op_invites': {}, 'op_invite_disable': {'id':str(uuid.uuid4())},
        'op_reports': {'state':'open'}, 'op_report_get': {'id':str(uuid.uuid4())},
        'op_report_resolve': {'id':str(uuid.uuid4()),'resolution':'handled'},
        'op_message_delete': {'report_id':str(uuid.uuid4())},
        'op_pin_delete': {'report_id':str(uuid.uuid4())}, 'op_image_hide': {'report_id':str(uuid.uuid4())},
        'op_filter_words': {}, 'op_filter_words_set': {'add':[],'remove':[]},
        'op_policy_raise': {'version':'p15-http'},
    }
    reads = {'op_members','op_invites','op_reports','op_report_get','op_filter_words'}
    for op, body in operations.items():
        rpc(op, body, status=403, word='operator_required')
        rpc(op, body, person=4, status=403, word='membership_required')
        code, result = request('/rest/v1/rpc/street_api', {'operation':op,'payload':body})
        check(code==401 and result['message']=='unauthorized',op+' 未ログイン')
        rpc(op, body|{'unexpected':True}, person=2, status=422, word='invalid_input')
        if op not in reads:
            rpc(op, body, person=2, status=422, word='invalid_input')
            rpc(op, body|{'reason':'x'*(C['operator_reason_max']+1)}, person=2, status=422, word='invalid_input')
    before = sql(f"select count(*) from private.operator_log where operator_id='{PEOPLE[2]}';")
    for op in reads-{'op_report_get'}:
        rpc(op, operations[op],person=2)
    check(sql(f"select count(*) from private.operator_log where operator_id='{PEOPLE[2]}';")==before,'一覧は記録なし')
    # Storage の GET を含め、実入口から現在の写真とアイコンを停止。
    profile=rpc('profile_get',person=1)
    upload('avatars',profile['avatar_upload_path'],1)
    profile=rpc('profile_avatar_set',{'path':profile['avatar_upload_path']},1)
    icon=rpc('street_icon_prepare',person=1)
    upload('street-icons',icon['upload_path'],1)
    rpc('street_icon_publish',{'id':icon['id']},1)
    version=rpc('street_icon_get',person=1)['contribution_version']
    reports=[]
    for kind,target,ver,bucket,path in [
        ('avatar',PEOPLE[1],profile['avatar_version'],'avatars',profile['avatar_path']),
        ('street_icon',icon['id'],version,'street-icons',icon['upload_path'])]:
        rid=rpc('report_create',{'target_kind':kind,'target_id':target,'version':ver,'reason':'other'})['id']
        reports.append(rid)
        check(download(bucket,path,0)==200,'停止前は会員が画像取得可')
        check(rpc('op_report_get',{'id':rid},2)['evidence']['version']==ver,'証拠の版')
        rpc('op_image_hide',{'report_id':rid,'reason':'合成の理由'},2)
        check(download(bucket,path,0)!=200,'停止後は会員が画像取得不可')
        check(download(bucket,path,2)==200,'運営だけ証拠の取得可')
    check(rpc('profile_view',{'id':PEOPLE[1]})['person']['avatar_path'] is None,'停止写真は既定')
    check(set(rpc('account_access',person=1)['hidden_images'])=={'avatar','street_icon'},'差し替え要求')
    # 2人の運営が同時に片付けても、通知・記録は1件。
    sql(f"update private.members set operator=true where id='{PEOPLE[0]}';")
    body={'id':reports[0],'resolution':'handled','reason':'合成の理由'}
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        answers=list(pool.map(lambda n:raw('op_report_resolve',body,n),[0,2]))
    check(all(code==200 for code,_ in answers),'並行解決が成功')
    check(sql(f"select count(*) from private.notifications where recipient_id='{PEOPLE[0]}' and kind='report_handled';")=='1','並行解決でも通知1件')
    check(sql(f"select count(*) from private.operator_log where target_id='{reports[0]}' and operation='op_report_resolve';")=='1','並行解決でも記録1件')
    rpc('op_report_resolve',body|{'resolution':'no_action'},2)
    # 利用停止と本人の投稿が競合しても、停止後の参加・投稿は拒否する。
    cid=prepare('chat_send',1)
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        futures=[pool.submit(raw,'op_member_suspend',{'id':PEOPLE[1],'suspended':True,'reason':'合成'},2),
                 pool.submit(raw,'command_execute',{'id':cid,'body':{'body':'合成の本文','mentions':[]}},1)]
        answers=[f.result() for f in futures]
    check(answers[0][0]==200 and answers[1][0] in (200,403),'利用停止と本人投稿を直列化')
    rpc('command_prepare',{'kind':'chat_send'},1,status=403,word='membership_required')
    rpc('op_member_suspend',{'id':PEOPLE[1],'suspended':False,'reason':'合成'},2)
    rpc('op_invite_policy',{'id':PEOPLE[1],'weekly_limit':0,'paused':False,'reason':'合成'},2)
    execute(prepare('invite_create',1),{},1,status=429,word='invite_limit')
    rpc('op_invite_policy',{'id':PEOPLE[1],'weekly_limit':C['invite_weekly_limit'],'paused':True,'reason':'合成'},2)
    execute(prepare('invite_create',1),{},1,status=403,word='invite_paused')
    rpc('op_invite_policy',{'id':PEOPLE[1],'weekly_limit':C['invite_weekly_limit'],'paused':False,'reason':'合成'},2)
    invite=command('invite_create',{},1)
    # command_execute の結果は result に包まれる。
    iid=invite['result']['id'] if 'result' in invite else invite['id']
    rpc('op_invite_disable',{'id':iid,'reason':'合成'},2)
    check(next(i for i in rpc('op_invites',person=2)['invites'] if i['id']==iid)['state']=='revoked','HTTP招待無効化')
    for table in ('members','restrictions','invite_policies','reports','operator_log','filter_words','policy','policy_versions'):
        check(request('/rest/v1/'+table,token=TOKENS[2])[0]==404,table+' 運営にも直接公開しない')
finally:
    # ローカルのテスト用ファイルも残さない。service role はメモリ内だけで使う。
    for bucket in ('avatars','street-icons'):
        paths=[path for b,path in FILES if b==bucket]
        if paths:
            code,_=request('/storage/v1/object/'+bucket,{'prefixes':paths},STATUS['SERVICE_ROLE_KEY'],'DELETE')
            if code!=200:
                raise RuntimeError('試験画像の削除に失敗')
    ids=','.join("'"+p+"'" for p in PEOPLE)
    sql(f"""delete from private.operator_log where operator_id in ({ids});
    delete from private.restrictions where id in ({ids});
    delete from private.invite_policies where person_id in ({ids});
    delete from private.invitations where issuer_id in ({ids});
    delete from private.reports where reporter_id in ({ids}) or target_owner_id in ({ids});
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
print(f'P-15 HTTP {COUNT}/{COUNT} 成功')
