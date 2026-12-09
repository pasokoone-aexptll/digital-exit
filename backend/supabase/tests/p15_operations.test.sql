begin;
select no_plan();
insert into auth.users(id) select ('15000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid from generate_series(1,8) n;
insert into auth.sessions(id,user_id) select id,id from auth.users where id::text like '15000000%';
insert into private.members(id,review,operator) select id,right(id::text,1)='8',right(id::text,1)='3' from auth.users where id::text like '15000000%';
insert into private.consents select id,'18_plus',false,(select version from private.policy),now() from auth.users where id::text like '15000000%';
insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version,avatar_upload_path)
 select id,'人'||right(id::text,1),'人'||right(id::text,1),id||'/avatar.jpg',now(),id||'/15000000-1111-1111-1111-000000000001.jpg' from private.members where id::text like '15000000%';
insert into private.street_icons(owner_id,street_id,path,published,published_at)
 select m.id,s.id,m.id||'/icon.jpg',true,now() from private.members m join private.streets s on m.review=s.review where m.id::text like '15000000%';
insert into storage.objects(bucket_id,name,metadata) select 'avatars',avatar_path,'{"mimetype":"image/jpeg","size":100}'::jsonb from private.profiles where id::text like '15000000%'
 union all select 'street-icons',path,'{"mimetype":"image/jpeg","size":100}'::jsonb from private.street_icons where owner_id::text like '15000000%';
create function pg_temp.uid(n int) returns uuid language sql as $$ select ('15000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid $$;
create function pg_temp.login(n int default 1) returns void language sql as $$ select set_config('request.jwt.claims',jsonb_build_object('sub',pg_temp.uid(n),'session_id',pg_temp.uid(n),'role','authenticated')::text,true) $$;
create function pg_temp.api(op text,p jsonb default '{}') returns jsonb language sql as $$ select public.street_api(op,p)-'server_time' $$;
create function pg_temp.c(k text) returns int language sql as $$ select (private.constants()->>k)::int $$;
create function pg_temp.block(n int,b boolean default true) returns jsonb language sql as $$ select pg_temp.api('block_set',jsonb_build_object('id',pg_temp.uid(n),'blocked',b)) $$;
create function pg_temp.profile(n int) returns jsonb language sql as $$ select pg_temp.api('profile_view',jsonb_build_object('id',pg_temp.uid(n))) $$;
create temp table targets(kind text,n int,id uuid,version text);
insert into private.messages(id,street_id,author_id,kind,body)
 select pg_temp.uid(n),s.id,pg_temp.uid(n),'post','合成の本文' from generate_series(1,8) n join private.streets s on s.review=(n=8);
insert into targets select 'message',n,pg_temp.uid(n),null from generate_series(1,8) n;
insert into private.pins(id,host_id,street_id,body,place,recruiting,expires_at)
 select pg_temp.uid(n),pg_temp.uid(n),s.id,'合成のPIN','{"lat":35,"lon":139}',true,now()+interval '1 hour' from generate_series(1,8) n join private.streets s on s.review=(n=8);
insert into targets select 'pin',n,pg_temp.uid(n),null from generate_series(1,8) n;
insert into targets select 'avatar',right(id::text,1)::int,id,private.utc(avatar_version) from private.profiles where id::text like '15000000%';
insert into targets select 'street_icon',right(owner_id::text,1)::int,id,private.utc(published_at) from private.street_icons where owner_id::text like '15000000%';
create function pg_temp.report_body(k text,n int default 2) returns jsonb language sql as $$
 select jsonb_build_object('target_kind',kind,'target_id',id,'reason','other')||case when version is null then '{}'::jsonb else jsonb_build_object('version',version) end from targets where kind=k and targets.n=$2 $$;
create function pg_temp.report(k text,n int default 2,extra jsonb default '{}') returns jsonb language sql as $$ select pg_temp.api('report_create',pg_temp.report_body(k,n)||extra) $$;
create temp table results(label text primary key,value jsonb);
create function pg_temp.op(op text,p jsonb default '{}') returns jsonb language sql as $$ select pg_temp.api(op,p) $$;
create function pg_temp.rid(k text) returns uuid language sql as $$ select (value->>'id')::uuid from results where label=k $$;
select pg_temp.login();
insert into results select k,pg_temp.report(k) from unnest(array['message','pin','avatar','street_icon']) k;
select throws_ok(format('select pg_temp.api(%L)',name),'PT403','operator_required',name||' §10-1 非運営') from private.operations() where name in ('op_members','op_member_suspend','op_member_restrict','op_invite_policy','op_invites','op_invite_disable','op_reports','op_report_get','op_report_resolve','op_message_delete','op_pin_delete','op_image_hide','op_filter_words','op_filter_words_set','op_policy_raise');
select pg_temp.login(3);
-- §10-2: 各変更操作を理由なし／旧入力で実行し、各回をロールバックして同じ対象で比較する。
create function pg_temp.reason_matrix() returns setof text language plpgsql as $$
declare op text; body jsonb; extra jsonb; before_count bigint; good boolean; err text;
begin
 for op,body in select * from (values
 ('op_member_suspend',jsonb_build_object('id',pg_temp.uid(4),'suspended',false)),
 ('op_member_restrict',jsonb_build_object('id',pg_temp.uid(4),'until',null)),
 ('op_invite_policy',jsonb_build_object('id',pg_temp.uid(4),'weekly_limit',pg_temp.c('invite_weekly_limit'),'paused',false)),
 ('op_report_resolve',jsonb_build_object('id',pg_temp.rid('message'),'resolution','handled')),
 ('op_message_delete',jsonb_build_object('report_id',pg_temp.rid('message'))),
 ('op_pin_delete',jsonb_build_object('report_id',pg_temp.rid('pin'))),
 ('op_image_hide',jsonb_build_object('report_id',pg_temp.rid('avatar'))),
 ('op_filter_words_set','{"add":[],"remove":[]}'::jsonb),
 ('op_policy_raise','{"version":"p35-reason-test"}'::jsonb)
 ) x(op,body) loop
  foreach extra in array array['{}'::jsonb,'{"reason":null}','{"reason":false}','{"reason":12}','{"reason":{}}','{"reason":[]}','{"reason":""}',jsonb_build_object('reason',E'a\nb'),jsonb_build_object('reason',repeat('a',1000))] loop
   select count(*) into before_count from private.operator_log;
   good:=false; err:=null;
   begin
    perform pg_temp.api(op,body||extra);
    good:=(select count(*)=before_count+1 from private.operator_log)
      and exists(select 1 from private.operator_log where operation=op and operator_id=pg_temp.uid(3) and target_id is not null and created_at is not null);
    raise exception sqlstate 'ZX001';
   exception when sqlstate 'ZX001' then null;
    when others then err:=sqlstate;
   end;
   return next ok(good and err is null,op||' 理由なし／旧入力を無視して記録1行');
  end loop;
 end loop;
end $$;
select * from pg_temp.reason_matrix();
select is(jsonb_array_length(pg_temp.api('op_members')->'members'),7,'会員一覧は審査を除外');
update private.profiles set name='ＡbＣ',name_normalized='abc' where id=pg_temp.uid(2);
select is(jsonb_array_length(pg_temp.api('op_members','{"query":"ＡＢ"}')->'members'),1,'名前のNFKC小文字先頭一致');
select is(jsonb_array_length(pg_temp.api('op_members','{"query":"b"}')->'members'),0,'途中一致しない');
select is(jsonb_array_length(pg_temp.api('op_members','{"query":"%"}')->'members'),0,'ワイルドカードにしない');
select lives_ok($$select pg_temp.api('op_invites')$$,'招待の一覧は理由不要');
select lives_ok($$select pg_temp.api('op_reports','{"state":"open"}')$$,'通報の一覧は理由不要');
select lives_ok($$select pg_temp.api('op_report_get',jsonb_build_object('id',pg_temp.rid('message')))$$,'詳細は理由不要');
select lives_ok($$select pg_temp.api('op_filter_words')$$,'禁止語一覧は理由不要');
select is((select count(*)::int from private.operator_log),0,'§10-12 読み取りは記録なし');
-- 通報の証拠は削除・期限・編集後も同じ。
update private.messages set deleted_at=now(),created_at=now()-make_interval(hours=>pg_temp.c('message_hours')+1) where id=pg_temp.uid(2);
update private.pins set body='編集後',place='{"lat":36,"lon":140}',expires_at=now()-interval '1 day' where id=pg_temp.uid(2);
select is(pg_temp.api('op_report_get',jsonb_build_object('id',pg_temp.rid('message')))->'evidence','{"body":"合成の本文"}'::jsonb,'§9-6 期限と削除後の本文');
select is(pg_temp.api('op_report_get',jsonb_build_object('id',pg_temp.rid('pin')))->'evidence','{"body":"合成のPIN","place":{"lat":35,"lon":139}}'::jsonb,'§9-6 編集後もPIN証拠');
select throws_ok($$select pg_temp.op('op_pin_delete',jsonb_build_object('report_id',pg_temp.rid('message')))$$,'PT422','invalid_input','通報の種類が違うPIN削除');
select throws_ok($$select pg_temp.op('op_message_delete',jsonb_build_object('report_id',pg_temp.rid('avatar')))$$,'PT422','invalid_input','通報の種類が違う投稿削除');
select throws_ok($$select pg_temp.op('op_image_hide',jsonb_build_object('report_id',pg_temp.rid('pin')))$$,'PT422','invalid_input','通報の種類が違う画像停止');
update private.messages set deleted_at=null where id=pg_temp.uid(2);
select is(pg_temp.op('op_message_delete',jsonb_build_object('report_id',pg_temp.rid('message'))),'{"deleted":true}'::jsonb,'投稿を削除');
select pg_temp.op('op_message_delete',jsonb_build_object('report_id',pg_temp.rid('message')));
select is((select count(*)::int from private.operator_log where operation='op_message_delete'),1,'投稿削除の再送は記録なし');
insert into private.attendances(pin_id,person_id,state) values(pg_temp.uid(2),pg_temp.uid(1),'planned');
select is(pg_temp.op('op_pin_delete',jsonb_build_object('report_id',pg_temp.rid('pin'))),'{"deleted":true}'::jsonb,'PIN削除');
select pg_temp.op('op_pin_delete',jsonb_build_object('report_id',pg_temp.rid('pin')));
select is((select count(*)::int from private.operator_log where operation='op_pin_delete'),1,'PIN削除再送の記録なし');
select is((select count(*)::int from private.notifications where kind='pin_deleted' and recipient_id=pg_temp.uid(1)),1,'参加者にPIN削除通知1件');
-- 画像停止は既定画像、差し替え要求、当日の割り当てを維持する。
insert into private.daily_icons select pg_temp.uid(1),street_id,(now() at time zone 'Asia/Tokyo')::date,id from private.street_icons where owner_id=pg_temp.uid(2);
select pg_temp.op('op_image_hide',jsonb_build_object('report_id',pg_temp.rid('avatar')));
select pg_temp.op('op_image_hide',jsonb_build_object('report_id',pg_temp.rid('street_icon')));
select pg_temp.op('op_image_hide',jsonb_build_object('report_id',pg_temp.rid('avatar')));
select pg_temp.op('op_image_hide',jsonb_build_object('report_id',pg_temp.rid('street_icon')));
select is((select count(*)::int from private.operator_log where operation='op_image_hide'),2,'画像停止再送の記録なし');
select is(private.pin_person(pg_temp.uid(2))->'avatar_path','null'::jsonb,'§9-11 写真既定');
select is(private.icon_result(pg_temp.uid(1))->'today_path','null'::jsonb,'§9-11 当日の街アイコン既定');
select is((select icon_id from private.daily_icons where person_id=pg_temp.uid(1)),(select id from targets where kind='street_icon' and n=2),'停止後も当日の割り当て保持');
select is(private.account_access(pg_temp.uid(2))->'hidden_images','["avatar","street_icon"]'::jsonb,'§9-11 差し替え要求');
select is(private.account_access(pg_temp.uid(2))->>'status','active','画像停止は初期設定に戻さない');
select pg_temp.login();
select ok(not private.image_readable('avatars',pg_temp.uid(2)||'/avatar.jpg'),'§9-11 会員は停止写真を読めない');
select ok(not private.image_readable('street-icons',pg_temp.uid(2)||'/icon.jpg'),'§9-11 会員は停止アイコンを読めない');
select pg_temp.login(3);
select ok(private.report_image_readable('avatars',pg_temp.uid(2)||'/avatar.jpg'),'運営は停止版の証拠を読める');
-- 差し替え後の証拠は旧版のまま。公開停止を旧版だけに適用。
select pg_temp.login(2);
insert into storage.objects(bucket_id,name,metadata) select 'avatars',avatar_upload_path,'{"mimetype":"image/jpeg","size":100}'::jsonb from private.profiles where id=pg_temp.uid(2);
select pg_temp.api('profile_avatar_set',jsonb_build_object('path',(select avatar_upload_path from private.profiles where id=pg_temp.uid(2))));
select pg_temp.login(3);
select is(pg_temp.api('op_report_get',jsonb_build_object('id',pg_temp.rid('avatar')))->'evidence'->>'path',pg_temp.uid(2)||'/avatar.jpg','§9-10 差し替え後の証拠は旧版');
select pg_temp.op('op_image_hide',jsonb_build_object('report_id',pg_temp.rid('avatar')));
select ok(not (select avatar_hidden from private.profiles where id=pg_temp.uid(2)),'旧版の停止は新版に影響しない');
-- 対応済みは状態・通知・記録を固定する。
select is(pg_temp.op('op_report_resolve',jsonb_build_object('id',pg_temp.rid('message'),'resolution','handled')),'{"resolved":true}'::jsonb,'対応済み');
select pg_temp.op('op_report_resolve',jsonb_build_object('id',pg_temp.rid('message'),'resolution','no_action'));
select is((select count(*)::int from private.notifications where kind='report_handled'),1,'§10-5 再送でも通知1件');
select is((select recipient_id from private.notifications where kind='report_handled'),pg_temp.uid(1),'通報した人だけ');
select is((select state from private.reports where id=pg_temp.rid('message')),'handled','解決状態は不変');
select pg_temp.op('op_report_resolve',jsonb_build_object('id',pg_temp.rid('pin'),'resolution','no_action'));
select is((select count(*)::int from private.notifications where kind='report_handled'),1,'対応不要は知らせない');
select is((select count(*)::int from private.operator_log where operation='op_report_resolve'),2,'解決の再送は記録を増やさない');
select is(pg_temp.api('op_report_get',jsonb_build_object('id',pg_temp.rid('message')))->'evidence','{"body":"合成の本文"}'::jsonb,'解決後も証拠を読める');
-- 利用停止の同時効果。
insert into private.visits(person_id,street_id,writer_session,expires_at,ghost,mode_version) select pg_temp.uid(4),id,pg_temp.uid(4),now()+interval '1 hour',false,1 from private.streets where not review;
insert into private.attendances(pin_id,person_id,state) values(pg_temp.uid(4),pg_temp.uid(1),'planned'),(pg_temp.uid(1),pg_temp.uid(4),'arrived');
select private.notification_create(pg_temp.uid(4),'report_handled');
select throws_ok($$select pg_temp.op('op_member_suspend',jsonb_build_object('id',pg_temp.uid(3),'suspended',true))$$,'PT422','invalid_input','§10-8 自分を停止不可');
select is(pg_temp.op('op_member_suspend',jsonb_build_object('id',pg_temp.uid(4),'suspended',true)),'{"updated":true}'::jsonb,'会員を停止');
select is(private.account_access(pg_temp.uid(4))->>'status','suspended','停止状態');
select is((select end_reason from private.visits where person_id=pg_temp.uid(4)),'suspended','停止で滞在終了');
select ok((select deleted_at is not null from private.pins where id=pg_temp.uid(4)),'停止でPIN削除');
select is((select count(*)::int from private.notifications where pin_id=pg_temp.uid(4) and kind='pin_deleted'),1,'停止で参加者に通知');
select is((select count(*)::int from private.attendances where person_id=pg_temp.uid(4) or pin_id=pg_temp.uid(4)),0,'停止で参加解除');
select is((select count(*)::int from private.notifications where pin_id=pg_temp.uid(1)),0,'参加先ホストに通知なし');
select is((select count(*)::int from private.notifications where recipient_id=pg_temp.uid(4)),0,'本人宛通知削除');
select pg_temp.op('op_member_suspend',jsonb_build_object('id',pg_temp.uid(4),'suspended',false));
select is(private.account_access(pg_temp.uid(4))->>'status','active','停止解除');
select ok((select deleted_at is not null from private.pins where id=pg_temp.uid(4)),'解除してもPIN復元なし');
select is((select count(*)::int from private.visits where person_id=pg_temp.uid(4) and state='active'),0,'解除しても滞在復元なし');
select is((select count(*)::int from private.attendances where person_id=pg_temp.uid(4)),0,'解除しても参加復元なし');
select is((select count(*)::int from private.notifications where recipient_id=pg_temp.uid(4)),0,'解除しても通知復元なし');
-- 制限は分への切り捨て後に検査し、期限で自然に解ける。
select throws_ok($$select pg_temp.op('op_member_restrict',jsonb_build_object('id',pg_temp.uid(4),'until',private.utc(date_trunc('minute',clock_timestamp())+interval '59 seconds')))$$,'PT422','invalid_input','今の分の未来の秒も拒否');
select throws_ok($$select pg_temp.op('op_member_restrict',jsonb_build_object('id',pg_temp.uid(4),'until','infinity'))$$,'PT422','invalid_input','非有限時刻拒否');
select pg_temp.op('op_member_restrict',jsonb_build_object('id',pg_temp.uid(4),'until',private.utc(now()+interval '1 hour 12 seconds')));
select is((select until_at from private.restrictions where id=pg_temp.uid(4)),date_trunc('minute',now()+interval '1 hour 12 seconds'),'分に切り捨て');
select ok(private.account_access(pg_temp.uid(4))->>'restricted_until' is not null,'制限が即時有効');
select throws_ok($$select private.chat_send_execute(pg_temp.uid(4),'{"body":"合成","mentions":[]}')$$,'PT403','posting_restricted','制限中のチャット不可');
update private.restrictions set until_at=now() where id=pg_temp.uid(4);
select is(private.account_access(pg_temp.uid(4))->'restricted_until','null'::jsonb,'§10-4 期限に自然解除・行は残る');
select pg_temp.op('op_member_restrict',jsonb_build_object('id',pg_temp.uid(4),'until',null));
select is((select count(*)::int from private.restrictions where id=pg_temp.uid(4)),0,'明示解除');
-- 上限と停止を既存の発行処理が即時参照する。
select pg_temp.op('op_invite_policy',jsonb_build_object('id',pg_temp.uid(4),'weekly_limit',0,'paused',false));
select throws_ok($$select private.invite_execute(pg_temp.uid(4),'{}')$$,'PT429','invite_limit','招待上限が即時有効');
select pg_temp.op('op_invite_policy',jsonb_build_object('id',pg_temp.uid(4),'weekly_limit',pg_temp.c('invite_policy_max'),'paused',true));
select throws_ok($$select private.invite_execute(pg_temp.uid(4),'{}')$$,'PT403','invite_paused','招待発行停止');
select throws_ok($$select pg_temp.op('op_invite_policy',jsonb_build_object('id',pg_temp.uid(4),'weekly_limit',pg_temp.c('invite_policy_max')+1,'paused',false))$$,'PT422','invalid_input','招待上限の範囲外');
select pg_temp.op('op_invite_policy',jsonb_build_object('id',pg_temp.uid(4),'weekly_limit',pg_temp.c('invite_policy_max'),'paused',false));
insert into results values('invite',jsonb_build_object('id',private.invite_execute(pg_temp.uid(4),'{}')));
select pg_temp.op('op_invite_disable',jsonb_build_object('id',pg_temp.rid('invite')));
select is((select private.invite_state(i,now()) from private.invitations i where id=pg_temp.rid('invite')),'revoked','§10-9 招待無効化');
select is((select count(*)::int from private.operator_log where operation='op_invite_policy'),3,'招待方針の記録');
select is((select count(*)::int from private.operator_log where operation='op_invite_disable'),1,'招待無効化の記録');
-- 禁止語の追加削除と境界、すべて原子的。
delete from private.filter_words;
select pg_temp.op('op_filter_words_set','{"add":["Zz試験"],"remove":[]}');
select ok(private.content_blocked('ｚＺ-試 験'),'§10-2 追加は即時・正規化');
select pg_temp.op('op_filter_words_set','{"add":["Zz試験"],"remove":["ない語"]}');
select is((select count(*)::int from private.filter_words),1,'既存追加・不存在削除はそのまま');
select pg_temp.op('op_filter_words_set','{"add":[],"remove":["Zz試験"]}');
select ok(not private.content_blocked('ｚＺ-試 験'),'§10-2 削除は即時');
select throws_ok($$select pg_temp.op('op_filter_words_set','{"add":[" - "],"remove":[]}')$$,'PT422','invalid_input','正規化すると空');
select throws_ok($$select pg_temp.op('op_filter_words_set',jsonb_build_object('add',jsonb_build_array(repeat('a',pg_temp.c('filter_word_max')+1)),'remove','[]'::jsonb))$$,'PT422','invalid_input','禁止語の長さ上限外');
select pg_temp.op('op_filter_words_set',jsonb_build_object('add',jsonb_build_array(repeat('a',pg_temp.c('filter_word_max'))),'remove','[]'::jsonb));
delete from private.filter_words;
insert into private.filter_words select '語'||n,now() from generate_series(1,pg_temp.c('filter_words_max')) n;
select throws_ok($$select pg_temp.op('op_filter_words_set','{"add":["追加"],"remove":[]}')$$,'PT422','invalid_input','一覧上限外');
select lives_ok($$select pg_temp.op('op_filter_words_set','{"add":["追加"],"remove":["語1"]}')$$,'上限での入れ替え');
select is((select count(*)::int from private.filter_words),pg_temp.c('filter_words_max'),'入れ替え後の数');
-- 通報ページ送り：同じミリ秒に内部精度が違う行を含めて全件。
insert into private.reports(reporter_id,target_kind,target_id,target_owner_id,reason,description,evidence,message_id,created_at,state,resolved_at)
 select pg_temp.uid(1),'message',pg_temp.uid(5),pg_temp.uid(5),'other','合成','{}',pg_temp.uid(5),date_trunc('milliseconds',now())+n*interval '1 microsecond','handled',now() from generate_series(1,pg_temp.c('operator_page_size')+3) n;
create temp table pages(value jsonb);
insert into pages values(pg_temp.api('op_reports','{"state":"closed"}'));
select is(jsonb_array_length((select value->'reports' from pages)),pg_temp.c('operator_page_size'),'§10-11 最初のページ上限');
select is((select value->'has_more' from pages),'true'::jsonb,'次ページあり');
insert into pages select pg_temp.api('op_reports',jsonb_build_object('state','closed','after',jsonb_build_object('id',last->'id','created_at',last->'created_at'))) from (select value->'reports'->(pg_temp.c('operator_page_size')-1) last from pages) x;
select is((select sum(jsonb_array_length(value->'reports'))::int from pages),pg_temp.c('operator_page_size')+5,'全ページ合計');
select is((select count(distinct r->>'id')::int from pages cross join lateral jsonb_array_elements(value->'reports') r),pg_temp.c('operator_page_size')+5,'重複も抜けもなし');
select is((select count(*)::int from pages where value->'has_more'='false'),1,'最終ページはhas_more=false');
-- 審査の通報・審査からの通報・審査街の対象を除外。
insert into private.reports(id,reporter_id,target_kind,target_id,target_owner_id,reason,description,evidence,message_id)
 values(pg_temp.uid(90),pg_temp.uid(1),'message',pg_temp.uid(8),pg_temp.uid(8),'other','','{}',pg_temp.uid(8)),
 (pg_temp.uid(91),pg_temp.uid(8),'message',pg_temp.uid(1),pg_temp.uid(1),'other','','{}',pg_temp.uid(1));
select throws_ok($$select pg_temp.api('op_report_get',jsonb_build_object('id',pg_temp.uid(90)))$$,'PT404','not_found','審査の証拠は不可');
select throws_ok($$select pg_temp.api('op_report_get',jsonb_build_object('id',pg_temp.uid(91)))$$,'PT404','not_found','審査からの通報は不可');
select is(jsonb_array_length(pg_temp.api('op_reports','{"state":"open"}')->'reports'),2,'審査を一覧に出さない');
select throws_ok($$select pg_temp.op('op_member_suspend',jsonb_build_object('id',pg_temp.uid(8),'suspended',true))$$,'PT404','not_found','審査会員の操作は不可');
select throws_ok($$select pg_temp.api('op_reports','{"state":"pending"}')$$,'PT422','invalid_input','外部状態はopen/closed');
select throws_ok($$select pg_temp.api('op_reports','{"state":"open","after":null}')$$,'PT422','invalid_input','nullカーソル拒否');
select throws_ok($$select pg_temp.api('op_members','{"after":{"id":"bad","created_at":"bad"}}')$$,'PT422','invalid_input','不正カーソル拒否');
-- 会員・招待も100件で順序とカーソルを保つ。
insert into auth.users(id) select pg_temp.uid(1000+n) from generate_series(1,pg_temp.c('operator_page_size')+2) n;
insert into private.members(id,created_at) select pg_temp.uid(1000+n),date_trunc('milliseconds',now())+n*interval '1 microsecond' from generate_series(1,pg_temp.c('operator_page_size')+2) n;
create temp table member_pages(value jsonb);
insert into member_pages values(pg_temp.api('op_members'));
select is(jsonb_array_length((select value->'members' from member_pages)),pg_temp.c('operator_page_size'),'会員一覧上限');
insert into member_pages select pg_temp.api('op_members',jsonb_build_object('after',jsonb_build_object('id',last->'person'->'id','created_at',last->'created_at'))) from (select value->'members'->(pg_temp.c('operator_page_size')-1) last from member_pages) x;
select is((select count(distinct e->'person'->>'id')::int from member_pages cross join lateral jsonb_array_elements(value->'members') e),pg_temp.c('operator_page_size')+9,'会員の全ページを取得');
insert into private.invitations(id,issuer_id,code_hash,key_generation,token_generation,created_at,generated_at,expires_at)
 select pg_temp.uid(2000+n),pg_temp.uid(1),extensions.digest(n::text,'sha256'),1,1,date_trunc('milliseconds',now())+n*interval '1 microsecond',now(),now()+interval '1 day' from generate_series(1,pg_temp.c('operator_page_size')+2) n;
insert into private.invitations(id,issuer_id,code_hash,key_generation,token_generation,created_at,generated_at,expires_at)
 values(pg_temp.uid(3000),pg_temp.uid(8),extensions.digest('review','sha256'),1,1,now(),now(),now()+interval '1 day');
create temp table invite_pages(value jsonb);
insert into invite_pages values(pg_temp.api('op_invites'));
select is(jsonb_array_length((select value->'invites' from invite_pages)),pg_temp.c('operator_page_size'),'招待一覧上限');
insert into invite_pages select pg_temp.api('op_invites',jsonb_build_object('before',jsonb_build_object('id',last->'id','created_at',last->'created_at'))) from (select value->'invites'->(pg_temp.c('operator_page_size')-1) last from invite_pages) x;
select is((select count(distinct e->>'id')::int from invite_pages cross join lateral jsonb_array_elements(value->'invites') e),pg_temp.c('operator_page_size')+3,'招待の全ページを取得・審査除外');
select throws_ok($$select pg_temp.op('op_invite_disable',jsonb_build_object('id',pg_temp.uid(3000)))$$,'PT404','not_found','審査の招待は無効化不可');
update private.invitations set used_at=now(),recipient_id=pg_temp.uid(2) where id=pg_temp.uid(2001);
select throws_ok($$select pg_temp.op('op_invite_disable',jsonb_build_object('id',pg_temp.uid(2001)))$$,'PT422','invalid_input','使用済みの招待は無効化不可');
-- 失敗時は理由記録も状態変更も残さない。
select throws_ok($$select pg_temp.op('op_member_restrict',jsonb_build_object('id',pg_temp.uid(4),'until','bad'))$$,'PT422','invalid_input','不正日時');
select throws_ok($$select pg_temp.op('op_member_restrict',jsonb_build_object('id',pg_temp.uid(4)))$$,'PT422','invalid_input','until 必須');
select throws_ok($$select pg_temp.op('op_member_suspend',jsonb_build_object('id',pg_temp.uid(4),'suspended','true'))$$,'PT422','invalid_input','停止は真偽値');
select throws_ok($$select pg_temp.op('op_invite_policy',jsonb_build_object('id',pg_temp.uid(4),'weekly_limit',-1,'paused',false))$$,'PT422','invalid_input','負の招待上限');
select throws_ok($$select pg_temp.op('op_invite_policy',jsonb_build_object('id',pg_temp.uid(4),'weekly_limit',1.5,'paused',false))$$,'PT422','invalid_input','小数の招待上限');
select throws_ok($$select pg_temp.op('op_filter_words_set','{"add":[null],"remove":[]}')$$,'PT422','invalid_input','語は文字列');
select throws_ok($$select pg_temp.op('op_filter_words_set','{"add":[],"remove":null}')$$,'PT422','invalid_input','削除は配列');
select throws_ok($$select pg_temp.op('op_filter_words_set','{"add":[],"remove":[""]}')$$,'PT422','invalid_input','削除側も語の検査');
select is(private.account_access(pg_temp.uid(4))->>'status','active','失敗した停止の副作用なし');
select is((select count(*)::int from private.operator_log where operation='op_member_suspend'),2,'失敗した停止の記録なし');
select pg_temp.op('op_filter_words_set','{"add":["同じ語"],"remove":["同じ語","語2"]}');
select ok(exists(select 1 from private.filter_words where word='同じ語'),'同じ語を両配列に指定したら追加を優先');

update private.members set withdrawn_at=now() where id=pg_temp.uid(4);
select is(jsonb_array_length(pg_temp.api('op_members',jsonb_build_object('query','人4'))->'members'),0,'退会済みを会員一覧に出さない');
update private.members set withdrawn_at=null where id=pg_temp.uid(4);
-- 規約の版。上げる運営自身も直ちに同意待ち。
create temp table original_policy as select version from private.policy;
select throws_ok($$select pg_temp.op('op_policy_raise',jsonb_build_object('version',(select version from private.policy)))$$,'PT422','invalid_input','現在版の再使用拒否');
select throws_ok($$select pg_temp.op('op_policy_raise',jsonb_build_object('version',repeat('x',pg_temp.c('policy_version_max')+1)))$$,'PT422','invalid_input','版の長さ上限外');
select throws_ok($$select pg_temp.op('op_policy_raise','{"version":""}')$$,'PT422','invalid_input','空版拒否');
select is(pg_temp.op('op_policy_raise','{"version":"p15-v2"}'),'{"version":"p15-v2"}'::jsonb,'規約の版を上げる');
select is(private.account_access(pg_temp.uid(1))->>'status','consent_required','§2-11 会員は直ちに同意待ち');
select is(pg_temp.api('account_access')->>'status','consent_required','運営本人も同意待ち');
select pg_temp.api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"terms_accepted":true,"policy_version":"p15-v2"}');
select is(pg_temp.api('account_access')->>'status','active','同意で元の状態');
select throws_ok($$select pg_temp.op('op_policy_raise',jsonb_build_object('version',(select version from original_policy)))$$,'PT422','invalid_input','過去版の再使用も拒否');
select is((select count(*)::int from private.operator_log where operation='op_policy_raise'),1,'規約変更は記録1件');
select ok(not exists(select 1 from private.operator_log where operator_id<>pg_temp.uid(3) or created_at is null or target_id is null),'§10-2 記録の運営・対象・時刻');
-- §10-2: 旧クライアントが送る理由は型・内容を問わず無視する。
create temp table log_before as select count(*) n from private.operator_log;
select lives_ok(format('select pg_temp.op(''op_filter_words_set'',%L)',jsonb_build_object('add','[]'::jsonb,'remove','[]'::jsonb,'reason',v)),'理由を無視して成功')
from unnest(array['null'::jsonb,'false','12','{}','[]','""',to_jsonb(E'a\nb'::text),to_jsonb(repeat('a',1000))]) v;
select is((select count(*) from private.operator_log),(select n+8 from log_before),'§10-2 成功ごとに記録1行');
select hasnt_column('private','operator_log','reason','理由の列を削除');
select ok(not (private.constants() ?| array['operator_reason_min','operator_reason_max']),'理由の定数を削除');
select ok(c.relrowsecurity,t||' RLS') from unnest(array['members','restrictions','invite_policies','reports','operator_log','filter_words','policy','policy_versions']) t join pg_class c on c.oid=('private.'||t)::regclass;
select ok(not has_table_privilege(role,'private.'||t,priv),t||' '||role||' '||priv||'不可') from unnest(array['policy_versions','reports','operator_log']) t cross join unnest(array['anon','authenticated']) role cross join unnest(array['SELECT','INSERT','UPDATE','DELETE']) priv;
select ok(p.prosecdef and p.proconfig @> array['search_path=""'],p.proname||' definer/search_path') from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private' and p.proname in ('operator_dispatch','operator_report_visible','operator_report_json','operator_time','member_push_clear');
select ok(not has_function_privilege('authenticated',p.oid,'EXECUTE'),p.proname||' 直接実行不可') from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private' and p.proname in ('operator_dispatch','operator_report_visible','operator_report_json','operator_time','member_push_clear');
select * from finish();
rollback;
