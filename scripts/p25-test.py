#!/usr/bin/env python3
"""本物の受け口をローカル Supabase に接続する。制御 HTTP は loopback と一時の秘密だけ。"""
import importlib.util
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
import uuid
ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('fixture', ROOT/'scripts/m0-walkthrough.py')
module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
test = module.Walkthrough()
server = None
result = 1
try:
    test.start()
    subprocess.run([sys.executable, str(ROOT/'scripts/app-local-config.py')], check=True)
    email = 'p25-'+uuid.uuid4().hex+'@example.test'; test.emails.append(email)
    link = test.http('/auth/v1/admin/generate_link', {'type': 'magiclink', 'email': email}, admin=True)
    uid = str(uuid.UUID(link.get('user', link)['id']))
    test.sql(f"""insert into private.members(id) values('{uid}');
      insert into private.consents values('{uid}','18_plus',false,(select version from private.policy),now());
      insert into private.profiles(id,name,name_normalized,avatar_path) values('{uid}','試験','{uid}','{uid}/avatar.jpg');
      insert into private.street_icons(owner_id,street_id,path,published,published_at)
      select '{uid}',id,'{uid}/icon.jpg',true,now() from private.streets where not review limit 1;""")
    session = test.http('/auth/v1/verify', {'type':'email', 'email':email, 'token':link['email_otp']})
    street = str(uuid.UUID(test.sql('select id from private.streets where not review limit 1;').splitlines()[0]))
    control = secrets.token_hex(32)
    names = subprocess.check_output(['docker','ps','--format','{{.Names}}'], text=True).splitlines()
    realtime = next(n for n in names if n.startswith('supabase_realtime_') and n.endswith('_digital-exit'))
    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *args): pass
        def do_POST(self):
            if self.headers.get('Authorization') != 'Bearer '+control:
                self.send_error(403); return
            try:
                if self.path == '/signal':
                    test.sql(f"""select realtime.send('{{"type":"changed","what":"pin"}}','changed','street:{street}',true);
                      select realtime.send('{{"type":"changed","what":"account"}}','changed','user:{uid}',true);""")
                elif self.path == '/restart':
                    subprocess.run(['docker','restart',realtime], check=True, capture_output=True)
                else:
                    self.send_error(404); return
                self.send_response(200); self.end_headers()
            except Exception:
                self.send_error(500)
    server = HTTPServer(('127.0.0.1',0),Handler)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    env = os.environ.copy()
    for key,value in {'URL':test.status['API_URL'],'KEY':test.status['ANON_KEY'],'TOKEN':session['access_token'],
        'USER':uid,'STREET':street,'CONTROL':f'http://127.0.0.1:{server.server_port}','CONTROL_TOKEN':control}.items():
        env['TEST_RUNNER_P25_'+key] = value
    result = subprocess.run([sys.executable,str(ROOT/'scripts/app-test.py'),
        '-only-testing:DigitalExitTests/P25NotificationTests','-only-testing:DigitalExitTests/P25SocketTests','-only-testing:DigitalExitTests/P25StateTests','-only-testing:DigitalExitTests/P25ExitNotificationTests','-only-testing:DigitalExitTests/P25HeartbeatTests','-only-testing:DigitalExitTests/P25RealtimeIntegrationTests',*sys.argv[1:]],env=env).returncode
finally:
    if server: server.shutdown(); server.server_close()
    test.cleanup()
sys.exit(result)
