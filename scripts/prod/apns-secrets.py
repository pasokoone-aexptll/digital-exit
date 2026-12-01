#!/usr/bin/env python3
"""オーナーが実行する APNs 秘密の配置。値・ファイル名は表示しない。"""
import json
import os
from pathlib import Path
import re
import tempfile
import common

DIRECTORY = common.ROOT / 'backend/supabase/functions/.secrets'


def contents(key, key_id, team_id):
    if not re.fullmatch('[A-Z0-9]{10}', key_id) or not re.fullmatch('[A-Z0-9]{10}', team_id):
        raise ValueError('ID の形式が違います。')
    if not re.fullmatch(r'-----BEGIN PRIVATE KEY-----\s+[A-Za-z0-9+/=\s]+-----END PRIVATE KEY-----\s*', key):
        raise ValueError('p8 の形式が違います。')
    return '\n'.join(name + '=' + json.dumps(value) for name, value in
        [('APNS_PRIVATE_KEY', key), ('APNS_KEY_ID', key_id), ('APNS_TEAM_ID', team_id)]) + '\n'


def main():
    files = list(DIRECTORY.glob('*.p8'))
    if len(files) != 1 or files[0].is_symlink():
        raise ValueError('.secrets に p8 を1つ置いてください。')
    key = files[0].read_text()
    text = contents(key, common.hidden('Key ID'), common.hidden('Team ID'))
    DIRECTORY.mkdir(parents=True, exist_ok=True)
    os.chmod(DIRECTORY, 0o700)
    target = DIRECTORY / '.env'
    fd, temporary = tempfile.mkstemp(dir=DIRECTORY, suffix='.env')
    try:
        with os.fdopen(fd, 'w') as stream:
            stream.write(text)
        os.replace(temporary, target)
    finally:
        Path(temporary).unlink(missing_ok=True)
    print('手元の秘密を .secrets/.env に保存しました。')
    ref = common.project_ref()
    common.confirm('選んだ本番プロジェクトの APNs 秘密3項目を更新します。')
    common.cli('secrets', 'set', '--remote='+ref, '--yes', '--env-file', str(target), secrets=(key,))
    print('本番の APNs 秘密3項目を設定しました。')


if __name__ == '__main__':
    common.guarded_main(main)
