#!/usr/bin/env python3
"""Exercise Android onboarding with synthetic users on the local Supabase stack."""
import os
import xml.etree.ElementTree as ET
import base64
import hashlib
import hmac
import json
from pathlib import Path
import subprocess
import time
import urllib.error
import urllib.request
import uuid

ROOT = Path(__file__).resolve().parent.parent
BACKEND = ROOT / 'backend'
CONFIG = ROOT / 'android/app/build/local-test-assets/onboarding.properties'
status = json.loads(subprocess.check_output(['npx', '--no-install', 'supabase', 'status', '-o', 'json'], cwd=BACKEND, stderr=subprocess.DEVNULL))
assert status['API_URL'] == 'http://127.0.0.1:56321', 'local stack only'

def sql(statement):
    result = subprocess.run(['docker', 'exec', '-i', 'supabase_db_digital-exit', 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'],
                            input=statement, text=True, capture_output=True)
    if result.returncode: raise RuntimeError('local fixture SQL failed')
    return result.stdout.strip()

def remove_storage(bucket, paths):
    if not paths: return
    request = urllib.request.Request(status['API_URL']+'/storage/v1/object/'+bucket,
        data=json.dumps({'prefixes':paths}).encode(), method='DELETE',
        headers={'apikey':status['SERVICE_ROLE_KEY'], 'Authorization':'Bearer '+status['SERVICE_ROLE_KEY'], 'Content-Type':'application/json'})
    with urllib.request.urlopen(request, timeout=60) as response:
        if response.status != 200: raise RuntimeError('local storage cleanup failed')

def b64(value):
    return base64.urlsafe_b64encode(json.dumps(value).encode()).decode().rstrip('=')

def jwt(person):
    header = b64({'alg':'HS256','typ':'JWT'})
    claims = b64({'role':'authenticated','sub':person,'session_id':person,'exp':int(time.time())+3600})
    unsigned = header+'.'+claims
    signature = base64.urlsafe_b64encode(hmac.new(status['JWT_SECRET'].encode(), unsigned.encode(), hashlib.sha256).digest()).decode().rstrip('=')
    return unsigned+'.'+signature

def rpc(operation, payload, token):
    request = urllib.request.Request(status['API_URL']+'/rest/v1/rpc/street_api',
        data=json.dumps({'operation':operation,'payload':payload}).encode(),
        headers={'apikey':status['ANON_KEY'],'Authorization':'Bearer '+token,'Content-Type':'application/json'})
    try:
        with urllib.request.urlopen(request, timeout=60) as response: return json.load(response)
    except urllib.error.HTTPError as error:
        raise RuntimeError(f'local fixture API failed: {operation} ({error.code})') from None

inviter, recipient = str(uuid.uuid4()), str(uuid.uuid4())
CONFIG.parent.mkdir(parents=True, exist_ok=True)
if CONFIG.exists(): raise RuntimeError("Previous local test fixture still exists")
created = False
try:
    created = True
    sql(f"""begin;
      insert into auth.users(id) values('{inviter}'),('{recipient}');
      insert into auth.sessions(id,user_id) values('{inviter}','{inviter}'),('{recipient}','{recipient}');
      insert into private.members(id) values('{inviter}');
      insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version)
        values('{inviter}','Android準備','{inviter}','{inviter}/avatar.jpg',now());
      insert into private.street_icons(owner_id,street_id,path,published)
        select '{inviter}',id,'{inviter}/icon.jpg',true from private.streets where not review;
      insert into private.consents(id,age_band,guardian_declared,policy_version,accepted_at)
        select '{inviter}','18_plus',false,version,now() from private.policy;
      commit;""")
    issuer_token = jwt(inviter)
    prepared = rpc('command_prepare', {'kind':'invite_create'}, issuer_token)
    issued = rpc('command_execute', {'id':prepared['id'],'body':{}}, issuer_token)
    assert len(issued['code']) == 16
    extra = '\n'.join([f'localTest.token={jwt(recipient)}', f'localTest.user={recipient}',
                       f'localTest.session={recipient}', f'localTest.invite={issued["code"]}'])+'\n'
    with CONFIG.open('x') as fixture:
        CONFIG.chmod(0o600)
        fixture.write(extra)
    run = subprocess.run(['bash','scripts/android-check.sh','--fixture-ready'], cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    print('\n'.join(run.stdout.splitlines()[-12:]))
    if run.returncode:
        for line in run.stdout.splitlines():
            if 'Error:' in line or 'FAILED' in line or line.startswith('e: ') or 'Test.kt:' in line:
                print(line[:200])
        raise RuntimeError('Android local onboarding test failed')
    reports = (ROOT/'android/app/build/outputs/androidTest-results/connected').rglob('TEST-*.xml')
    cases = [case for path in reports for case in ET.parse(path).iter('testcase')
             if case.get('classname') == 'sh.dreamcloud.exit.LocalOnboardingTest'
             and case.get('name') == 'inviteThroughFullSetupWithLocalSupabase']
    if not cases or any(any(child.tag in ('skipped','error','failure') for child in case) for case in cases):
        raise RuntimeError('Android local onboarding was skipped or failed')
    print('LocalOnboardingTest: 1/1 executed and passed')
    for folder in ('outputs/androidTest-results/connected','test-results/testDebugUnitTest'):
        suites = [ET.parse(xml).getroot() for xml in (ROOT/'android/app/build'/folder).rglob('TEST-*.xml')]
        totals={key: sum(int(s.get(key, 0)) for s in suites) for key in ('tests','failures','errors','skipped')}
        print(folder, totals)
        if not totals['tests'] or any(totals[k] for k in ('skipped','failures','errors')):
            raise RuntimeError('Incomplete Android suite')
finally:
    CONFIG.unlink(missing_ok=True)
    if created:
        for bucket in ('avatars', 'street-icons'):
            names = sql(f"select name from storage.objects where bucket_id='{bucket}' and split_part(name,'/',1) in ('{recipient}','{inviter}');")
            remove_storage(bucket, names.splitlines() if names else [])
        sql(f"""delete from private.invitations where issuer_id='{inviter}';
          delete from private.commands where person_id in ('{inviter}','{recipient}');
          delete from private.rate_counters where person_id in ('{inviter}','{recipient}');
          delete from private.daily_icons where person_id in ('{inviter}','{recipient}');
          delete from private.street_icons where owner_id in ('{inviter}','{recipient}');
          delete from private.profiles where id in ('{inviter}','{recipient}');
          delete from private.members where id in ('{inviter}','{recipient}');
          delete from auth.users where id in ('{inviter}','{recipient}');""")
    env = os.environ.copy()
    env.setdefault('ANDROID_HOME', str(Path.home()/'Library/Android/sdk'))
    env.setdefault('JAVA_HOME', '/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home')
    subprocess.run(['./gradlew', ':app:clean'], cwd=ROOT/'android', env=env, check=True, stdout=subprocess.DEVNULL)
