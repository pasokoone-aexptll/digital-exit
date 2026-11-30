begin;
select no_plan();
insert into auth.users(id) select ('12000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid from generate_series(1,8) n;
insert into auth.sessions(id,user_id) select id,id from auth.users where id::text like '12000000%';
insert into private.members(id,review) select id,id::text like '%000000000008' from auth.users where id::text like '12000000%';
insert into private.consents select id,'18_plus',false,(select version from private.policy),now() from auth.users where id::text like '12000000%';
insert into private.profiles(id,name,name_normalized,avatar_path) select id,'試験',id::text,id||'/avatar.jpg' from private.members where id::text like '12000000%';
insert into private.street_icons(owner_id,street_id,path,published,published_at) select m.id,s.id,m.id||'/icon.jpg',true,now() from private.members m join private.streets s on m.review=s.review where m.id::text like '12000000%';
create function pg_temp.uid(n int) returns uuid language sql as $$ select ('12000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid $$;
create function pg_temp.login(n int default 1) returns void language sql as $$ select set_config('request.jwt.claims',jsonb_build_object('sub',pg_temp.uid(n),'session_id',pg_temp.uid(n),'role','authenticated')::text,true) $$;
create function pg_temp.api(op text,p jsonb default '{}') returns jsonb language sql as $$ select public.street_api(op,p)-'server_time' $$;
create function pg_temp.c(k text) returns int language sql as $$ select (private.constants()->>k)::int $$;
create temp table r(label text primary key,id uuid);
create function pg_temp.ref(label text) returns uuid language sql as $$ select id from r where r.label=$1 $$;
create function pg_temp.items() returns jsonb language sql as $$ select pg_temp.api('notification_list')->'items' $$;
create function pg_temp.item(label text) returns jsonb language sql as $$ select x from jsonb_array_elements(pg_temp.items()) x where x->>'id'=pg_temp.ref(label)::text $$;
create function pg_temp.ack(label text) returns jsonb language sql as $$ select pg_temp.api('notification_ack',jsonb_build_object('id',pg_temp.ref(label))) $$;
insert into private.pins(id,host_id,street_id,body,place,recruiting,expires_at)
 select pg_temp.uid(101),pg_temp.uid(2),id,'試験本文','{"lat":36,"lon":139.833333333333}',true,now()+interval '1 hour' from private.streets where not review;
insert into private.messages(id,street_id,author_id,kind)
 select pg_temp.uid(102),id,pg_temp.uid(2),'arrival' from private.streets where not review;
select pg_temp.login();
select is(pg_temp.items(),'[]'::jsonb,'空一覧');
insert into r select k,private.notification_create(pg_temp.uid(1),k,
 case when k like 'pin_%' then pg_temp.uid(101) end,
 case when k in ('pin_joined','mention') then pg_temp.uid(2) end,
 case when k='mention' then pg_temp.uid(102) end)
 from unnest(array['pin_joined','pin_changed','pin_deleted','pin_ended','pin_removed','mention','report_handled']) k;
select is((select count(*)::int from private.notifications where kind=k),1,'§7-1 種類 '||k)
 from unnest(array['pin_joined','pin_changed','pin_deleted','pin_ended','pin_removed','mention','report_handled']) k;
select is((select count(*)::int from private.push_pending() o join private.notifications n on n.id=o.notification_id where n.kind=k),1,'Push 待ち '||k)
 from unnest(array['pin_joined','pin_changed','pin_deleted','pin_ended','pin_removed','mention','report_handled']) k;
select ok((select bool_and(state='pending' and attempts=0 and finished_at is null and next_attempt_at>=n.created_at) from private.push_outbox o join private.notifications n on n.id=o.notification_id),'初期状態・試行回数・次回時刻');
select throws_ok($$select private.notification_create(pg_temp.uid(1),'outside')$$,'PT422','invalid_input','表にない出来事は拒否');
select throws_ok($$select private.notification_create(pg_temp.uid(1),null)$$,'PT422','invalid_input','種類なしは拒否');
select is(jsonb_array_length(pg_temp.items()),7,'全種類が本人の一覧にある');
select is(pg_temp.item('mention')->>'message_id',pg_temp.uid(102)::text,'メンション元');
select is(pg_temp.item('pin_joined')->'actor',private.pin_person(pg_temp.uid(2)),'参加者のperson');
select is(pg_temp.item('pin_changed')->'actor','null'::jsonb,'人のない通知のactorはnull');
select is(pg_temp.item('report_handled')-'created_at',jsonb_build_object('id',pg_temp.ref('report_handled'),'kind','report_handled','pin_id',null,'pin_body',null,'actor',null,'message_id',null),'通報の応答形');
select matches(pg_temp.item('mention')->>'created_at','Z$','UTCの時刻');
update private.notifications set created_at=now()-interval '1 hour' where id=pg_temp.ref('pin_joined');
select is(pg_temp.items()->-1->>'id',pg_temp.ref('pin_joined')::text,'新しい順');
select pg_temp.login(2);
select is(pg_temp.items(),'[]'::jsonb,'他人の一覧は見えない');
select throws_ok($$select pg_temp.ack('pin_joined')$$,'PT404','not_found','§1-7 他人の既存IDは拒否');
select ok((select acknowledged_at is null from private.notifications where id=pg_temp.ref('pin_joined')),'他人の了解は変更しない');
select ok(exists(select 1 from private.push_pending() where notification_id=pg_temp.ref('pin_joined')),'他人の了解でPush候補は変わらない');
select pg_temp.login(8);
select is(pg_temp.items(),'[]'::jsonb,'審査の人にも他人の通知なし');
select pg_temp.login();
select is(pg_temp.item('pin_joined')->>'pin_body','試験本文','今のPIN本文');
update private.pins set body='変更後' where id=pg_temp.uid(101);
select is(pg_temp.item('pin_joined')->>'pin_body','変更後','本文の写しを使わない');
update private.pins set deleted_at=now() where id=pg_temp.uid(101);
select is(pg_temp.item('pin_joined')->'pin_body','null'::jsonb,'§7-3 削除後の本文はnull');
update private.pins set deleted_at=null,expires_at=now() where id=pg_temp.uid(101);
select is(pg_temp.item('pin_joined')->'pin_body','null'::jsonb,'期限切れPINもnull');
update private.pins set expires_at=now()+interval '1 hour' where id=pg_temp.uid(101);
update private.messages set deleted_at=now() where id=pg_temp.uid(102);
select is(pg_temp.item('mention')->'message_id','null'::jsonb,'元の投稿を消しても通知は残る');
update private.messages set deleted_at=null,created_at=now()-make_interval(hours=>pg_temp.c('message_hours')) where id=pg_temp.uid(102);
select is(pg_temp.item('mention')->'message_id','null'::jsonb,'元の投稿の期限でも開く対象を返さない');
delete from private.messages where id=pg_temp.uid(102);
select ok(pg_temp.item('mention') is not null,'投稿の物理削除でも通知を残す');
update private.members set withdrawn_at=now() where id=pg_temp.uid(2);
select is(pg_temp.item('mention')->'actor',jsonb_build_object('id',null,'name',null,'avatar_path',null,'avatar_version',null),'退会した人のperson');
update private.members set withdrawn_at=null where id=pg_temp.uid(2);
select is(pg_temp.ack('pin_joined'),'{"acked":true}'::jsonb,'§7-2 了解');
select ok(pg_temp.item('pin_joined') is null,'了解ですぐ一覧から消える');
select ok(not exists(select 1 from private.push_pending() where notification_id=pg_temp.ref('pin_joined')),'§7-6 了解したPushを除く');
select is((select state from private.push_outbox where notification_id=pg_temp.ref('pin_joined')),'cancelled','了解で未送信を中止');
select ok((select finished_at is not null from private.push_outbox where notification_id=pg_temp.ref('pin_joined')),'中止した時刻を保持');
select is(pg_temp.ack('pin_joined'),'{"acked":true}'::jsonb,'了解の再送');
select pg_temp.login(2);
select throws_ok($$select pg_temp.ack('pin_joined')$$,'PT404','not_found','他人の了解済み行も拒否');
select pg_temp.login();
delete from private.notifications where id=pg_temp.ref('pin_joined');
select is(pg_temp.ack('pin_joined'),'{"acked":true}'::jsonb,'本人の物理削除済みIDも再送成功');
select is(pg_temp.api('notification_ack',jsonb_build_object('id',pg_temp.uid(999))),'{"acked":true}'::jsonb,'存在しないIDも了解成功');
select throws_ok($$select pg_temp.api('notification_ack')$$,'PT422','invalid_input','ID必須');
select throws_ok($$select pg_temp.api('notification_ack','{"id":"bad"}')$$,'PT422','invalid_input','UUID必須');
select throws_ok($$select pg_temp.api('notification_list','{"extra":true}')$$,'PT422','invalid_input','一覧の余分な入力を拒否');
select ok(private.notification_active(n,n.created_at+make_interval(days=>pg_temp.c('notification_days'))-interval '1 microsecond'),'期限直前は一覧内') from private.notifications n where n.id=pg_temp.ref('mention');
select ok(not private.notification_active(n,n.created_at+make_interval(days=>pg_temp.c('notification_days'))),'§7-2 期限ちょうどで消える') from private.notifications n where n.id=pg_temp.ref('mention');
update private.notifications set created_at=now()-make_interval(days=>pg_temp.c('notification_days')) where id=pg_temp.ref('mention');
select ok(pg_temp.item('mention') is null,'清掃なしでも期限で一覧から消える');
select ok(not exists(select 1 from private.push_pending() where notification_id=pg_temp.ref('mention')),'§7-6 清掃なしで期限切れPushを除く');
select pg_temp.login(2);
select throws_ok($$select pg_temp.ack('mention')$$,'PT404','not_found','他人の期限切れ行も拒否');
select pg_temp.login();
select is(pg_temp.ack('mention'),'{"acked":true}'::jsonb,'期限切れの了解');
insert into r values('replacement',private.notification_create(pg_temp.uid(1),'pin_changed',pg_temp.uid(101)));
select ok(pg_temp.ref('replacement')<>pg_temp.ref('pin_changed'),'置換は新ID');
select ok(not exists(select 1 from private.notifications where id=pg_temp.ref('pin_changed')),'前の未了解通知は除去');
select is((select count(*)::int from private.push_pending() o join private.notifications n on n.id=o.notification_id where n.kind='pin_changed'),1,'置換後の未送信Pushも1件');
select ok(exists(select 1 from private.push_outbox where notification_id is null and state='cancelled'),'置換したPushの中止記録を保持');
select pg_temp.ack('replacement');
insert into r values('after_ack',private.notification_create(pg_temp.uid(1),'pin_changed',pg_temp.uid(101)));
select ok(exists(select 1 from private.notifications where id=pg_temp.ref('replacement')),'了解済み通知は置き換えない');
update private.push_outbox set state='sent',finished_at=now() where notification_id=pg_temp.ref('after_ack');
insert into r values('after_sent',private.notification_create(pg_temp.uid(1),'pin_changed',pg_temp.uid(101)));
select ok(exists(select 1 from private.push_outbox where notification_id is null and state='sent' and finished_at is not null),'送信済み記録は置換後も保持');
select ok(not exists(select 1 from private.push_pending() where state<>'pending'),'完了記録は候補にならない');
update private.push_outbox set next_attempt_at=now()+interval '1 hour' where notification_id=pg_temp.ref('report_handled');
select ok(not exists(select 1 from private.push_pending() where notification_id=pg_temp.ref('report_handled')),'次回時刻より前は送信候補にしない');
-- 双方向・全種類と無関係な通知の保存。PINが清掃された後も判定できる。
insert into r values('reverse_mention',private.notification_create(pg_temp.uid(2),'mention',null,pg_temp.uid(1)));
insert into r values('unrelated',private.notification_create(pg_temp.uid(1),'mention',null,pg_temp.uid(3)));
delete from private.pins where id=pg_temp.uid(101);
select is(pg_temp.item('pin_deleted')->'pin_body','null'::jsonb,'PIN物理削除後も通知は残り本文null');
select private.notification_remove_between(pg_temp.uid(1),pg_temp.uid(2));
select ok(not exists(select 1 from private.notifications where pin_host_id=pg_temp.uid(2)),'清掃済みPINもブロックで通知を除く');
select ok(not exists(select 1 from private.notifications where recipient_id=pg_temp.uid(2) and person_id=pg_temp.uid(1)),'逆方向のメンションも除く');
select ok(pg_temp.item('unrelated') is not null,'無関係の通知を残す');
select ok(pg_temp.item('report_handled') is not null,'通報対応のお知らせを残す');
select ok(not exists(select 1 from private.push_pending() o join private.notifications n on n.id=o.notification_id where n.person_id=pg_temp.uid(2) or n.pin_host_id=pg_temp.uid(2)),'ブロック対象はPush候補からも消える');
insert into private.blocks(blocker_id,blocked_id) values(pg_temp.uid(1),pg_temp.uid(2));
select is(private.notification_create(pg_temp.uid(1),'mention',null,pg_temp.uid(2)),null::uuid,'ブロックした相手の新規通知を抑止');
select is(private.notification_create(pg_temp.uid(2),'mention',null,pg_temp.uid(1)),null::uuid,'ブロックされた側も新規通知を抑止');
insert into private.pins(id,host_id,street_id,body,place,recruiting,expires_at)
 select pg_temp.uid(103),pg_temp.uid(2),id,'試験','{}',true,now()+interval '1 hour' from private.streets where not review;
select is(private.notification_create(pg_temp.uid(1),'pin_changed',pg_temp.uid(103)),null::uuid,'相手のPINからの新規通知を抑止');
delete from private.blocks;
select ok(pg_temp.item('pin_deleted') is null,'ブロック解除で過去の通知は戻らない');
update private.push_outbox set state='sent',finished_at=now() where notification_id=pg_temp.ref('unrelated');
select pg_temp.ack('unrelated');
select is((select state from private.push_outbox where notification_id=pg_temp.ref('unrelated')),'sent','了解は送信済み記録を変えない');
insert into r values('tie_a',private.notification_create(pg_temp.uid(1),'report_handled')),
 ('tie_b',private.notification_create(pg_temp.uid(1),'report_handled'));
update private.notifications set created_at=now()+interval '1 second' where id in (pg_temp.ref('tie_a'),pg_temp.ref('tie_b'));
select is(pg_temp.items()->0->>'id',least(pg_temp.ref('tie_a'),pg_temp.ref('tie_b'))::text,'同時刻ならIDの順で安定');
select is((select array_agg(column_name::text order by ordinal_position) from information_schema.columns where table_schema='private' and table_name='push_outbox'),
 array['id','notification_id','state','next_attempt_at','attempts','finished_at'],'Push記録に本文や名前を保存しない');
select lives_ok($$select private.notification_remove_between(pg_temp.uid(1),pg_temp.uid(2))$$,'削除関数の再実行');
select ok((select relrowsecurity from pg_class where oid='private.push_outbox'::regclass),'outboxのRLS');
select is((select count(*)::int from pg_policy where polrelid='private.push_outbox'::regclass),0,'アプリ向けpolicyなし');
select ok(not has_table_privilege(role,'private.push_outbox',privilege),role||'に'||privilege||'権限なし') from unnest(array['anon','authenticated']) role cross join unnest(array['SELECT','INSERT','UPDATE','DELETE']) privilege;
select ok(p.prosecdef and p.proconfig @> array['search_path=""'],'定義者権限・空search_path '||p.proname)
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private' and (p.proname like 'notification_%' or p.proname='push_pending');
select ok(not has_function_privilege('authenticated',p.oid,'EXECUTE') and not has_function_privilege('anon',p.oid,'EXECUTE'),'直接実行権限なし '||p.proname)
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='private' and (p.proname like 'notification_%' or p.proname='push_pending');
select * from finish();
rollback;
