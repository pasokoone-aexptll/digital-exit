#!/usr/bin/env python3
"""運営のステッカー登録・設置・範囲公開。秘密は非表示入力し、保存しない。"""
import argparse
import json
import subprocess
import uuid
from collections import Counter
import common
from verify import request


class Client:
    def __init__(self, base, key):
        self.base, self.key, self.token, self.person = base, key, None, None

    def call(self, operation, payload=None):
        return request(self.base, self.key, '/rest/v1/rpc/street_api',
                       {'operation': operation, 'payload': payload or {}}, self.token)

    def login(self):
        email = common.hidden('オーナーのメールアドレス').strip()
        common.confirm('選んだ接続先の Auth からメールのコードを送ります。')
        request(self.base, self.key, '/auth/v1/otp', {'email': email, 'create_user': False})
        code = common.hidden('メールのコード')
        session = request(self.base, self.key, '/auth/v1/verify',
                          {'type': 'email', 'email': email, 'token': code})
        self.token = session['access_token']
        self.person = str(uuid.UUID(session['user']['id']))
        access = self.call('account_access')
        if access.get('operator') is not True or access.get('status') != 'active' or access.get('review') is True:
            raise ValueError('利用中の運営アカウントが必要です。')

    def logout(self):
        if self.token:
            try:
                request(self.base, self.key, '/auth/v1/logout?scope=local', token=self.token)
            finally:
                self.token = None

    def register(self, name, place, reason):
        prepared = self.call('command_prepare', {'kind': 'sticker_create'})
        try:
            return self.call('command_execute', {'id': prepared['id'],
                             'body': {'name': name, 'place': place, 'reason': reason}})
        except Exception:
            # 自動で再実行しない。応答だけが失われた場合は受付の結果を照会する。
            status = self.call('command_status', {'id': prepared['id']})
            if status.get('completed'):
                return status['result']
            raise


def copy_statement(person, reason):
    person = str(uuid.UUID(person))
    # 利用者入力を dollar quote の外側、SQL 文字列の中だけに置く。
    reason_json = common.literal(json.dumps({'reason': reason}, ensure_ascii=True))
    return f"""begin;
set local standard_conforming_strings=on;
set local log_statement='none';
set local log_min_error_statement='panic';
select pg_catalog.set_config('p26.reason', {reason_json}, true);
do $copy$
declare source private.streets; destination private.streets; reason text;
begin
 perform private.operator_require('{person}'::uuid);
 reason := private.operator_reason(pg_catalog.current_setting('p26.reason')::jsonb);
 -- 公開とコピーを同じ街の行ロックで直列化する。
 select * into strict source from private.streets where not review for update;
 select * into strict destination from private.streets where review for update;
 if destination.area_version is not null or destination.area_lat_lon is not null or destination.area_xy is not null then
   return;
 end if;
 if source.area_version is null or source.area_lat_lon is null or source.area_xy is null then
   perform private.fail('area_unpublished');
 end if;
 update private.streets set area_version=source.area_version, area_lat_lon=source.area_lat_lon,
   area_xy=source.area_xy where id=destination.id;
 perform private.operator_record('{person}'::uuid,'copy_review_area',destination.id,reason);
end $copy$;
commit;
"""


def show_list(result):
    rows = result['stickers']
    for row in rows:
        print(json.dumps({key: row[key] for key in ('id', 'sticker_id', 'name', 'state')}, ensure_ascii=False))
    print(json.dumps({'places': len(rows), 'states': dict(Counter(row['state'] for row in rows)),
                      'area_version': result['area_version']}, ensure_ascii=False))


def run_action(client, action, db_url=None):
    if action == 'list':
        show_list(client.call('op_stickers'))
        return
    if action == 'register':
        name = input('名前: ').strip()
        place = {'lat': float(input('緯度: ')), 'lon': float(input('経度: '))}
        reason = input('理由: ')
        common.confirm('ステッカーを登録します。')
        result = client.register(name, place, reason)
        print(json.dumps({k: result[k] for k in ('id', 'sticker_id')}))
    elif action == 'installed':
        ident = str(uuid.UUID(input('ステッカーの行 ID: ').strip()))
        reason = input('理由: ')
        common.confirm('貼ったことを確認し、設置済みにします。')
        result = client.call('op_sticker_step', {'id': ident, 'step': 'installed', 'reason': reason})
        print(result['state'])
    elif action in ('preview', 'publish'):
        ids = [str(uuid.UUID(value)) for value in input('選ぶステッカーの行 ID（空白区切り）: ').split()]
        payload = {'ids': ids}
        if action == 'publish':
            payload['reason'] = input('理由: ')
            common.confirm('選んだステッカーで範囲を公開します。')
        result = client.call('op_area_'+action, payload)
        print(json.dumps({k: result[k] for k in ('area', 'area_version') if k in result}))
    elif action == 'copy-review-area':
        reason = input('理由: ')
        statement = copy_statement(client.person, reason)
        common.confirm('公開済みの範囲を審査用の街へコピーします。既に範囲があれば変更しません。')
        common.sql(statement, db_url)
        print('完了（既に範囲がある場合は変更なし）。')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['list', 'register', 'installed', 'preview', 'publish', 'copy-review-area'])
    parser.add_argument('--local', action='store_true', help='手元の Supabase にだけ接続する')
    args = parser.parse_args()
    url = None
    if args.local:
        status = json.loads(subprocess.check_output(
            [str(common.CLI), 'status', '-o', 'json'], cwd=common.ROOT/'backend', stderr=subprocess.DEVNULL))
        if status['API_URL'] != 'http://127.0.0.1:56321':
            raise ValueError('手元の接続先が違います。')
        client = Client(status['API_URL'], status['ANON_KEY'])
    else:
        ref = common.project_ref()
        key = common.hidden('Supabase の公開鍵（publishable）')
        if not key.startswith('sb_publishable_'):
            raise ValueError('公開鍵が必要です。')
        client = Client(f'https://{ref}.supabase.co', key)
        if args.action == 'copy-review-area':
            url = common.db_url(ref)
    try:
        client.login()
        run_action(client, args.action, url)
    finally:
        client.logout()


if __name__ == '__main__':
    common.guarded_main(main)
