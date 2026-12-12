#!/usr/bin/env python3
"""P-26a: オーナー専用。Release の作成、IPA の検査、確認後の送信。"""
import datetime
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import subprocess
import tempfile
import zipfile
import common

WORK = common.ROOT / '.build/P-26a'
CONFIG = common.ROOT / 'app/Config/Production.xcconfig'
NFC = 'com.apple.developer.nfc.readersession.formats'


def run(args):
    # 生の出力には Team ID・鍵・署名情報がある。成功時も失敗時も転記しない。
    result = subprocess.run(args, cwd=common.ROOT, capture_output=True)
    if result.returncode:
        raise ValueError('外部命令が失敗しました。')
    return result.stdout


def ensure_configuration():
    if CONFIG.exists():
        return
    ref = common.project_ref()
    team = common.hidden('Apple Developer Team ID')
    spec = importlib.util.spec_from_file_location('build_device', common.ROOT/'scripts/prod/build-device.py')
    device = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(device)
    # common.cli の診断表示も使わず、失敗時の鍵の流出を防ぐ。
    keys = json.loads(run([str(common.CLI), '--workdir', str(WORK), 'projects', 'api-keys',
                           '--remote='+ref, '--output', 'json']))
    key = next(k['api_key'] for k in keys if k.get('api_key', '').startswith('sb_publishable_'))
    value = device.configuration(ref, team, key)
    with tempfile.NamedTemporaryFile(mode='w', dir=WORK, delete=False) as file:
        file.write(value)
        temporary = Path(file.name)
    os.replace(temporary, CONFIG)


def build_arguments(folder, number):
    return ['xcodebuild', '-project', 'app/DigitalExit.xcodeproj', '-scheme', 'DigitalExit',
            '-configuration', 'Release', '-destination', 'generic/platform=iOS',
            '-derivedDataPath', str(WORK/'DerivedData'), '-xcconfig', str(CONFIG),
            'CODE_SIGN_STYLE=Automatic', 'CURRENT_PROJECT_VERSION='+number]


def archive_arguments(folder, number):
    return build_arguments(folder, number) + ['-archivePath', str(folder/'DigitalExit.xcarchive'),
                                             '-allowProvisioningUpdates', 'archive']


def export_options(destination, for_app_store=False):
    if destination not in ('export', 'upload'):
        raise ValueError('書き出し先が不正です。')
    return dict(method='app-store-connect', destination=destination, signingStyle='automatic',
                manageAppVersionAndBuildNumber=False, testFlightInternalTestingOnly=not for_app_store,
                uploadSymbols=True)


def export_arguments(folder, destination):
    return ['xcodebuild', '-exportArchive', '-archivePath', str(folder/'DigitalExit.xcarchive'),
            '-exportPath', str(folder/destination), '-exportOptionsPlist',
            str(folder/(destination+'-ExportOptions.plist')), '-allowProvisioningUpdates']


def export(folder, destination, for_app_store=False):
    (folder/(destination+'-ExportOptions.plist')).write_bytes(plistlib.dumps(export_options(destination, for_app_store)))
    run(export_arguments(folder, destination))


def verify_settings(data):
    settings = next(x['buildSettings'] for x in json.loads(data) if x['target'] == 'DigitalExit')
    if (settings.get('CONFIGURATION') != 'Release' or settings.get('APNS_ENVIRONMENT') != 'production'
            or 'DEBUG' in settings.get('SWIFT_ACTIVE_COMPILATION_CONDITIONS', '').split()):
        raise ValueError('Release の Push 設定が不正です。')
    print('Release: Push の登録環境 = production（DEBUG なし）')


def inspect_app(app, label):
    data = plistlib.loads(run(['codesign', '-d', '--entitlements', ':-', str(app)]))
    if data.get(NFC) != ['TAG']:
        raise ValueError('NFC の能力が TAG だけではありません。')
    environment = data.get('aps-environment')
    if environment not in ('development', 'production'):
        raise ValueError('Push の能力がありません。')
    print(f'{label}: NFC = TAG、aps-environment = {environment}')
    return environment


def inspect_ipa(folder):
    ipas = list((folder/'export').glob('*.ipa'))
    if len(ipas) != 1:
        raise ValueError('IPA が1つではありません。')
    with tempfile.TemporaryDirectory(dir=folder) as temporary:
        with zipfile.ZipFile(ipas[0]) as archive:
            archive.extractall(temporary)
        apps = list((Path(temporary)/'Payload').glob('*.app'))
        if len(apps) != 1:
            raise ValueError('アプリが1つではありません。')
        return inspect_app(apps[0], '書き出し後')


def finish(folder, upload, for_app_store=False):
    print('App Store Connect 用の IPA を書き出しています。')
    if for_app_store:
        export(folder, 'export', True)
    else:
        export(folder, 'export')
    environment = inspect_ipa(folder)
    print('IPA の保存先: '+str(folder.relative_to(common.ROOT)/'export'))
    if not upload:
        print('書き出しのみで終了しました。送信前に aps-environment = production を確認してください。')
        return
    if environment != 'production':
        raise ValueError('書き出し後の Push が production ではないため送信しません。')
    common.confirm('書き出し後の aps-environment = production を確認し、Apple にアップロードしますか。')
    print('アップロードしています。失敗した場合は保存済み IPA を Transporter で送れます。')
    export(folder, 'upload')
    print('送信命令が成功しました。App Store Connect で処理結果を確認してください。')


def main():
    import argparse
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--export-only', action='store_true', help='IPA の書き出しだけ行う')
    parser.add_argument('--app-store-export-only', action='store_true', help='公開審査に出せる IPA を書き出し、送信しない')
    args = parser.parse_args()
    os.umask(0o077)
    WORK.mkdir(parents=True, exist_ok=True)
    os.chmod(WORK, 0o700)
    # UTC 秒。残っている成果物より必ず大きくし、同秒の再実行にも対応。
    number = max(int(datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%d%H%M%S')),
                 max((int(p.name)+1 for p in WORK.iterdir() if p.name.isdigit()), default=0))
    folder = WORK/str(number)
    folder.mkdir()
    ensure_configuration()
    print('Release の設定を確認しています。')
    verify_settings(run(build_arguments(folder, str(number))+['-showBuildSettings', '-json']))
    print('署名付き Release アーカイブを作っています。')
    run(archive_arguments(folder, str(number)))
    inspect_app(folder/'DigitalExit.xcarchive/Products/Applications/DigitalExit.app', 'アーカイブ')
    finish(folder, not (args.export_only or args.app_store_export_only), args.app_store_export_only)


if __name__ == '__main__':
    common.guarded_main(main)
