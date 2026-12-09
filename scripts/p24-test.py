#!/usr/bin/env python3
"""P-24 のローカル連携。接続先とコードは実行環境で渡し、表示しない。"""
import importlib.util
import base64
import secrets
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
for source in (ROOT/'app/DigitalExit/Core/Location').glob('*.swift'):
    import re
    assert not re.search(r'\b(print|debugPrint|dump|NSLog|Logger|os_log)\s*\(', source.read_text()), '位置のログ禁止'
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
        raise RuntimeError('P-24 の Auth fixture 操作に失敗（応答は非表示）') from None

def sql(statement):
    result = subprocess.run(['docker', 'exec', '-i', 'supabase_db_digital-exit', 'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'], input=statement, text=True, capture_output=True)
    if result.returncode:
        raise RuntimeError('P-24 の SQL fixture 操作に失敗（応答は非表示）')
    return result.stdout.strip()

email = 'p24-' + str(uuid.uuid4()) + '@example.test'
uid = None
street = str(uuid.UUID(sql("select id from private.streets where not review limit 1;")))
snapshot = base64.b64encode(sql(f"select row_to_json(s) from private.streets s where id='{street}';").encode()).decode()
constants = json.loads(sql('select private.constants();'))
sticker = 'DX1-' + ''.join(secrets.choice('0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ') for _ in range(constants['sticker_id_length']))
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
    sql(f"""update private.streets set area_version=coalesce(area_version,0)+1,
      area_lat_lon='[{{"lat":35.70,"lon":139.70}},{{"lat":35.70,"lon":139.74}},{{"lat":35.75,"lon":139.74}},{{"lat":35.75,"lon":139.70}}]'
      where id='{street}';
      update private.streets s set area_xy=(
        select jsonb_agg(jsonb_build_object('x',extensions.st_x(p),'y',extensions.st_y(p)) order by ordinal)
        from (select ordinal,extensions.st_transform(extensions.st_makepoint((v->>'lon')::float8,(v->>'lat')::float8),
          private.geographic_projection(),private.street_projection()) p
          from jsonb_array_elements(s.area_lat_lon) with ordinality a(v,ordinal)) points)
        where id='{street}';
      insert into private.stickers(sticker_id,street_id,name,place,state)
      values('{sticker}','{street}','試験','{{"lat":35.725,"lon":139.72}}','published');""")
    first = request('/auth/v1/verify', {'type': 'email', 'email': email, 'token': link['email_otp']})
    second_link = request('/auth/v1/admin/generate_link', {'type': 'magiclink', 'email': email})
    second = request('/auth/v1/verify', {'type': 'email', 'email': email, 'token': second_link['email_otp']})
    env = os.environ.copy()
    env['TEST_RUNNER_P24_FIRST'] = json.dumps(first)
    env['TEST_RUNNER_P24_SECOND'] = json.dumps(second)
    for key, value in {'URL': status['API_URL'], 'KEY': status['ANON_KEY'], 'STICKER': sticker}.items():
        env['TEST_RUNNER_P24_' + key] = value
    result = subprocess.run(['xcodebuild', 'test', '-project', 'app/DigitalExit.xcodeproj', '-scheme', 'DigitalExit',
        '-destination', os.environ.get('SIMULATOR_DESTINATION', 'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest'),
        '-derivedDataPath', os.environ.get('TASK_BUILD_DIR', str(ROOT/'.build/P-24')), '-only-testing:DigitalExitTests/P24VisitTests',
        '-only-testing:DigitalExitTests/P24IntegrationTests', 'CODE_SIGNING_ALLOWED=YES', 'CODE_SIGN_IDENTITY=-', *sys.argv[1:]], cwd=ROOT, env=env)
finally:
    try:
        if uid:
            sql(f"""begin;
              delete from private.presence_mode_requests where person_id='{uid}';
              delete from private.presence where person_id='{uid}';
              delete from private.checkin_attempts where person_id='{uid}';
              update private.members set latest_visit_id=null where id='{uid}';
              delete from private.visits where person_id='{uid}';
              delete from private.visit_counts where person_id='{uid}';
              delete from private.messages where author_id='{uid}';
              delete from private.invitations where issuer_id='{uid}';
              delete from private.invite_policies where person_id='{uid}';
              delete from private.rate_counters where person_id='{uid}';
              delete from private.commands where person_id='{uid}';
              delete from private.street_icons where owner_id='{uid}';
              delete from private.profiles where id='{uid}';
              delete from private.consents where id='{uid}';
              delete from private.members where id='{uid}'; commit;""")
            request('/auth/v1/admin/users/'+uid, method='DELETE')
    finally:
        sql(f"""delete from private.stickers where sticker_id='{sticker}';
          with snapshot as (select convert_from(decode('{snapshot}','base64'),'UTF8')::jsonb j)
          update private.streets set area_version=(j->>'area_version')::bigint,
            area_lat_lon=nullif(j->'area_lat_lon','null'),area_xy=nullif(j->'area_xy','null') from snapshot where id='{street}';""")
sys.exit(result.returncode)
