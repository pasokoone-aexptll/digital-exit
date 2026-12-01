#!/usr/bin/env python3
"""ローカルの接続設定を、値を表示せず生成する。"""
import json
import subprocess
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent

def local_status():
    result = subprocess.run(['npx', '--no-install', 'supabase', 'status', '-o', 'json'], cwd=ROOT/'backend', capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError('ローカル Supabase の状態を取得できません')
    return json.loads(result.stdout)

if __name__ == '__main__':
    values = local_status()
    url = values['API_URL'].replace('://', ':/$()/')
    path = ROOT/'app/Config/Local.xcconfig'
    path.write_text('SUPABASE_URL = ' + url + '\nSUPABASE_PUBLIC_KEY = ' + values['ANON_KEY'] + '\n')
    path.chmod(0o600)
    print('Local.xcconfig を生成しました（値は非表示）')
