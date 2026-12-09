#!/usr/bin/env python3
"""P-22: オーナーの端末で署名ビルドし、選んだ iPhone に入れる。"""
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import common

WORK = common.ROOT / '.build/P-22/device'
CONFIG = common.ROOT / 'app/Config/Production.xcconfig'


def run(args):
    # ビルド設定や端末識別子をログに転記しない。
    result = subprocess.run(args, cwd=common.ROOT, text=True, capture_output=True)
    if result.returncode:
        common.preview(result.stderr, diagnostics=True)
        raise ValueError('端末の操作が失敗しました。')
    return result.stdout


def configuration(ref, team, key):
    if not re.fullmatch('[A-Z0-9]{10}', team) or not re.fullmatch(r'sb_publishable_[A-Za-z0-9_-]+', key):
        raise ValueError('Team ID または公開キーの形式を確認してください。')
    # xcconfig の // コメントを避ける。
    return f'SUPABASE_URL = https:/$()/{ref}.supabase.co\nSUPABASE_PUBLIC_KEY = {key}\nDEVELOPMENT_TEAM = {team}\nCODE_SIGN_STYLE = Automatic\nPRODUCT_BUNDLE_IDENTIFIER = sh.dreamcloud.exit\n'


def connected_iphones(devices):
    return [d for d in devices
            if d.get('hardwareProperties', {}).get('deviceType') == 'iPhone'
            and d.get('connectionProperties', {}).get('transportType') not in (None, 'sameMachine')
            and d.get('connectionProperties', {}).get('tunnelState') in ('connected', 'disconnected')]


def main():
    ref = common.project_ref()
    team = input('Apple Developer Team ID: ').strip()
    if not re.fullmatch('[A-Z0-9]{10}', team):
        raise ValueError('Team ID の形式を確認してください。')
    WORK.mkdir(parents=True, exist_ok=True)
    common.WORK = WORK
    keys = json.loads(common.cli('projects', 'api-keys', '--remote='+ref, '--output', 'json'))
    key = next(k['api_key'] for k in keys if k.get('api_key', '').startswith('sb_publishable_'))
    text = configuration(ref, team, key)
    # 新規・上書きともに他の利用者から読めない権限で保存する。
    with tempfile.NamedTemporaryFile(mode='w', dir=CONFIG.parent, delete=False) as file:
        file.write(text)
        temporary = Path(file.name)
    os.replace(temporary, CONFIG)
    with tempfile.TemporaryDirectory(dir=WORK) as directory:
        devices_path = Path(directory)/'devices.json'
        run(['xcrun', 'devicectl', 'list', 'devices', '--json-output', str(devices_path)])
        devices = connected_iphones(json.loads(devices_path.read_text())['result']['devices'])
        if not devices:
            print('接続済みの iPhone がありません。信頼・開発者モードを確認してください。')
            raise SystemExit(1)
        for index, device in enumerate(devices, 1):
            print(f"{index}: {device['deviceProperties'].get('name', 'iPhone')}")
        selection = int(input('インストール先の番号: '))
        if not 1 <= selection <= len(devices):
            raise ValueError('番号が範囲外です。')
        identifier = devices[selection-1]['identifier']
        print('署名付きの実機ビルドを作っています。')
        run(['xcodebuild', '-quiet', '-project', 'app/DigitalExit.xcodeproj', '-scheme', 'DigitalExit',
             '-configuration', 'Debug', '-destination', 'generic/platform=iOS', '-derivedDataPath', str(WORK),
             '-xcconfig', str(CONFIG), '-allowProvisioningUpdates', 'build'])
        run(['xcrun', 'devicectl', 'device', 'install', 'app', '--device', identifier,
             str(WORK/'Build/Products/Debug-iphoneos/DigitalExit.app')])
        run(['xcrun', 'devicectl', 'device', 'process', 'launch', '--device', identifier, 'sh.dreamcloud.exit'])
        print('iPhone にインストールして起動しました。')


if __name__ == '__main__':
    common.guarded_main(main)
