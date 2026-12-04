#!/usr/bin/env python3
"""P-34b の Auth 実通信。架空アドレスとコードは環境だけで渡し、出力しない。"""
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import urllib.request
import uuid
ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('config', ROOT/'scripts/app-local-config.py')
config = importlib.util.module_from_spec(spec)
spec.loader.exec_module(config)
status = config.local_status()
assert status['API_URL'] == 'http://127.0.0.1:56321'
def request(path, body=None, method='POST'):
    req = urllib.request.Request(status['API_URL']+path, data=None if body is None else json.dumps(body).encode(), method=method,
        headers={'apikey': status['ANON_KEY'], 'Authorization': 'Bearer '+status['SERVICE_ROLE_KEY'], 'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req) as response: return json.loads(response.read() or '{}')
    except Exception: raise RuntimeError('ローカル Auth fixture の操作失敗（応答非表示）') from None
uid = None
emails = [uuid.uuid4().hex + '@' + 'example.com' for _ in range(2)]
try:
    link = request('/auth/v1/admin/generate_link', {'type': 'magiclink', 'email': emails[0]})
    uid = str(uuid.UUID(link.get('user', link)['id']))
    env = os.environ.copy()
    for key, value in {'URL': status['API_URL'], 'KEY': status['ANON_KEY'], 'MAIL': status['MAILPIT_URL'], 'OLD': emails[0], 'NEW': emails[1], 'CODE': link['email_otp']}.items():
        env['TEST_RUNNER_P34B_'+key] = value
    result = subprocess.run(['xcodebuild', 'test', '-quiet', '-project', 'app/DigitalExit.xcodeproj', '-scheme', 'DigitalExit',
        '-destination', os.environ.get('SIMULATOR_DESTINATION', 'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest'),
        '-derivedDataPath', os.environ.get('TASK_BUILD_DIR', str(ROOT/'.build/P-34b')), '-only-testing:DigitalExitTests/P34bIntegrationTests',
        'CODE_SIGNING_ALLOWED=YES', 'CODE_SIGN_IDENTITY=-', *sys.argv[1:]], cwd=ROOT, env=env)
finally:
    if uid: request('/auth/v1/admin/users/'+uid, method='DELETE')
    try:
        with urllib.request.urlopen(status['MAILPIT_URL']+'/api/v1/messages') as response: messages = json.load(response)['messages']
        ids = [m['ID'] for m in messages if any(to.get('Address') in emails for to in m.get('To', []))]
        if ids:
            req = urllib.request.Request(status['MAILPIT_URL']+'/api/v1/messages', data=json.dumps({'IDs': ids}).encode(), method='DELETE', headers={'Content-Type': 'application/json'})
            with urllib.request.urlopen(req): pass
    except Exception: raise RuntimeError('試験メールの清掃失敗（応答非表示）') from None
sys.exit(result.returncode)
