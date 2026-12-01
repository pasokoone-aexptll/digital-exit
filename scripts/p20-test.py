#!/usr/bin/env python3
"""P-20: ローカル Supabase と Swift の振り分けを通す。秘密は環境だけで渡す。"""
import base64
import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import uuid

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('walkthrough', ROOT / 'scripts/m0-walkthrough.py')
m0 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m0)
test = m0.Walkthrough()
result = 1
try:
    test.start()
    subprocess.run([sys.executable, str(ROOT / 'scripts/app-local-config.py')], check=True)
    test.login('運営')
    uid = test.people['運営']['id']
    test.sql(f"insert into private.members(id,operator) values ('{uid}',true);")
    test.consent('運営')
    test.setup('運営')
    invitation = test.command('運営', 'invite_create', {})
    email = 'p20-' + uuid.uuid4().hex + '@example.test'
    test.emails.append(email)
    link = test.http('/auth/v1/admin/generate_link', {'type': 'magiclink', 'email': email}, admin=True)
    new_id = str(uuid.UUID(link.get('user', link)['id']))
    env = os.environ.copy()
    for key, value in {'URL': test.status['API_URL'], 'KEY': test.status['ANON_KEY'], 'EMAIL': email,
                       'CODE': link['email_otp'], 'INVITE': invitation['code'],
                       'IMAGE': base64.b64encode(test.image).decode()}.items():
        env['TEST_RUNNER_P20_' + key] = value
    result = subprocess.run(['xcodebuild', 'test', '-quiet', '-project', 'app/DigitalExit.xcodeproj',
        '-scheme', 'DigitalExit', '-destination', os.environ.get('SIMULATOR_DESTINATION', 'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest'),
        '-derivedDataPath', os.environ.get('TASK_BUILD_DIR', str(ROOT/'.build/P-20')), '-only-testing:DigitalExitTests/P20AccountTests',
        '-only-testing:DigitalExitTests/P20TransportTests', '-only-testing:DigitalExitTests/P20IntegrationTests',
        'CODE_SIGNING_ALLOWED=YES', 'CODE_SIGN_IDENTITY=-', *sys.argv[1:]], cwd=ROOT, env=env).returncode
finally:
    # Swift が公開途中で失敗しても、この試験の利用者に属する Storage だけ片付ける。
    if 'new_id' in locals():
        for bucket in test.objects:
            items = test.http('/storage/v1/object/list/' + bucket, {'prefix': new_id + '/'}, admin=True)
            test.objects[bucket].extend(new_id + '/' + item['name'] for item in items)
    test.cleanup()
sys.exit(result)
