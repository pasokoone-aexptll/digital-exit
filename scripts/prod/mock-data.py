#!/usr/bin/env python3
"""本番の確認用データ（オーナーの指示 2026-12-08）。オーナーの端末専用。

--apply：テスト会員「テスト」を1人作り、その人の募集中の PIN を1つ置き、
         オーナー（名前で指定）あての通知7種類を入れる。Push も通常どおり送られる。
--remove：--apply で入れたものをすべて消す。
どちらも1つのトランザクションで、途中で失敗したら何も変わらない。
"""
import argparse
import common

# テスト会員の id は固定（消すときに探すため）。
MOCK = '6d6f636b-0000-4000-8000-000000000001'
MOCK_NAME = 'テスト'


def apply_statement(owner_name):
    owner = common.literal(owner_name)
    return """begin;
set local log_statement='none';
set local log_min_error_statement='panic';
create temporary table mock_result(value text) on commit drop;
do $mock$
declare me uuid; t uuid := '""" + MOCK + """'; street uuid; place jsonb; pin_a uuid; pin_b uuid; mine uuid; joined text := 'joined';
begin
 select p.id into me from private.profiles p join private.members m on m.id=p.id
  where p.name=""" + owner + """ and not m.review and m.withdrawn_at is null;
 if me is null then insert into mock_result values('owner_missing'); return; end if;
 if exists(select 1 from private.members where id=t) then insert into mock_result values('already_done'); return; end if;
 begin
  select id into strict street from private.streets where not review;
  -- 街の範囲の頂点の平均（PIN の場所。範囲の中に置く）。
  select pg_catalog.jsonb_build_object('lat',avg((v->>'lat')::float8),'lon',avg((v->>'lon')::float8)) into place
   from private.streets s, pg_catalog.jsonb_array_elements(s.area_lat_lon) v where s.id=street;
  insert into auth.users(id,aud,role) values(t,'authenticated','authenticated');
  insert into private.consents(id,age_band,guardian_declared,policy_version)
   select t,'18_plus',false,version from private.policy;
  insert into private.members(id) values(t);
  insert into private.profiles(id,name,name_normalized) values(t,'""" + MOCK_NAME + """','""" + MOCK_NAME + """');
  -- 参加を試すための、テスト会員の募集中の PIN（24時間）。
  pin_a := private.pin_create_execute(t, pg_catalog.jsonb_build_object('body','参加を試すための募集です','duration_min',1440,
   'place',place,'recruiting',true,'capacity',6));
  -- 削除の通知のための PIN（あとで消す）。
  pin_b := private.pin_create_execute(t, pg_catalog.jsonb_build_object('body','削除の通知のための電信PINです','duration_min',60,
   'place',place,'recruiting',false));
  -- 参加された：オーナーの募集中の PIN にテスト会員が参加する（通常の操作と同じ道）。
  select id into mine from private.pins where host_id=me and recruiting and deleted_at is null and expires_at>pg_catalog.clock_timestamp()
   order by created_at desc limit 1;
  if mine is null then joined := 'joined_skipped';
  else perform private.pin_attend_execute(t, pg_catalog.jsonb_build_object('id',mine,'action','join')); end if;
  perform private.notification_create(me,'pin_changed',pin_a,t);
  perform private.notification_create(me,'pin_ended',pin_a,t);
  perform private.notification_create(me,'pin_removed',pin_a,t);
  perform private.notification_create(me,'pin_deleted',pin_b,t);
  perform private.pin_delete_execute(t, pg_catalog.jsonb_build_object('id',pin_b));
  -- メンション：テスト会員がチャットでオーナーをメンションする（通常の操作と同じ道）。
  perform private.chat_send_execute(t, pg_catalog.jsonb_build_object('body','@'||""" + owner + """||' メンションの確認です','mentions',
   pg_catalog.jsonb_build_array(me)));
  -- 通報の対応（消すときに探せるよう、人にテスト会員を入れる）。
  perform private.notification_create(me,'report_handled',null,t);
  insert into mock_result values('created:'||joined);
 exception when others then
  insert into mock_result values('failed:'||sqlstate||':'||pg_catalog.left(sqlerrm,80));
 end;
end $mock$;
select value from mock_result;
commit;
"""


def remove_statement():
    return """begin;
set local log_statement='none';
set local log_min_error_statement='panic';
create temporary table mock_result(value text) on commit drop;
do $mock$
declare t uuid := '""" + MOCK + """';
begin
 if not exists(select 1 from private.members where id=t) then insert into mock_result values('nothing'); return; end if;
 begin
  delete from private.notifications where recipient_id=t or person_id=t or pin_host_id=t
   or pin_id in (select id from private.pins where host_id=t) or message_id in (select id from private.messages where author_id=t);
  delete from private.mention_notices where sender_id=t or recipient_id=t;
  delete from private.attendances where person_id=t or pin_id in (select id from private.pins where host_id=t);
  delete from private.pin_daily_counts where person_id=t;
  delete from private.pins where host_id=t;
  delete from private.messages where author_id=t;
  delete from private.profiles where id=t;
  delete from private.members where id=t;
  delete from auth.users where id=t;
  insert into mock_result values('removed');
 exception when others then
  insert into mock_result values('failed:'||sqlstate||':'||pg_catalog.left(sqlerrm,80));
 end;
end $mock$;
select value from mock_result;
commit;
"""


MESSAGES = {'owner_missing': 'その名前の会員が見つかりません。変更なし。',
            'already_done': '済み（テスト会員がもういます）。変更なし。',
            'created:joined': 'テスト会員・PIN・通知7種類を入れました。',
            'created:joined_skipped': 'テスト会員・PIN・通知6種類を入れました（あなたの募集中の PIN がないので「参加されました」は入れていません）。',
            'nothing': 'テスト会員はいません。変更なし。',
            'removed': 'テスト会員と、その人の PIN・投稿・通知をすべて消しました。'}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--ref')
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument('--apply', action='store_true')
    mode.add_argument('--remove', action='store_true')
    args = parser.parse_args()
    ref = common.project_ref(args.ref)
    url = common.db_url(ref)
    if args.apply:
        owner = input('通知を受け取る会員の名前（@ なし）: ').strip()
        if not owner or any(c in owner for c in ('\x00', '\n', '\r', '$mock$')):
            raise ValueError('入力が不正です。')
        common.confirm('本番にテスト会員・PIN・通知を入れます。')
        statement = apply_statement(owner)
    else:
        common.confirm('本番からテスト会員と、その人の PIN・投稿・通知を消します。')
        statement = remove_statement()
    result = common.sql(statement, url).splitlines()
    status = next((line for line in result if line in MESSAGES or line.startswith('failed:')), None)
    if status is None:
        raise ValueError('結果を確認できません。')
    if status.startswith('failed:'):
        print('失敗しました。何も変わっていません。理由：' + status[len('failed:'):])
        raise SystemExit(1)
    print(MESSAGES[status])


if __name__ == '__main__':
    common.guarded_main(main)
