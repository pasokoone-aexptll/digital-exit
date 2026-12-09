begin;
select no_plan();
create function pg_temp.uid(n int) returns uuid language sql as $$ select ('17000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid $$;
create function pg_temp.login(n int default 1) returns void language sql as $$ select set_config('request.jwt.claims',jsonb_build_object('sub',pg_temp.uid(n),'session_id',pg_temp.uid(n),'role','authenticated')::text,true) $$;
create function pg_temp.api(op text,p jsonb default '{}') returns jsonb language sql as $$ select public.street_api(op,p)-'server_time' $$;
create function pg_temp.c(k text) returns int language sql as $$ select (private.constants()->>k)::int $$;
insert into auth.users(id,created_at,last_sign_in_at) select pg_temp.uid(n),now(),now() from generate_series(1,8) n;
insert into auth.sessions(id,user_id) select pg_temp.uid(n),pg_temp.uid(n) from generate_series(1,8) n;
insert into private.members(id,operator) select pg_temp.uid(n),n=3 from generate_series(1,6) n;
insert into private.consents select pg_temp.uid(n),'18_plus',false,(select version from private.policy),now() from generate_series(1,7) n;
insert into private.profiles(id,name,name_normalized,avatar_path,avatar_version)
 select id,'試験'||right(id::text,1),'試験'||right(id::text,1),id||'/avatar.jpg',now() from private.members where id::text like '17000000%';
insert into private.street_icons(owner_id,street_id,path,published,published_at)
 select m.id,s.id,m.id||'/icon.jpg',true,now() from private.members m join private.streets s on not s.review where m.id::text like '17000000%';
create function pg_temp.age(k text,unit text default 'days') returns interval language sql as $$ select case when unit='hours' then make_interval(hours=>pg_temp.c(k)) else make_interval(days=>pg_temp.c(k)) end $$;
-- 投稿・PIN は非表示から24時間。通報があれば保持する。
insert into private.messages(id,street_id,author_id,kind,body,created_at,deleted_at)
 select pg_temp.uid(n),s.id,pg_temp.uid(1),'post','試験',now(),now()-pg_temp.age('cleanup_hours','hours')+case when n=2 then interval '1 minute' else interval '-1 second' end
 from generate_series(1,3) n join private.streets s on not s.review;
insert into private.reports(reporter_id,target_kind,target_id,target_owner_id,reason,description,evidence,message_id)
 values(pg_temp.uid(2),'message',pg_temp.uid(3),pg_temp.uid(1),'other','','{}',pg_temp.uid(3));
insert into private.pins(id,host_id,street_id,body,place,recruiting,expires_at)
 select pg_temp.uid(n),pg_temp.uid(1),s.id,'試験','{"lat":35,"lon":139}',true,now()-pg_temp.age('cleanup_hours','hours')+case when n=2 then interval '1 minute' else interval '-1 second' end
 from generate_series(1,3) n join private.streets s on not s.review;
insert into private.reports(reporter_id,target_kind,target_id,target_owner_id,reason,description,evidence,pin_id)
 values(pg_temp.uid(2),'pin',pg_temp.uid(3),pg_temp.uid(1),'other','','{}',pg_temp.uid(3));
insert into private.attendances(pin_id,person_id,state) values(pg_temp.uid(1),pg_temp.uid(2),'planned'),(pg_temp.uid(2),pg_temp.uid(2),'planned');
select private.cleanup();
select is((select count(*)::int from private.messages where id=pg_temp.uid(1)),0,'削除から24時間の投稿を削除');
select is((select count(*)::int from private.messages where id=pg_temp.uid(2)),1,'24時間前の投稿を保持');
select is((select count(*)::int from private.messages where id=pg_temp.uid(3)),1,'§9-7 通報の投稿を保持');
select is((select count(*)::int from private.pins where id=pg_temp.uid(1)),0,'期限から24時間のPINを削除');
select is((select count(*)::int from private.pins where id=pg_temp.uid(2)),1,'24時間前のPINを保持');
select is((select count(*)::int from private.pins where id=pg_temp.uid(3)),1,'通報のPINを保持');
select is((select count(*)::int from private.attendances),0,'時間切れの参加を消去');
select is((select count(*)::int from private.notifications where kind='pin_ended' and recipient_id=pg_temp.uid(2)),2,'時間切れを参加者に知らせる');
select private.cleanup();
select is((select count(*)::int from private.notifications where kind='pin_ended' and recipient_id=pg_temp.uid(2)),2,'時間切れ通知は増えない');
update private.reports set created_at=now()-pg_temp.age('report_max_days')-interval '1 second' where target_kind='message';
update private.reports set state='handled',resolved_at=now()-pg_temp.age('report_closed_days')-interval '1 second' where target_kind='pin';
select private.cleanup();
select is((select count(*)::int from private.reports),0,'180日・解決30日で通報を削除');
select is((select count(*)::int from private.messages where id=pg_temp.uid(3)),0,'通報削除後の投稿を削除');
select is((select count(*)::int from private.pins where id=pg_temp.uid(3)),0,'通報削除後のPINを削除');
-- 受付・試み・回数・運営記録の両側。
insert into private.commands(id,person_id,kind,accept_until) select pg_temp.uid(n),pg_temp.uid(1),'pin_create',now()-pg_temp.age('cleanup_hours','hours')+case when n=1 then interval '-1 second' else interval '1 minute' end from generate_series(1,2) n;
insert into private.checkin_attempts(id,person_id,session_id,sticker_id,street_id,created_at,accept_until,visit_version)
 select pg_temp.uid(n),pg_temp.uid(1),pg_temp.uid(1),null,s.id,now(),now()-pg_temp.age('cleanup_hours','hours')+case when n=1 then interval '-1 second' else interval '1 minute' end,0
 from generate_series(1,2) n join private.streets s on s.review;
insert into private.rate_counters select pg_temp.uid(n),'test',now()-pg_temp.age('counter_days')+case when n=1 then interval '-1 second' else interval '1 minute' end from generate_series(1,2) n;
insert into private.operator_log(operator_id,operation,target_id,created_at)
 select pg_temp.uid(3),'test',pg_temp.uid(n),now()-pg_temp.age('operator_history_days')+case when n=1 then interval '-1 second' else interval '1 minute' end from generate_series(1,2) n;
insert into private.push_outbox(id,state,finished_at)
 select pg_temp.uid(n),'sent',now()-pg_temp.age('push_history_days')+case when n=1 then interval '-1 second' else interval '1 minute' end from generate_series(1,2) n;
select private.cleanup();
select is((select count(*)::int from private.commands where id=pg_temp.uid(n)),case when n=1 then 0 else 1 end,'受付の期限24時間: '||n) from generate_series(1,2) n;
select is((select count(*)::int from private.checkin_attempts where id=pg_temp.uid(n)),case when n=1 then 0 else 1 end,'試みの期限24時間: '||n) from generate_series(1,2) n;
select is((select count(*)::int from private.rate_counters where person_id=pg_temp.uid(n)),case when n=1 then 0 else 1 end,'回数の7日: '||n) from generate_series(1,2) n;
select is((select count(*)::int from private.operator_log where target_id=pg_temp.uid(n)),case when n=1 then 0 else 1 end,'運営記録90日: '||n) from generate_series(1,2) n;
select is((select count(*)::int from private.push_outbox where id=pg_temp.uid(n)),case when n=1 then 0 else 1 end,'完了Pushの7日: '||n) from generate_series(1,2) n;
-- Storage は候補だけ。行を SQL で消さない。
insert into storage.objects(bucket_id,name,created_at,updated_at,metadata)
 select 'avatars',pg_temp.uid(1)||'/old'||n||'.jpg',now(),now()-pg_temp.age('cleanup_hours','hours')+case when n=2 then interval '1 minute' else interval '-1 second' end,'{"mimetype":"image/jpeg","size":100}'
 from generate_series(1,4) n;
insert into private.retired_avatars(path,owner_id,version,retired_at) select pg_temp.uid(1)||'/old'||n||'.jpg',pg_temp.uid(1),now(),now()-pg_temp.age('cleanup_hours','hours')-interval '1 second' from generate_series(3,4) n;
insert into private.reports(reporter_id,target_kind,target_id,target_owner_id,target_version,reason,description,evidence,image_bucket,image_path)
 values(pg_temp.uid(2),'avatar',pg_temp.uid(1),pg_temp.uid(1),'v','other','','{}','avatars',pg_temp.uid(1)||'/old4.jpg');
select is((select count(*)::int from private.cleanup_images() where path=pg_temp.uid(1)||'/old1.jpg'),1,'未公開の画像24時間');
select is((select count(*)::int from private.cleanup_images() where path=pg_temp.uid(1)||'/old2.jpg'),0,'upsert時刻から24時間未満は残す');
select is((select count(*)::int from private.cleanup_images() where path=pg_temp.uid(1)||'/old3.jpg'),1,'差し替えた画像24時間');
select is((select count(*)::int from private.cleanup_images() where path=pg_temp.uid(1)||'/old4.jpg'),0,'通報が保持する画像を除外');
select private.cleanup();
select is((select count(*)::int from storage.objects where name like pg_temp.uid(1)||'/old%'),4,'SQL清掃ではStorageの行を消さない');
-- Vault の鍵更新。秘密の値を試験結果に出さない。
delete from vault.secrets where name ~ '^invite_key_[0-9]+$';
select lives_ok($$select private.rotate_invite_key()$$,'初回の世代をVaultへ作る');
select is(private.invite_current_key(),1,'最初の世代');
select private.rotate_invite_key();
select is(private.invite_current_key(),1,'1年未満は更新しない');
update private.invite_key_retirement set activated_at=now()-make_interval(years=>pg_temp.c('key_years'))-interval '1 second' where secret_id=(select id from vault.secrets where name='invite_key_1');
select private.rotate_invite_key();
select is(private.invite_current_key(),2,'1年で新世代');
select is((select count(*)::int from vault.secrets where name='invite_key_1'),1,'旧世代を残す');
update private.invite_key_retirement set retired_at=now()-pg_temp.age('key_overlap_days')-interval '1 second' where retired_at is not null;
select private.rotate_invite_key();
select is((select count(*)::int from vault.secrets where name='invite_key_1'),0,'7日で旧鍵を削除');
-- 見本は審査街だけ。範囲がなければ何もしない。
update private.streets set area_xy=null where review;
select lives_ok($$select private.review_refresh(true)$$,'範囲なしは何もしない');
select is((select count(*)::int from private.review_samples),0,'範囲なしでは見本を作らない');
update private.streets set area_xy='[{"x":-100,"y":-100},{"x":100,"y":-100},{"x":100,"y":100},{"x":-100,"y":100}]',area_version=1 where review;
select lives_ok($$select private.review_refresh(true)$$,'見本を生成');
select is((select count(*)::int from private.review_samples),3,'見本の会員3人');
select is((select count(*)::int from private.pins p join private.review_samples r on r.person_id=p.host_id where p.deleted_at is null),2,'見本PIN2件');
select is((select count(*)::int from private.messages m join private.review_samples r on r.person_id=m.author_id where m.deleted_at is null),3,'見本投稿3件');
select ok((select bool_and(m.review and s.review) from private.review_samples r join private.members m on m.id=r.person_id join private.visits v on v.person_id=m.id join private.streets s on s.id=v.street_id),'見本は審査領域だけ');
create temp table sample_pins as select p.id from private.pins p join private.review_samples r on r.person_id=p.host_id;
select private.review_refresh(true);
select is((select count(*)::int from private.pins p join sample_pins s using(id)),2,'1時間以上残るPINは維持');
update private.pins set expires_at=now()+make_interval(secs=>pg_temp.c('review_refresh_seconds'))-interval '1 second' where id in(select id from sample_pins);
select private.review_refresh(true);
select is((select count(*)::int from private.pins p join sample_pins s using(id)),0,'残り1時間未満ならPINを作り直す');
select is((select count(*)::int from private.messages m join private.review_samples r on r.person_id=m.author_id where m.deleted_at is null),3,'作り直しても見える投稿3件');
select is((select count(*)::int from private.attendances a join private.review_samples r on r.person_id=a.person_id),1,'renが現地');
update private.presence set received_at=now()-interval '1 minute' where person_id in(select person_id from private.review_samples);
select private.review_refresh(false);
select ok((select bool_and(received_at>now()-interval '1 second') from private.presence where person_id in(select person_id from private.review_samples)),'気配を更新');

insert into private.notifications(id,recipient_id,kind,created_at)
values
 (pg_temp.uid(101),pg_temp.uid(1),'report_handled',now()-pg_temp.age('notification_days')-interval '1 second'),
 (pg_temp.uid(102),pg_temp.uid(1),'report_handled',now()-pg_temp.age('notification_days')+interval '1 minute');
select private.cleanup();
select ok(not exists(select from private.notifications where id=pg_temp.uid(101)),'§7-2 清掃で期限切れのお知らせを削除');
select ok(exists(select from private.notifications where id=pg_temp.uid(102)),'§7-2 清掃でも期限前のお知らせを保持');
select * from finish();
rollback;
