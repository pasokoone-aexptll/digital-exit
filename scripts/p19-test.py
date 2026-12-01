#!/usr/bin/env python3
"""P-19 のローカル連携。接続先とコードは実行環境で渡し、表示しない。"""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import urllib.request
import uuid

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('local_config', ROOT/'scripts/app-local-config.py')
config = importlib.util.module_from_spec(spec)
spec.loader.exec_module(config)
status = config.local_status()
subprocess.run([sys.executable, str(ROOT/'scripts/app-local-config.py')], check=True)
assert status['API_URL'] == 'http://127.0.0.1:56321'

def request(path, body=None, method='POST'):
    req = urllib.request.Request(status['API_URL'] + path,
        data=None if body is None else json.dumps(body).encode(), method=method,
        headers={'apikey': status['ANON_KEY'], 'Authorization': 'Bearer '+status['SERVICE_ROLE_KEY'], 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req) as response:
            return json.loads(response.read() or '{}')
    except Exception:
        raise RuntimeError('P-19 の Auth fixture 操作に失敗（応答は非表示）') from None

def sql(statement):
    result = subprocess.run(['docker', 'exec', '-i', 'supabase_db_digital-exit', 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1'], input=statement, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError('P-19 の SQL fixture 操作に失敗（応答は非表示）')

email = 'p19-' + str(uuid.uuid4()) + '@example.test'
uid = None
try:
    link = request('/auth/v1/admin/generate_link', {'type': 'magiclink', 'email': email})
    uid = str(uuid.UUID(link.get('user', link)['id']))
    sql(f"""begin;
      insert into private.members(id,review) values('{uid}',false);
      insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());
      insert into private.profiles(id,name,name_normalized,avatar_path) values('{uid}','試験','{uid}','{uid}/avatar.jpg');
      insert into private.street_icons(owner_id,street_id,path,published,published_at)
        select '{uid}',id,'{uid}/icon.jpg',true,now() from private.streets where not review limit 1;
      commit;""")
    env = os.environ.copy()
    for key, value in {'URL': status['API_URL'], 'KEY': status['ANON_KEY'], 'EMAIL': email, 'CODE': link['email_otp']}.items():
        env['TEST_RUNNER_P19_' + key] = value
    result = subprocess.run(['xcodebuild', 'test', '-project', 'app/DigitalExit.xcodeproj', '-scheme', 'DigitalExit',
        '-destination', os.environ.get('SIMULATOR_DESTINATION', 'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest'),
        '-derivedDataPath', os.environ.get('TASK_BUILD_DIR', str(ROOT/'.build/P-19')), '-only-testing:DigitalExitTests/P19CoreTests',
        '-only-testing:DigitalExitTests/P19IntegrationTests', 'CODE_SIGNING_ALLOWED=YES', 'CODE_SIGN_IDENTITY=-', *sys.argv[1:]], cwd=ROOT, env=env)
finally:
    if uid:
        sql(f"""delete from private.invitations where issuer_id='{uid}';
          delete from private.invite_policies where person_id='{uid}';
          delete from private.rate_counters where person_id='{uid}';
          delete from private.commands where person_id='{uid}';
          delete from private.street_icons where owner_id='{uid}';
          delete from private.profiles where id='{uid}';
          delete from private.consents where id='{uid}';
          delete from private.members where id='{uid}';""")
        request('/auth/v1/admin/users/'+uid, method='DELETE')
sys.exit(result.returncode)
