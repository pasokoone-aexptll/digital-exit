#!/usr/bin/env python3
"""P-06 の HTTP 試験。鍵は status からメモリ内だけで取得する。"""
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
import urllib.parse
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STATUS = json.loads(subprocess.check_output(['npx', '--no-install', 'supabase', 'status', '-o', 'json'], cwd=ROOT/'backend', stderr=subprocess.DEVNULL))
assert STATUS['API_URL'] == 'http://127.0.0.1:56321'
COUNT = 0
PEOPLE = [str(uuid.uuid4()) for _ in range(4)]
TOKENS = []
OBJECTS = {'avatars': [], 'street-icons': []}


def check(value, label):
    global COUNT
    if not value:
        raise AssertionError(label)
    COUNT += 1
    print(f'ok {COUNT} - {label}', flush=True)


def sql(statement):
    result = subprocess.run(['docker', 'exec', '-i', 'supabase_db_digital-exit', 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'], input=statement, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError('P-06 SQL 失敗（内容は表示しない）')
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


def upload(bucket, path, person=0, data=None, mime='image/jpeg'):
    if path not in OBJECTS[bucket]:
        OBJECTS[bucket].append(path)
    return request('/storage/v1/object/'+bucket+'/'+path, JPEG if data is None else data, TOKENS[person], 'POST', mime, True)[0]


def download(bucket, path, person=0):
    return request('/storage/v1/object/authenticated/'+bucket+'/'+path, token=TOKENS[person])[0]


JPEG = base64.b64decode('/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQAAAABAAAAAaADAAQAAAABAAAAAQAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAAQABAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMAAgICAgICAwICAwUDAwMFBgUFBQUGCAYGBgYGCAoICAgICAgKCgoKCgoKCgwMDAwMDA4ODg4ODw8PDw8PDw8PD//bAEMBAgICBAQEBwQEBxALCQsQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEP/dAAQAAf/aAAwDAQACEQMRAD8A/fyiiigD/9k=')
C = json.loads(sql('select private.constants();'))
try:
    for uid in PEOPLE:
        sql(f"insert into auth.users(id) values('{uid}'); insert into auth.sessions(id,user_id) values('{uid}','{uid}');")
    OPS = ['profile_get','profile_save','profile_avatar_set','street_icon_get','street_icon_prepare','street_icon_publish']
    for op in OPS:
        rpc(op, person=3, status=403, word='membership_required')
    for n, uid in enumerate(PEOPLE[:3]):
        sql(f"insert into private.members(id,review) values('{uid}',{'true' if n==2 else 'false'}); insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());")
    for n in range(3):
        p = rpc('profile_save', {'name': '試験'+str(n)}, n)
        path = p['avatar_upload_path']
        check(upload('avatars',path,n)==200,'初期設定で JPEG を送る')
        check(upload('avatars',path,n)==200,'初期設定でも同じ送り先へ上書きできる')
        check(download('avatars',path,n)!=200,'初期設定中は画像 GET 不可')
        check(upload('avatars',path,3)!=200,'未登録は書けない')
        check(upload('avatars',path,(n+1)%3)!=200,'§9-2 他人の写真送り先へ書けない')
        rpc('profile_avatar_set',{'path':path},n)
        check(upload('avatars',path,n)!=200,'公開済み写真に上書きできない')
        icon=rpc('street_icon_prepare',person=n)
        check(upload('street-icons',icon['upload_path'],n)==200,'街のアイコンに JPEG を送る')
        check(upload('street-icons',icon['upload_path'],n)==200,'街のアイコンの未公開画像へ上書きできる')
        check(upload('street-icons',icon['upload_path'],(n+1)%3)!=200,'§9-2 他人の街アイコンへ書けない')
        rpc('street_icon_publish',{'id':icon['id']},n)
        check(rpc('account_access',person=n)['status']=='active','§2-5 初期設定を完了')
        check(download('avatars',path,n)==200,'公開した JPEG を本人が GET')
        check(download('street-icons',icon['upload_path'],n)==200,'公開した街アイコンを本人が GET')
        check(upload('street-icons',icon['upload_path'],n)!=200,'公開した街アイコンに上書きできない')
    p=rpc('profile_get'); old_path=p['avatar_path']; path=p['avatar_upload_path']
    check(download('avatars',old_path,1)==200,'同じ街の会員は写真を読める')
    check(download('avatars',old_path,2)!=200,'審査用から通常の写真を読めない')
    check(download('avatars',old_path,3)!=200,'§9-2 未登録は写真を読めない')
    icon=rpc('street_icon_get'); old_icon=icon['contribution_path']
    check(download('street-icons',old_icon,1)==200,'同じ街の会員は街アイコンを読める')
    check(download('street-icons',old_icon,2)!=200,'審査用から通常の街アイコンを読めない')
    check(download('street-icons',old_icon,3)!=200,'§9-2 未登録は街アイコンを読めない')
    review=rpc('profile_get',person=2)
    check(download('avatars',review['avatar_path'],0)!=200,'通常から審査用の写真を読めない')
    check(request('/storage/v1/object/public/avatars/'+old_path)[0]!=200,'公開 URL では読めない')
    check(request('/storage/v1/object/sign/avatars/'+old_path,{'expiresIn':60},TOKENS[0])[0]!=200,'署名 URL による権限の持ち出し不可')
    check(upload('avatars',path,data=JPEG+b'\0'*(C['image_max_bytes']+1-len(JPEG)))!=200,'Storage のバイト数上限')
    check(upload('avatars',path,mime='image/png')!=200,'Storage の種類は JPEG のみ')
    check(upload('avatars',path,data=JPEG+b'\0'*(C['image_max_bytes']-len(JPEG)))==200,'Storage の上限ちょうどの JPEG')
    check(download('avatars',path)==200,'利用中は自分の送り先を読める')
    check(download('avatars',path,1)!=200,'他人の未公開写真は読めない')
    rpc('profile_avatar_set',{'path':path})
    check(download('avatars',old_path)!=200,'差し替え前の写真は本人も読めない')
    check(download('avatars',old_path,1)!=200,'差し替え前の写真はほかの人も読めない')
    check(sql(f"select count(*) from private.retired_avatars where owner_id='{PEOPLE[0]}';")=='1','前の写真と差し替え時刻を保存')
    # R21: 同じ会員が赤・青へ2回変更。各送り先には x-upsert で2回送り、後の画像を公開する。
    for encoded in ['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']:
        image = base64.b64decode(encoded)
        before = rpc('profile_get')
        path = before['avatar_upload_path']
        check(upload('avatars', path, data=JPEG) == 200, 'R21 上書き前の画像を送る')
        check(upload('avatars', path, data=image) == 200, 'R21 同じ送り先へ新しい画像を上書き')
        saved = rpc('profile_avatar_set', {'path': path})
        after = rpc('profile_get')
        check(after['avatar_path'] == path == saved['avatar_path'], 'R21 公開パスは今回の送り先')
        check(after['avatar_path'] != before['avatar_path'], 'R21 既存サーバーは公開ごとにパスを更新')
        check(after['avatar_version'] != before['avatar_version'] and after['avatar_version'] == saved['avatar_version'], 'R21 checked_at の版が更新され再取得でも一致')
        query = urllib.parse.urlencode({'v': after['avatar_version']})
        code, body = request('/storage/v1/object/authenticated/avatars/'+path+'?'+query, token=TOKENS[0])
        check(code == 200 and body == image, 'R21 版付き GET のバイト列が今回の画像と一致')
    prepared=rpc('street_icon_prepare'); new_icon=prepared['upload_path']
    check(new_icon==prepared['id']+'.jpg','P-18: 街アイコンのパスに持ち主を含めない')
    check(upload('street-icons',new_icon)==200,'差し替え用 JPEG')
    check(download('street-icons',new_icon)==200,'自分の未公開街アイコンは読める')
    check(download('street-icons',new_icon,1)!=200,'他人の未公開街アイコンは読めない')
    rpc('street_icon_publish',{'id':prepared['id']})
    check(download('street-icons',old_icon,1)!=200,'§9-9 差し替え前の街アイコンは読めない')
    expired=rpc('street_icon_prepare'); ep=expired['upload_path']
    check(upload('street-icons',ep)==200,'期限試験の JPEG')
    sql(f"update private.street_icons set created_at=now()-make_interval(secs=>{C['icon_upload_seconds']})-interval '1 second' where id='{expired['id']}';")
    check(upload('street-icons',ep)!=200,'期限切れの送り先へ書けない')
    check(download('street-icons',ep)!=200,'期限切れの未公開画像は読めない')
    rpc('street_icon_publish',{'id':expired['id']},status=404,word='not_found')
    for state in ['suspended_at','withdrawn_at']:
        sql(f"update private.members set {state}=now() where id='{PEOPLE[0]}';")
        check(download('avatars',path,1)!=200,state+' の写真を読めない')
        check(download('street-icons',new_icon,1)!=200,state+' の街アイコンを読めない')
        check(download('avatars',path)!=200,state+' は本人も読めない')
        for op in OPS:
            rpc(op,status=403,word='membership_required')
        sql(f"update private.members set {state}=null where id='{PEOPLE[0]}';")
    sql(f"update private.profiles set avatar_hidden=true where id='{PEOPLE[0]}'; update private.street_icons set hidden=true,published=false where path='{new_icon}';")
    check(download('avatars',path,1)!=200,'非公開にした版は読めない')
    check(download('street-icons',new_icon,1)!=200,'非公開にした街アイコンは読めない')
    # 同じ名前への並行保存は unique 制約で片方だけ通る。
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        results=list(pool.map(lambda n: request('/rest/v1/rpc/street_api',{'operation':'profile_save','payload':{'name':'競合名前'}},TOKENS[n])[0],[0,1]))
    check(sorted(results)==[200,409],'同じ名前の並行保存は1人だけ成功')
    for op in OPS:
        code,_=request('/rest/v1/rpc/street_api',{'operation':op,'payload':{}},None)
        check(code==401,'未ログイン '+op)
    sql(f"delete from auth.sessions where id='{PEOPLE[0]}';")
    check(download('avatars',path)!=200,'失効したセッションは Storage も拒否')
finally:
    for bucket, paths in OBJECTS.items():
        if paths:
            code,_=request('/storage/v1/object/'+bucket,{'prefixes':paths},STATUS['SERVICE_ROLE_KEY'],'DELETE')
            if code != 200:
                raise RuntimeError('P-06 画像の後始末に失敗')
    for uid in PEOPLE:
        sql(f"delete from private.daily_icons where person_id='{uid}';")
    for uid in PEOPLE:
        sql(f"delete from private.retired_avatars where owner_id='{uid}'; delete from private.street_icons where owner_id='{uid}'; delete from private.profiles where id='{uid}'; delete from private.members where id='{uid}'; delete from auth.users where id='{uid}';")
print(f'P-06 HTTP: {COUNT}/{COUNT} 成功')
