#!/usr/bin/env python3
"""P-26: 手元のメール受け口・同じ運営スクリプト・アプリの報告を通す。"""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
from unittest.mock import patch
import uuid

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT/'scripts/prod'))
import common
import stickers
spec = importlib.util.spec_from_file_location('fixture', ROOT/'scripts/m0-walkthrough.py')
fixture = importlib.util.module_from_spec(spec); spec.loader.exec_module(fixture)
test = fixture.Walkthrough()
count = 0

def check(value, label):
    global count
    if not value:
        raise RuntimeError(label)
    count += 1
    print(f'ok {count} - {label}', flush=True)


def action(client, name, values):
    out = io.StringIO()
    with patch('builtins.input', side_effect=values), contextlib.redirect_stdout(out):
        stickers.run_action(client, name)
    return out.getvalue()


client = None
snapshots = None
session = None
result = 1
try:
    test.start()
    snapshots = test.sql("select jsonb_build_object('streets',(select jsonb_agg(to_jsonb(s)) from private.streets s),'stickers',(select coalesce(jsonb_agg(to_jsonb(s)),'[]'::jsonb) from private.stickers s));")
    email = 'p26-'+uuid.uuid4().hex+'@example.test'; test.emails.append(email)
    user = test.http('/auth/v1/admin/users', {'email':email, 'email_confirm':True}, admin=True)
    uid = str(uuid.UUID(user['id']))
    test.sql(f"""insert into private.members(id,operator) values('{uid}',true);
      insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());
      insert into private.profiles(id,name,name_normalized,avatar_path) values('{uid}','試験','{uid}','{uid}/avatar.jpg');
      insert into private.street_icons(owner_id,street_id,path,published,published_at)
      select '{uid}',id,'{uid}/icon.jpg',true,now() from private.streets where not review;""")
    client = stickers.Client(test.status['API_URL'], test.status['ANON_KEY'])
    def hidden(prompt):
        if 'メールアドレス' in prompt:
            return email
        for _ in range(50):
            listing = test.http('/api/v1/messages', method='GET', mail=True)
            for item in listing.get('messages', []):
                if any(to.get('Address') == email for to in item.get('To', [])):
                    message = test.http('/api/v1/message/'+item['ID'], method='GET', mail=True)
                    match = re.search(r'(?<!\d)\d{'+str(test.otp_length)+r'}(?!\d)', message.get('Text','') or message.get('HTML',''))
                    if match:
                        return match[0]
            time.sleep(.1)
        raise RuntimeError('メールのコードを取得できません')
    original_request = stickers.request
    def capture(*args, **kwargs):
        global session
        answer = original_request(*args, **kwargs)
        if args[2] == '/auth/v1/verify': session = answer
        return answer
    with patch.object(common, 'hidden', side_effect=hidden), patch('builtins.input', return_value='はい'), patch.object(stickers, 'request', side_effect=capture), contextlib.redirect_stdout(io.StringIO()) as output:
        client.login()
    check(client.person == uid and session is not None and not output.getvalue(), 'メール受け口からログイン、秘密の出力なし')
    test.sql(f"update private.members set operator=false where id='{uid}';")
    # ログイン後の権限取り消しも入口で拒否される。
    try:
        client.call('op_stickers'); denied = False
    except Exception: denied = True
    check(denied, '運営の印なしでは一覧を拒否')
    test.sql(f"update private.members set operator=true where id='{uid}';")
    # 運営の印のログイン時確認は同じ Auth 応答を使い、コード再送を避けて確認。
    with patch.object(stickers, 'request', side_effect=[{}, session, {'operator':False,'status':'active'}]), patch.object(common,'hidden',return_value='synthetic'), patch('builtins.input',return_value='はい'):
        try: stickers.Client(client.base,client.key).login(); denied = False
        except ValueError: denied = True
    check(denied, 'ログイン時にも運営の印を検査')
    before = len(client.call('op_stickers')['stickers'])
    try: action(client, 'register', ['test cancel','35.72','139.70','fixture','いいえ'])
    except ValueError: pass
    check(len(client.call('op_stickers')['stickers']) == before, 'はい以外では変更しない')
    limits = json.loads(test.sql('select private.constants();'))
    for name, reason in [('A'*(limits['sticker_name_max']+1),'fixture'), ('bad_name','fixture'), ('valid',''), ('valid','A'*(limits['operator_reason_max']+1)),('valid','line\nbreak')]:
        try: client.register(name, {'lat':35.72,'lon':139.70}, reason); denied = False
        except Exception: denied = True
        check(denied, '名前・理由の規則をサーバーで検査')
    # 応答が失われても、再実行せず同じ受付の結果だけを照会する。
    recovered = {'id':str(uuid.uuid4()), 'sticker_id':'synthetic'}
    with patch.object(client, 'call', side_effect=[{'id':str(uuid.uuid4())}, OSError(), {'completed':True,'result':recovered}]) as calls:
        answer = client.register('valid', {'lat':35.72,'lon':139.70}, 'fixture')
        check(answer == recovered and [c.args[0] for c in calls.call_args_list] == ['command_prepare','command_execute','command_status'], '登録応答の喪失は受付を照会し、重複実行しない')
    ids = []
    for n, (lat,lon) in enumerate(fixture.PLACES[:3]):
        output = action(client, 'register', ['P26 '+str(n),str(lat),str(lon),'fixture','はい'])
        ids.append(json.loads(output)['id'])
    check(len(set(ids)) == 3, '受付でステッカーを登録')
    listing = action(client,'list',[])
    check('"lat"' not in listing and '"lon"' not in listing and '"places"' in listing, '一覧は名前・状態・ID・場所の件数だけ')
    # 同じアプリの書き込み部品からローカルの op_sticker_step まで接続する。
    subprocess.run([sys.executable,str(ROOT/'scripts/app-local-config.py')],check=True)
    env = os.environ.copy()
    for key,value in {'URL':client.base,'KEY':client.key,'SESSION':json.dumps(session),'ID':ids[0]}.items():
        env['TEST_RUNNER_P26_'+key] = value
    result = subprocess.run(['xcodebuild','test','-quiet','-project','app/DigitalExit.xcodeproj','-scheme','DigitalExit',
        '-destination',os.environ.get('SIMULATOR_DESTINATION','platform=iOS Simulator,name=iPhone 16 Pro,OS=latest'),
        '-derivedDataPath',os.environ.get('TASK_BUILD_DIR',str(ROOT/'.build/P-26')),'-only-testing:DigitalExitTests/P26StickerTests',
        '-only-testing:DigitalExitTests/P26IntegrationTests','CODE_SIGNING_ALLOWED=YES','CODE_SIGN_IDENTITY=-'],env=env,cwd=ROOT).returncode
    check(result == 0, 'アプリの単体テストとローカル報告の連携')
    check(next(r for r in client.call('op_stickers')['stickers'] if r['id']==ids[0])['state']=='verified_locked', '書き込み結果が verified_locked になる')
    for ident in ids:
        client.call('op_sticker_step', {'id':ident,'step':'verified_locked','reason':'fixture'})
        action(client,'installed',[ident,'fixture','はい'])
    log_before = test.sql(f"select count(*) from private.operator_log where operator_id='{uid}';")
    preview = json.loads(action(client,'preview',[' '.join(ids)]))
    check(test.sql(f"select count(*) from private.operator_log where operator_id='{uid}';") == log_before, '仮表示は運営記録なし')
    published = json.loads(action(client,'publish',[' '.join(ids),'fixture','はい']))
    check(preview['area'] == published['area'], '設置したステッカーから範囲を公開')
    test.sql('update private.streets set area_version=null,area_lat_lon=null,area_xy=null where review;')
    action(client,'copy-review-area',['fixture','はい'])
    copied = test.sql('select row_to_json(s) from private.streets s where review;')
    check(json.loads(copied)['area_lat_lon'] == published['area'], '審査用の街へ同じ多角形をコピー')
    action(client,'copy-review-area',['fixture','はい'])
    check(test.sql('select row_to_json(s) from private.streets s where review;') == copied, 'コピーの再実行は変更なし')
    check(test.sql(f"select count(*) from private.operator_log where operator_id='{uid}' and operation='copy_review_area';") == '1', 'コピーの運営記録は1行')
    check(test.sql('select count(*) from private.stickers s join private.streets t on t.id=s.street_id where t.review;') == '0', '審査用の街にはステッカーなし')
    test.sql('update private.streets set area_version=null,area_lat_lon=null,area_xy=null;')
    try: action(client,'copy-review-area',['fixture','はい']); denied = False
    except Exception: denied = True
    check(denied, '公開前の範囲はコピーしない')
    for source in (ROOT/'app/DigitalExit/Core/Visit').glob('NFC*.swift'):
        check(not re.search(r'\b(print|debugPrint|dump|NSLog|Logger|os_log)\s*\(',source.read_text()), 'NFC の ID・位置をログに出さない')
finally:
    if client:
        try: client.logout()
        except Exception: print("試験セッションの logout に失敗。Auth fixture の削除を続けます。")
    if snapshots:
        snapshot = common.literal(snapshots)
        test.sql(f"""with snapshot as (select {snapshot}::jsonb j), rows as
          (select r.* from snapshot,jsonb_populate_recordset(null::private.streets,j->'streets') r)
          update private.streets s set area_version=r.area_version,area_lat_lon=r.area_lat_lon,area_xy=r.area_xy from rows r where s.id=r.id;
          with snapshot as (select {snapshot}::jsonb j), rows as
          (select r.* from snapshot,jsonb_populate_recordset(null::private.stickers,j->'stickers') r)
          update private.stickers s set state=r.state,published_place=r.published_place,updated_at=r.updated_at from rows r where s.id=r.id;""")
    test.cleanup()
print(f'P-26 HTTP/script: {count}/{count}',flush=True)
sys.exit(result)
