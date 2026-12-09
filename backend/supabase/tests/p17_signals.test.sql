begin;
select no_plan();
create function pg_temp.uid(n int) returns uuid language sql as $$ select ('17000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid $$;
create temp table sent(topic text,what text,payload jsonb,event text,private boolean,at_time timestamptz);
-- このトランザクションだけ差し替え、最後の rollback で必ず本物に戻す。
create or replace function private.signal_send(topic text,what text)
returns void language plpgsql as $$ begin
 insert into pg_temp.sent values(topic,what,jsonb_build_object('type','changed','what',what),'changed',true,pg_catalog.clock_timestamp());
end $$;
create function pg_temp.reset_signals() returns void language plpgsql as $$ begin
 truncate private.signal_events,private.signal_pending,pg_temp.sent;
end $$;
create function pg_temp.expect_signal(action text,topic text,what text,label text) returns text language plpgsql as $$ begin
 perform pg_temp.reset_signals(); execute action; perform private.signal_flush();
 return ok(exists(select 1 from pg_temp.sent s where s.topic=$2 and s.what=$3),label);
end $$;
create function pg_temp.street() returns uuid language sql as $$ select id from private.streets where not review $$;
insert into auth.users(id) select pg_temp.uid(n) from generate_series(1,4) n;
insert into auth.sessions(id,user_id) select pg_temp.uid(n),pg_temp.uid(n) from generate_series(1,4) n;
insert into private.members(id,review,operator) select pg_temp.uid(n),n=3,n=2 from generate_series(1,3) n;
insert into private.consents select pg_temp.uid(n),'18_plus',false,(select version from private.policy),now() from generate_series(1,3) n;
insert into private.profiles(id,name,name_normalized,avatar_path) select pg_temp.uid(n),'試験',pg_temp.uid(n)::text,pg_temp.uid(n)||'/avatar.jpg' from generate_series(1,3) n;
insert into private.street_icons(owner_id,street_id,path,published,published_at)
 select pg_temp.uid(n),s.id,pg_temp.uid(n)||'/icon.jpg',true,now() from generate_series(1,3) n join private.streets s on s.review=(n=3);
select private.signal_flush();
select pg_temp.reset_signals();
select set_config('request.jwt.claims',jsonb_build_object('sub',pg_temp.uid(1),'session_id',pg_temp.uid(1),'role','authenticated')::text,true);
select ok(private.signal_authorized('street:'||pg_temp.street()),'利用中の本人の街');
select ok(not private.signal_authorized('street:'||(select id from private.streets where review)),'審査用の街を拒否');
select ok(private.signal_authorized('user:'||pg_temp.uid(1)),'本人宛て');
select ok(not private.signal_authorized('user:'||pg_temp.uid(2)),'他人宛て拒否');
select ok(not private.signal_authorized('street:broken'),'壊れた topic 拒否');
select ok(not private.signal_authorized('street:'||pg_temp.uid(99)),'存在しない街拒否');

select pg_temp.expect_signal($a$insert into private.pins(id,host_id,street_id,body,place,recruiting,expires_at) values(pg_temp.uid(10),pg_temp.uid(1),pg_temp.street(),'試験','{}',false,now()+interval '1 hour')$a$,'street:'||pg_temp.street(),'pin','PIN 作成');
select pg_temp.expect_signal($a$update private.pins set body='変更' where id=pg_temp.uid(10)$a$,'street:'||pg_temp.street(),'pin','PIN 編集');
select pg_temp.expect_signal($a$insert into private.attendances(id,pin_id,person_id,state) values(pg_temp.uid(11),pg_temp.uid(10),pg_temp.uid(2),'planned')$a$,'street:'||pg_temp.street(),'pin','参加');
select pg_temp.expect_signal($a$update private.attendances set state='arrived' where id=pg_temp.uid(11)$a$,'street:'||pg_temp.street(),'pin','現地につく');
select pg_temp.expect_signal($a$delete from private.attendances where id=pg_temp.uid(11)$a$,'street:'||pg_temp.street(),'pin','参加取消');
select pg_temp.expect_signal($a$update private.pins set deleted_at=now(),deleted_reason='operator' where id=pg_temp.uid(10)$a$,'street:'||pg_temp.street(),'pin','PIN 非表示（運営を含む）');
select pg_temp.expect_signal($a$delete from private.pins where id=pg_temp.uid(10)$a$,'street:'||pg_temp.street(),'pin','PIN 物理削除（清掃・退会）');
select pg_temp.expect_signal($a$insert into private.messages(id,street_id,author_id,kind) values(pg_temp.uid(12),pg_temp.street(),pg_temp.uid(1),'arrival')$a$,'street:'||pg_temp.street(),'chat','投稿追加');
select pg_temp.expect_signal($a$update private.messages set deleted_at=now() where id=pg_temp.uid(12)$a$,'street:'||pg_temp.street(),'chat','投稿非表示（運営を含む）');
select pg_temp.expect_signal($a$delete from private.messages where id=pg_temp.uid(12)$a$,'street:'||pg_temp.street(),'chat','投稿物理削除（清掃・退会）');
select pg_temp.expect_signal($a$insert into private.visits(id,person_id,street_id,writer_session,expires_at,ghost,mode_version) values(pg_temp.uid(13),pg_temp.uid(1),pg_temp.street(),pg_temp.uid(1),now()+interval '1 hour',false,0)$a$,'street:'||pg_temp.street(),'chat','入街');
select pg_temp.expect_signal($a$update private.visits set ghost=true where id=pg_temp.uid(13)$a$,'street:'||pg_temp.street(),'chat','ゴースト切替');
select pg_temp.reset_signals();
insert into private.presence(person_id,visit_id,point,received_at,expires_at) values(pg_temp.uid(1),pg_temp.uid(13),'{}',now(),now()+interval '1 hour');
update private.presence set received_at=now()+interval '1 second';
update private.visits set last_seq=last_seq+1 where id=pg_temp.uid(13);
insert into private.visit_counts values(pg_temp.uid(1),pg_temp.street(),1);
update private.visit_counts set count=count+1 where person_id=pg_temp.uid(1);
delete from private.presence where person_id=pg_temp.uid(1);
select private.signal_flush();
select is((select count(*)::int from sent),0,'気配・観測番号・人数の更新と削除では送らない');
select pg_temp.expect_signal($a$update private.visits set state='ended',ended_at=now() where id=pg_temp.uid(13)$a$,'street:'||pg_temp.street(),'chat','滞在終了');
select pg_temp.expect_signal($a$insert into private.notifications(id,recipient_id,kind) values(pg_temp.uid(14),pg_temp.uid(1),'report_handled')$a$,'user:'||pg_temp.uid(1),'notification','お知らせ追加');
select pg_temp.expect_signal($a$update private.notifications set acknowledged_at=now() where id=pg_temp.uid(14)$a$,'user:'||pg_temp.uid(1),'notification','了解でお知らせが消える');
select pg_temp.expect_signal($a$delete from private.notifications where id=pg_temp.uid(14)$a$,'user:'||pg_temp.uid(1),'notification','お知らせ削除');
select pg_temp.expect_signal($a$insert into private.blocks values(pg_temp.uid(1),pg_temp.uid(2),now())$a$,'user:'||pg_temp.uid(1),'visibility','ブロック本人');
select ok(exists(select 1 from sent where topic='user:'||pg_temp.uid(2) and what='visibility'),'ブロック相手にも送る');
select pg_temp.expect_signal($a$delete from private.blocks where blocker_id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'visibility','ブロック解除本人');
select ok(exists(select 1 from sent where topic='user:'||pg_temp.uid(2) and what='visibility'),'ブロック解除相手にも送る');
select pg_temp.expect_signal($a$update private.members set suspended_at=now() where id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'account','利用停止');
select ok(not private.signal_authorized('street:'||pg_temp.street()),'利用停止の街は拒否');
select ok(not private.signal_authorized('user:'||pg_temp.uid(1)),'利用停止後の本人チャンネルへの新規接続は拒否');
select pg_temp.expect_signal($a$update private.members set suspended_at=null where id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'account','利用停止解除');
select pg_temp.expect_signal($a$insert into private.restrictions values(pg_temp.uid(1),now()+interval '1 hour')$a$,'user:'||pg_temp.uid(1),'account','投稿制限');
select pg_temp.expect_signal($a$delete from private.restrictions where id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'account','投稿制限解除');
select pg_temp.expect_signal($a$update private.profiles set avatar_hidden=true where id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'account','写真公開停止');
select pg_temp.expect_signal($a$update private.street_icons set hidden=true where owner_id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'account','街アイコン公開停止');
select pg_temp.expect_signal($a$update private.members set operator=true where id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'account','運営の印変更');
select pg_temp.expect_signal($a$update private.policy set version='p17-test'$a$,'user:'||pg_temp.uid(1),'account','規約版変更');
select ok(exists(select 1 from sent where topic='user:'||pg_temp.uid(3) and what='account'),'規約は審査用の本人にも送る');
select ok(not private.signal_authorized('street:'||pg_temp.street()),'同意待ちの街は拒否');
select pg_temp.expect_signal($a$update private.consents set policy_version='p17-test' where id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'account','同意の変更');
select pg_temp.expect_signal($a$update private.profiles set name=null where id=pg_temp.uid(1)$a$,'user:'||pg_temp.uid(1),'account','初期設定が不足');
select ok(not private.signal_authorized('street:'||pg_temp.street()),'初期設定中の街は拒否');
select pg_temp.reset_signals();
update private.profiles set name_normalized='unchanged-access' where id=pg_temp.uid(1);
select private.signal_flush();
select is((select count(*)::int from sent),0,'account_access が同じなら送らない');

-- 期限の到来と清掃に依存しない状態変更。
insert into private.messages(id,street_id,author_id,kind) values(pg_temp.uid(20),pg_temp.street(),pg_temp.uid(1),'arrival');
insert into private.notifications(id,recipient_id,kind) values(pg_temp.uid(21),pg_temp.uid(1),'report_handled');
insert into private.pins(id,host_id,street_id,body,place,recruiting,expires_at) values(pg_temp.uid(22),pg_temp.uid(1),pg_temp.street(),'試験','{}',false,now()+interval '1 hour');
insert into private.restrictions values(pg_temp.uid(1),now()+interval '1 hour');
select private.signal_flush();
select pg_temp.reset_signals();
update private.signal_expirations set due_at=now()-interval '1 second' where id in (pg_temp.uid(20),pg_temp.uid(21),pg_temp.uid(22),pg_temp.uid(13));
select private.signal_flush();
select ok(exists(select 1 from sent where what='chat'),'投稿・滞在の期限');
select ok(exists(select 1 from sent where what='pin'),'PIN の期限');
select ok(exists(select 1 from sent where what='notification'),'お知らせの期限');
-- 過去の制限終了時刻を持つ snapshot と現在値を比較。
update private.restrictions set until_at=now()-interval '1 second' where id=pg_temp.uid(1);
select pg_temp.reset_signals();
select private.signal_flush();
select ok(exists(select 1 from sent where what='account'),'時刻で投稿制限が解除');

-- 更新中の観測だけでは再通知しない。退出の期限は独立して確認する。
insert into private.visits(id,person_id,street_id,writer_session,expires_at,ghost,mode_version) values(pg_temp.uid(23),pg_temp.uid(2),pg_temp.street(),pg_temp.uid(2),now()+interval '1 hour',false,0);
select private.signal_flush();
select pg_temp.reset_signals();
update private.signal_expirations set due_at=now()-interval '1 second' where source='visits' and id=pg_temp.uid(23);
select private.signal_flush();
select ok(exists(select 1 from sent where what='chat'),'滞在期限だけでも chat の合図');
select pg_temp.reset_signals();
create function pg_temp.rolled_back_change() returns void language plpgsql as $$ begin
 begin
  perform private.signal_changed('street:'||pg_temp.street(),'chat');
  raise exception 'rollback';
 exception when others then null;
 end;
end $$;
select pg_temp.rolled_back_change();
select private.signal_flush();
select is((select count(*)::int from sent),0,'元の操作が rollback なら合図も残らない');
select pg_temp.reset_signals();
select private.signal_changed('street:'||pg_temp.street(),'pin') from generate_series(1,10);
select private.signal_flush();
select is((select count(*)::int from sent),1,'同じ街・種類の連続変更は1回');
select private.signal_changed('street:'||pg_temp.street(),'pin') from generate_series(1,10);
select private.signal_flush();
select is((select count(*)::int from sent),1,'2秒以内は次回に保留');
select ok((select dirty from private.signal_pending where what='pin'),'待ち時間中の変更を失わない');
select pg_sleep((private.constants()->>'signal_seconds')::int);
select private.signal_flush();
select is((select count(*)::int from sent),2,'待ち時間後にまとめて1回送る');
select ok((select max(at_time)-min(at_time)>=make_interval(secs=>(private.constants()->>'signal_seconds')::int) from sent),'送信間隔は定数以上');
select private.signal_changed('street:'||pg_temp.street(),'chat');
select private.signal_changed('user:'||pg_temp.uid(1),'visibility');
select private.signal_changed('user:'||pg_temp.uid(2),'visibility');
select private.signal_flush();
select is((select count(*)::int from sent),5,'別の種類・別の宛先は独立');
select ok((select bool_and(payload=jsonb_build_object('type','changed','what',what) and event='changed' and private) from sent),'本文・人の情報なし、private、changed だけ');
select private.signal_changed('user:'||pg_temp.uid(1),'visibility');
select private.signal_flush();
select is((select count(*)::int from sent where what='visibility'),2,'本人宛ても2秒以内は保留');

create or replace function private.signal_send(topic text,what text)
returns void language plpgsql as $$ begin raise exception 'p17 simulated failure'; end $$;
select pg_temp.reset_signals();
select lives_ok($a$update private.messages set deleted_at=now() where id=pg_temp.uid(20); select private.signal_flush();$a$,'realtime.send の例外でも操作と配信処理は成功');
select ok((select deleted_at is not null from private.messages where id=pg_temp.uid(20)),'送信失敗でも元の変更は残る');
select is((select count(*)::int from private.signal_events),0,'失敗した合図は消費する');
select ok(not exists(select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='private' and c.relname in ('signal_events','signal_pending','signal_expirations','signal_accounts') and not c.relrowsecurity),'合図の表は RLS 有効');
select ok(not has_schema_privilege('authenticated','private','usage'),'private スキーマをアプリに開放しない');
select ok(not has_function_privilege('authenticated','private.signal_flush()','execute'),'アプリは配信できない');
select ok(exists(select 1 from cron.job where jobname='p17-signals' and schedule=(private.constants()->>'signal_seconds')||' seconds'),'Cron は定数の秒間隔');
select * from finish();
rollback;
