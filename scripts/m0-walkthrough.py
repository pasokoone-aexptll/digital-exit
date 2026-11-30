#!/usr/bin/env python3
"""M0 の通し試験。python3 scripts/m0-walkthrough.py > 記録先

標準ライブラリだけを使用。普段のローカル Supabase を起動し、
finally でこの試験のデータだけを削除する。他の試験と同時には実行しない。
CLI/Docker の出力や応答全体は、秘密を含むので表示・保存しない。
"""
import contextlib
import json
import math
from pathlib import Path
import re
import secrets
import struct
import subprocess
import sys
import time
import urllib.error
import urllib.request
import uuid


ROOT = Path(__file__).resolve().parent.parent
API_PORT = 56321
MAIL_PORT = 56324
TOTAL = 13
# 池袋付近の合成地点。実在のステッカー・利用者の位置ではない。
PLACES = [(35.72, 139.70), (35.72, 139.72),
          (35.74, 139.72), (35.74, 139.70)]
PIN_PLACE = {'lat': 35.73, 'lon': 139.71}


class Failure(RuntimeError):
    """この試験が作った、秘密を含まない固定の診断だけを記録する。"""


def require(value, label):
    if not value:
        raise Failure(label)


def run(args, *, data=None):
    result = subprocess.run(args, cwd=ROOT / 'backend', input=data,
                            text=True, capture_output=True)
    require(result.returncode == 0, 'ローカル命令の失敗（出力は非表示）')
    return result.stdout


def constants():
    """DB を読まず、migration の最後の定数定義を試験の入力に共用する。"""
    definitions = []
    for path in sorted((ROOT / 'backend/supabase/migrations').glob('*.sql')):
        definitions.extend(re.findall(
            r'create (?:or replace )?function private\.constants\(\).*?'
            r"select\s+'([^']+)'::jsonb;", path.read_text(), re.S | re.I))
    require(bool(definitions), '定数定義が見つからない')
    return json.loads(definitions[-1])


def jpeg():
    """8×8、灰色1成分の baseline JPEG をその場で符号化（EXIF なし）。"""
    def segment(marker, body):
        return bytes([255, marker]) + struct.pack('>H', len(body) + 2) + body
    counts = bytes([1] + [0] * 15)
    return (b'\xff\xd8'
            + segment(0xE0, b'JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00')
            + segment(0xDB, bytes([0] + [1] * 64))
            + segment(0xC0, struct.pack('>BHHBBBB', 8, 8, 8, 1, 1, 0x11, 0))
            + segment(0xC4, b'\x00' + counts + b'\x00' + b'\x10' + counts + b'\x00')
            + segment(0xDA, b'\x01\x01\x00\x00\x3f\x00')
            + b'\x3f\xff\xd9')


class Walkthrough:
    def __init__(self):
        self.project = 'digital-exit'
        self.emails = []
        self.mail_ids = []
        self.objects = {'avatars': [], 'street-icons': []}
        self.street_before = None
        self.status = {}
        self.people = {}
        self.passed = 0
        self.c = constants()
        self.image = jpeg()

    def cli(self, *args):
        return run(['npx', '--no-install', 'supabase', *args])

    def sql(self, statement):
        return run(['docker', 'exec', '-i', 'supabase_db_' + self.project,
                    'psql', '-U', 'postgres', '-At', '-v', 'ON_ERROR_STOP=1'],
                   data=statement).strip()

    @contextlib.contextmanager
    def stage(self, title):
        print(f'\n### {self.passed + 1}. {title}\n', flush=True)
        yield
        self.passed += 1
        print('- 検証：成功。', flush=True)

    def start(self):
        config = (ROOT / 'backend/supabase/config.jsonc').read_text()
        self.otp_length = int(re.search(r'"otp_length":\s*(\d+)', config)[1])
        frequency = re.search(r'"max_frequency":\s*"(\d+)s"', config)
        require(frequency is not None, 'メール再送間隔の設定')
        self.mail_frequency = int(frequency[1])
        print('普段のローカル環境を起動（API 56321、メール受け口 56324）。', flush=True)
        self.cli('start')
        self.cli('migration', 'up', '--local')
        self.sql((ROOT / 'backend/supabase/seed.sql').read_text())
        print('- 準備の DB 直接操作：`scripts/check.sh` と同じ seed を適用。', flush=True)
        self.status = json.loads(self.cli('status', '-o', 'json'))
        require(self.status['API_URL'] == f'http://127.0.0.1:{API_PORT}',
                'ローカル API の確認に失敗')

    def http(self, path, data=None, who=None, method='POST', mime='application/json',
             expected=200, mail=False, label=None, admin=False):
        base = f'http://127.0.0.1:{MAIL_PORT}' if mail else self.status['API_URL']
        headers = {'Content-Type': mime}
        if not mail:
            headers['apikey'] = self.status['ANON_KEY']
        if admin:
            headers['Authorization'] = 'Bearer ' + self.status['SERVICE_ROLE_KEY']
        if who:
            headers['Authorization'] = 'Bearer ' + self.people[who]['token']
        payload = data if isinstance(data, bytes) else (
            None if data is None else json.dumps(data).encode())
        request = urllib.request.Request(base + path, data=payload,
                                         headers=headers, method=method)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                code, raw = response.status, response.read()
                is_json = 'application/json' in response.headers.get('Content-Type', '')
        except urllib.error.HTTPError as error:
            # 応答本文・URL を例外に含めない。
            raise Failure(f'{label or "HTTP"}: HTTP {error.code}') from None
        require(code == expected, f'{label or "HTTP"}: 期待と違う HTTP 状態')
        if label:
            print(f'- {who or "認証"}：{label} — HTTP {method} {code}。', flush=True)
        return json.loads(raw or '{}') if is_json else raw

    def rpc(self, who, operation, payload=None):
        result = self.http('/rest/v1/rpc/street_api',
                           {'operation': operation, 'payload': payload or {}},
                           who, label=f'`{operation}` (`/rest/v1/rpc/street_api`)')
        # 許可した項目だけ出す。コード・本文・名前・メール・URL は出さない。
        keys = ('id', 'status', 'consented', 'operator', 'missing', 'accepted',
                'state', 'area_version', 'entered', 'visit_count', 'result',
                'my_state', 'counts', 'acked')
        summary = {key: result[key] for key in keys if key in result}
        if isinstance(result.get('visit'), dict):
            summary['visit'] = {key: result['visit'][key]
                                for key in ('id', 'state', 'last_seq', 'is_writer')}
        if summary:
            print('  - 答え：`' + json.dumps(summary, ensure_ascii=False) + '`。', flush=True)
        return result

    def command(self, who, kind, body):
        print(f'- 受付の種類：`{kind}`。', flush=True)
        command = self.rpc(who, 'command_prepare', {'kind': kind})
        return self.rpc(who, 'command_execute', {'id': command['id'], 'body': body})

    def login(self, who):
        email = 'm0-' + secrets.token_hex(12) + '@example.test'
        self.emails.append(email)
        # 起動直後は Auth のテンプレートキャッシュが既定本文のことがある。
        # 設定の再送間隔を待ち、同じ宛先に一度だけ再送する。
        for attempt in range(2):
            sent_at = time.monotonic()
            self.http('/auth/v1/otp', {'email': email, 'create_user': True},
                      label='`/auth/v1/otp` コード送信')
            message = None
            for _ in range(50):
                listing = self.http('/api/v1/messages', method='GET', mail=True)
                for item in listing.get('messages', []):
                    if item['ID'] not in self.mail_ids and any(
                            to.get('Address') == email for to in item.get('To', [])):
                        self.mail_ids.append(item['ID'])
                        message = self.http('/api/v1/message/' + item['ID'],
                                            method='GET', mail=True)
                        break
                if message:
                    break
                time.sleep(.1)
            require(message is not None, 'メール受信が時間切れ')
            print('- メール受け口：HTTP GET 一覧・本文。コードをメモリ内で探索'
                  '（DB 直接操作なし、宛先・コード・本文は非表示）。', flush=True)
            # P-04 otp_login と同じ本文選択・桁数照合。
            body = message.get('Text', '') or message.get('HTML', '')
            code = re.search(r'(?<!\d)\d{' + str(self.otp_length) + r'}(?!\d)', body)
            if code:
                break
            require(attempt == 0, 'メールに設定した桁数のコードがない')
            print('- 起動直後の本文にコードなし。Auth 設定の再送間隔を待ち、'
                  '同じ宛先に1回だけ再送する。', flush=True)
            time.sleep(max(0, sent_at + self.mail_frequency - time.monotonic()) + .1)
        print('- メールのコードを取得（値は非表示）。', flush=True)
        session = self.http('/auth/v1/verify',
                            {'email': email, 'token': code[0], 'type': 'email'},
                            label='`/auth/v1/verify` コード確認')
        uid = str(uuid.UUID(session['user']['id']))
        self.people[who] = {'id': uid, 'token': session['access_token']}
        print(f'- {who}：認証成功、人物 ID `{uid}`。', flush=True)
        require(self.rpc(who, 'account_access')['status'] == 'unregistered',
                '新規ログインの状態')

    def consent(self, who):
        policy = self.rpc(who, 'policy_get')
        require(self.rpc(who, 'consent_accept', {
            'age_band': '18_plus', 'guardian_declared': False,
            'policy_version': policy['version'], 'terms_accepted': True,
        })['accepted'], '同意の保存')
        require(self.rpc(who, 'account_access')['consented'], '同意状態')

    def accept(self, who, invitation):
        require(self.rpc(who, 'invite_accept', {'code': invitation['code']})['accepted'],
                '招待の受け取り')
        access = self.rpc(who, 'account_access')
        require(access['status'] == 'setup_required'
                and access['missing'] == ['name', 'avatar', 'street_icon'], '初期設定の順')

    def setup(self, who):
        profile = self.rpc(who, 'profile_save', {'name': 'M0' + who})
        avatar = profile['avatar_upload_path']
        self.upload(who, 'avatars', avatar)
        require(self.rpc(who, 'profile_avatar_set', {'path': avatar})['avatar_path']
                == avatar, '写真の公開')
        icon = self.rpc(who, 'street_icon_prepare')
        self.upload(who, 'street-icons', icon['upload_path'])
        require(self.rpc(who, 'street_icon_publish', {'id': icon['id']})
                ['contribution_path'] == icon['upload_path'], '街のアイコンの公開')
        require(self.rpc(who, 'account_access')['status'] == 'active', '初期設定の完了')

    def upload(self, who, bucket, path):
        self.objects[bucket].append(path)
        self.http('/storage/v1/object/' + bucket + '/' + path, self.image, who,
                  mime='image/jpeg', label=f'Storage `{bucket}` JPEG {len(self.image)} bytes')

    def walkthrough(self):
        with self.stage('運営の用意'):
            self.login('運営')
            uid = self.people['運営']['id']
            # 初回の会員・運営だけはオーナーの代わりに直接登録。
            self.sql(f"insert into private.members(id,operator) values ('{uid}',true);")
            print('- DB 直接操作：オーナーの代わりに最初の会員1人と運営の印を'
                  '`private.members` に登録。HTTP ではない。', flush=True)
            self.consent('運営')
            self.setup('運営')
            require(self.rpc('運営', 'account_access')['operator'], '運営の印')
        with self.stage('A への招待を出す'):
            invitation = self.command('運営', 'invite_create', {})
            require(bool(invitation['id']) and len(invitation['code'])
                    == self.c['invite_length'], '招待の発行')
        with self.stage('A がコードでログイン・同意・招待を受け取る'):
            self.login('A')
            self.consent('A')
            self.accept('A', invitation)
        with self.stage('A の初期設定'):
            self.setup('A')
        with self.stage('B も運営の招待で入り、初期設定を終える'):
            invitation = self.command('運営', 'invite_create', {})
            self.login('B')
            self.consent('B')
            self.accept('B', invitation)
            self.setup('B')
        with self.stage('運営がステッカーと範囲を用意する'):
            before = self.rpc('運営', 'street_get')
            require(before['area'] is None and not before['stickers'],
                    '試験前の街は範囲なしであること')
            self.street_before = before
            require(len(PLACES) >= self.c['area_min_stickers'], 'ステッカー数')
            stickers = []
            for n, (lat, lon) in enumerate(PLACES):
                sticker = self.command('運営', 'sticker_create', {
                    'name': 'M0 Place ' + str(n + 1), 'place': {'lat': lat, 'lon': lon},
                    'reason': 'M0合成試験'})
                for step in ('verified_locked', 'installed'):
                    result = self.rpc('運営', 'op_sticker_step', {
                        'id': sticker['id'], 'step': step, 'reason': 'M0合成試験'})
                    require(result['state'] == step, 'ステッカーの段')
                stickers.append(sticker)
            ids = [s['id'] for s in stickers]
            area = self.rpc('運営', 'op_area_preview', {'ids': ids})['area']
            self.rpc('運営', 'op_area_publish', {'ids': ids, 'reason': 'M0合成試験'})
            street = self.rpc('A', 'street_get')
            require(street['area'] == area and len(street['stickers']) == len(ids),
                    '範囲とステッカーの公開')
            print(f'- 公開：頂点 {len(area)}、ステッカー {len(ids)}。'
                  'NFC の実物操作は行わず、サーバー操作を順に呼んだ。', flush=True)
        with self.stage('A が入街する'):
            before = street['my_visit_count']
            attempt = self.rpc('A', 'checkin_prepare', {'sticker_id': stickers[0]['sticker_id']})
            entered = self.rpc('A', 'checkin_commit', {'attempt_id': attempt['attempt_id']})
            visit = entered['visit']
            require(entered['entered'] and visit['state'] == 'active'
                    and visit['is_writer'] and entered['visit_count'] == before + 1,
                    '入街と回数')
            require(self.rpc('A', 'street_get')['my_visit_count'] == before + 1,
                    '入街回数の読み直し')
        with self.stage('A が格子の中心の観測を送る'):
            mode = self.rpc('A', 'visit_get')
            grid = self.c['presence_grid_m']
            point = {axis: (math.floor(value / grid) + .5) * grid
                     for axis, value in {'x': -11155, 'y': -29955}.items()}
            observed = self.rpc('A', 'visit_observe', {
                'visit_id': visit['id'], 'seq': visit['last_seq'] + 1,
                'area_version': street['area_version'],
                'observed_at': self.rpc('A', 'time')['server_time'],
                'accuracy_m': 5, 'verdict': 'inside',
                'mode_version': mode['mode_version'], 'point': point})
            require(observed['result'] == 'accepted'
                    and observed['visit']['last_seq'] == visit['last_seq'] + 1
                    and observed['visit']['expires_at'] > visit['expires_at'], '観測と期限延長')
        with self.stage('未入街の B から気配を見る'):
            require(self.rpc('B', 'visit_get')['visit'] is None, 'B は未入街')
            presence = self.rpc('B', 'presence_get')
            require(set(presence) == {'server_time', 'count', 'groups'}, '気配の公開項目')
            require(presence['count'] == 1 and len(presence['groups']) == 1, '人数とまとまり')
            group = presence['groups'][0]
            require(set(group) == {'center', 'members'} and len(group['members']) == 1,
                    'まとまりの形')
            require(set(group['center']) == {'lat', 'lon'}, '中心の形')
            require(set(group['members'][0]) == {'icon_id', 'icon_path', 'icon_version', 'expires_at'},
                    '人の ID・名前・個別点を返さない')
            print('- 答え：人数1、まとまり1、画像の項目1。人物を識別する項目なし。', flush=True)
        with self.stage('A が募集する PIN を立て、B が見る'):
            pin = self.command('A', 'pin_create', {
                'body': 'M0合成試験', 'duration_min': self.c['pin_durations_min'][0],
                'place': PIN_PLACE, 'recruiting': True, 'capacity': None})
            require(pin['my_state'] == 'host' and pin['host']['id'] == self.people['A']['id']
                    and pin['counts'] == {'arrived': 0, 'planned': 0}, 'PIN の作成')
            require([p['id'] for p in self.rpc('B', 'pin_list')['pins']] == [pin['id']],
                    'B の PIN 一覧')
            require(self.rpc('B', 'pin_get', {'id': pin['id']})['my_state'] == 'none',
                    'B の PIN 詳細')
            require(self.rpc('A', 'notification_list')['items'] == [], '参加前の通知なし')
        with self.stage('B が PIN に参加する'):
            joined = self.command('B', 'pin_attend', {'id': pin['id'], 'action': 'join'})
            require(joined['my_state'] == 'planned'
                    and joined['counts'] == {'arrived': 0, 'planned': 1}
                    and [p['id'] for p in joined['planned']] == [self.people['B']['id']],
                    '参加予定の保存')
            require(self.rpc('A', 'pin_get', {'id': pin['id']})['counts'] == joined['counts'],
                    'ホストから参加を確認')
        with self.stage('ホスト A のお知らせを確認して了解する'):
            items = self.rpc('A', 'notification_list')['items']
            require(len(items) == 1, 'お知らせは1件')
            notice = items[0]
            require(notice['kind'] == 'pin_joined' and notice['pin_id'] == pin['id']
                    and notice['actor']['id'] == self.people['B']['id']
                    and notice['pin_body'] == pin['body'], '参加のお知らせの内容')
            print(f'- 答え：通知 ID `{notice["id"]}`、種類 `pin_joined`、'
                  f'PIN ID `{pin["id"]}`、参加者 B、件数1（本文非表示）。', flush=True)
            require(self.rpc('B', 'notification_list')['items'] == [], 'B には通知なし')
            require(self.rpc('運営', 'notification_list')['items'] == [], '運営には通知なし')
            require(self.rpc('A', 'notification_ack', {'id': notice['id']})['acked'], '了解')
            require(self.rpc('A', 'notification_list')['items'] == [], '了解後は一覧から消える')

    def cleanup(self):
        if not self.status:
            return
        errors = []
        # 画像・メールで失敗しても DB の清掃は続け、最後に失敗とする。
        for bucket, paths in self.objects.items():
            if paths:
                try:
                    removed = self.http('/storage/v1/object/' + bucket,
                        {'prefixes': paths}, method='DELETE', admin=True,
                        label=f'Storage `{bucket}` 試験画像の削除')
                    require(len(removed) == len(paths), '試験画像の削除数')
                except Exception:
                    errors.append('画像の清掃')
        try:
            # 認証完了前に失敗しても、送信した宛先に限定して清掃対象を拾う。
            emails = ','.join("'" + email + "'" for email in self.emails) or 'null'
            statements = [f"""begin;
                create temporary table m0_people on commit drop as
                  select id from auth.users where email in ({emails});
                create temporary table m0_stickers on commit drop as
                  select target_id as id from private.operator_log
                  where operator_id in (select id from m0_people)
                    and operation='sticker_create';"""]
            ids = 'select id from m0_people'
            statements.append(f"delete from private.push_outbox where notification_id in "
                f"(select id from private.notifications where recipient_id in ({ids}));")
            for table, column in (
                ('notifications', 'recipient_id'), ('attendances', 'person_id'),
                ('pins', 'host_id'), ('pin_daily_counts', 'person_id'),
                ('checkin_attempts', 'person_id'), ('presence', 'person_id'),
                ('messages', 'author_id'), ('presence_mode_requests', 'person_id')):
                statements.append(f'delete from private.{table} where {column} in ({ids});')
            statements.append(f'update private.members set latest_visit_id=null where id in ({ids});')
            for table, column in (
                ('visits', 'person_id'), ('visit_counts', 'person_id'),
                ('invitations', 'issuer_id'), ('invite_policies', 'person_id'),
                ('commands', 'person_id'), ('rate_counters', 'person_id'),
                ('daily_icons', 'person_id'), ('retired_avatars', 'owner_id'),
                ('street_icons', 'owner_id'), ('profiles', 'id'),
                ('operator_log', 'operator_id'), ('members', 'id')):
                statements.append(f'delete from private.{table} where {column} in ({ids});')
            statements.append('delete from private.stickers where id in (select id from m0_stickers);')
            if self.street_before:
                street_id = str(uuid.UUID(self.street_before['id']))
                version = self.street_before['area_version']
                version_sql = 'null' if version is None else str(int(version))
                statements.append(f"""update private.streets set area_lat_lon=null,
                    area_xy=null,area_version={version_sql} where id='{street_id}';
                    delete from private.presence_cache where street_id='{street_id}';""")
            statements.append(f'delete from auth.users where id in ({ids});')
            statements.append(f"select count(*) from auth.users where email in ({emails});")
            statements.append('commit;')
            output = self.sql('\n'.join(statements))
            require(output.splitlines()[-2:] == ['0', 'COMMIT'], 'Auth 利用者の清掃確認')
            print('- 清掃の DB 直接操作：この試験の Auth 利用者・会員・同意・画像情報・'
                  '招待・受付・ステッカー・運営記録・滞在・観測・入街行・PIN・参加・'
                  '通知・Push 候補などを SQL で削除。Auth 残数0。', flush=True)
            if self.street_before:
                restored = self.sql(f"select count(*) from private.streets where id='{street_id}' "
                    f"and area_lat_lon is null and area_xy is null "
                    f"and area_version is not distinct from {version_sql}::bigint;")
                require(restored == '1', '街の範囲・版の復元確認')
                print('- 清掃の DB 直接操作：公開した街の範囲をなし、版を試験前の値に復元・確認。'
                      '気配キャッシュを削除。街の行・seed は保持。', flush=True)
        except Exception:
            errors.append('DB の清掃')
        try:
            # 本文を取得できなかったメールも、試験専用の宛先に限って探す。
            listing = self.http('/api/v1/messages', method='GET', mail=True)
            self.mail_ids.extend(item['ID'] for item in listing.get('messages', [])
                if any(to.get('Address') in self.emails for to in item.get('To', [])))
            if self.mail_ids:
                self.http('/api/v1/messages', {'IDs': list(set(self.mail_ids))},
                          method='DELETE', mail=True, label='メール受け口 試験メールの削除')
        except Exception:
            errors.append('メールの清掃')
        require(not errors, '・'.join(errors) + 'が未完了')


def main():
    test = Walkthrough()
    success = False
    try:
        test.start()
        test.walkthrough()
        success = True
    except Exception as error:
        # 任意の例外文字列には URL や入力が含まれ得るので、記録に転記しない。
        print('\n試験失敗。直前の操作・検証段を確認してください（応答全体は非表示）。', flush=True)
        if isinstance(error, Failure):
            print('- 診断：' + str(error), flush=True)
    finally:
        try:
            with test.stage('試験データを削除する'):
                test.cleanup()
        except Exception as error:
            success = False
            print('\n後片付け失敗。ローカルの試験データを確認してください。', flush=True)
            if isinstance(error, Failure):
                print('- 診断：' + str(error), flush=True)
    print(f'\n通った段 {test.passed}/{TOTAL}', flush=True)
    return 0 if success and test.passed == TOTAL else 1


if __name__ == '__main__':
    sys.exit(main())
