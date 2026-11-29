#!/usr/bin/env python3
"""ローカル検証だけの実行器。鍵はメモリと子プロセスの環境に限る。"""
import json
import os
from pathlib import Path
import subprocess
import sys
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

root = Path(__file__).resolve().parent.parent
status = json.loads(subprocess.check_output(
    ['npx', '--no-install', 'supabase', 'status', '-o', 'json'], cwd=root / 'backend', stderr=subprocess.DEVNULL))
assert status['API_URL'] == 'http://127.0.0.1:56321'
# シミュレーターからサーバー側の切断を起こすためだけの一時的な入口。
class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        if self.path != '/restart':
            self.send_error(404)
            return
        result = subprocess.run(['docker', 'restart', realtime], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.send_response(200 if result.returncode == 0 else 500)
        self.end_headers()

names = subprocess.check_output(['docker', 'ps', '--format', '{{.Names}}'], text=True).splitlines()
realtime = next(name for name in names if name.startswith('supabase_realtime_') and name.endswith('_digital-exit'))
server = HTTPServer(('127.0.0.1', 0), Handler)
threading.Thread(target=server.serve_forever, daemon=True).start()
env = os.environ.copy()
for key, value in {'API_URL': status['API_URL'], 'ANON_KEY': status['ANON_KEY'],
                   'SERVICE_ROLE_KEY': status['SERVICE_ROLE_KEY'],
                   'CONTROL_URL': f'http://127.0.0.1:{server.server_port}'}.items():
    env['TEST_RUNNER_P02_' + key] = value
try:
    result = subprocess.run(['xcodebuild', 'test', '-project', 'app/DigitalExit.xcodeproj',
        '-scheme', 'DigitalExit', '-destination', os.environ.get('SIMULATOR_DESTINATION',
        'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest'),
        '-derivedDataPath', str(root / '.build/P-02'), 'CODE_SIGNING_ALLOWED=NO', *sys.argv[1:]], cwd=root, env=env)
    sys.exit(result.returncode)
finally:
    server.shutdown()
    server.server_close()
