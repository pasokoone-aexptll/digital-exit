begin;
-- ローカルの一覧に依存せず、テスト終了時に元に戻す。
delete from private.filter_words;
select no_plan();
insert into auth.users(id) select ('06000000-0000-0000-0000-'||lpad(n::text,12,'0'))::uuid from generate_series(1,4) n;
insert into auth.sessions(id,user_id) select id,id from auth.users where id::text like '06000000%';
create function pg_temp.login(n int default 1) returns void language sql as $$
 select set_config('request.jwt.claims',jsonb_build_object('sub','06000000-0000-0000-0000-'||lpad(n::text,12,'0'),'session_id','06000000-0000-0000-0000-'||lpad(n::text,12,'0'),'role','authenticated')::text,true);
$$;
create function pg_temp.api(op text, p jsonb default '{}') returns jsonb language sql as $$ select public.street_api(op,p)-'server_time'; $$;
select pg_temp.login();
select is(pg_temp.api('account_access')->>'status','unregistered','§2-1 未登録');
select throws_ok(format('select pg_temp.api(''invite_accept'',%L)',jsonb_build_object('code',repeat('A',(private.constants()->>'invite_length')::int))),'PT403','membership_required','§2-3 同意前');
select throws_ok('select pg_temp.api(''consent_accept'',jsonb_build_object(''age_band'',''13_17'',''guardian_declared'',false,''terms_accepted'',true,''policy_version'',(select version from private.policy)))','PT422','invalid_input','§2-9 保護者の同意なし');
select pg_temp.api('consent_accept',jsonb_build_object('age_band','13_17','guardian_declared',true,'terms_accepted',true,'policy_version',(select version from private.policy)));
select is(pg_temp.api('account_access')->'consented','true'::jsonb,'§2-12 未登録で同意');
select pg_temp.api('consent_accept',jsonb_build_object('age_band','18_plus','guardian_declared',false,'terms_accepted',true,'policy_version',(select version from private.policy)));
select is((select age_band from private.consents where id=auth.uid()),'13_17','同じ版の再送は前の申告を維持');
select throws_ok(format('select pg_temp.api(''invite_accept'',%L)',jsonb_build_object('code',repeat('A',(private.constants()->>'invite_length')::int))),'PT422','invalid_input','P-07 前の照合は必ず失敗');
-- 成功する招待照合はこのトランザクションだけ。末尾で元に戻す。
create or replace function private.invite_validate(person_id uuid,code text) returns boolean
language sql security definer set search_path='' as $$ select true; $$;
select is(pg_temp.api('invite_accept',jsonb_build_object('code',repeat('A',(private.constants()->>'invite_length')::int))),' {"accepted":true}'::jsonb,'§2-2 会員化');
select is(pg_temp.api('account_access')->>'status','setup_required','§2-2 初期設定');
select is(pg_temp.api('account_access')->'missing','["name","avatar","street_icon"]'::jsonb,'§2-2 missing の順番');
select is(pg_temp.api('invite_accept',jsonb_build_object('code',repeat('A',(private.constants()->>'invite_length')::int))),' {"accepted":true}'::jsonb,'会員化の再送');
select is((select count(*)::int from private.members where id=auth.uid()),1,'会員行は1つ');
insert into private.members(id) select id from auth.users where id::text like '06000000%' and id<>auth.uid();
insert into private.consents select id,'18_plus',false,(select version from private.policy),now() from private.members where id::text like '06000000%' and id<>auth.uid();
create temp table responses(label text primary key,body jsonb);
insert into responses values('profile',pg_temp.api('profile_get'));
select is(pg_temp.api('profile_get'),(select body from responses where label='profile'),'公開までは送り先が同じ');
select is(pg_temp.api('profile_save','{"name":"  ＡbＣ  "}')->>'name','ＡbＣ','前後の空白だけ除く');
select is((select name_normalized from private.profiles where id=auth.uid()),'abc','NFKC と小文字');
select pg_temp.login(2);
select throws_ok('select pg_temp.api(''profile_save'',''{"name":"abc"}'')','PT409','name_taken','§2-4 大文字・全角の重複');
select lives_ok('select pg_temp.api(''profile_save'',''{"name":"あいう"}'')','ひらがな');
select pg_temp.login();
select lives_ok('select pg_temp.api(''profile_save'',''{"name":"アイウ"}'')','カタカナは別の名前');
select throws_ok(format('select pg_temp.api(''profile_save'',%L)',jsonb_build_object('name',v)),'PT422','invalid_input','名前の禁止文字・長さ')
from unnest(array['','   ',repeat('a',(private.constants()->>'name_max')::int+1),'a b',E'a\nb',E'a\tb','a@b','a＠b','😀','©','🇯','️','‍','⃣','🏻','a'||chr(127),'a'||chr(133)||'b','a'||chr(0x2007)||'b','㍿']) v
where v<>'㍿';
select lives_ok(format('select pg_temp.api(''profile_save'',%L)',jsonb_build_object('name',repeat('あ',(private.constants()->>'name_max')::int))),'名前の最大コードポイント数');
select lives_ok('select pg_temp.api(''profile_save'',''{"name":"㍿"}'')','長さは正規化する前');
select throws_ok('select pg_temp.api(''profile_save'',''{"name":"¨"}'')','PT422','invalid_input','正規化後に現れる空白も拒否');
insert into private.filter_words(word) values('禁止名前');
select throws_ok('select pg_temp.api(''profile_save'',''{"name":"禁-止名前"}'')','PT422','content_blocked','名前の禁止語');
select throws_ok('select pg_temp.api(''profile_save'',''{"name":null}'')','PT422','invalid_input','名前の型');
select is(pg_temp.api('account_access')->'missing','["avatar","street_icon"]'::jsonb,'名前の設定後');
select throws_ok(format('select pg_temp.api(''profile_avatar_set'',%L)',jsonb_build_object('path',(select body->>'avatar_upload_path' from responses where label='profile'))),'PT422','invalid_input','§9-1 ファイルなし');
insert into storage.objects(bucket_id,name,metadata) select 'avatars',body->>'avatar_upload_path',jsonb_build_object('mimetype','image/jpeg','size',(private.constants()->>'image_min_bytes')::int) from responses where label='profile';
create function pg_temp.bad_images() returns setof text language plpgsql as $$
declare size numeric; mime text; begin
 foreach size in array array[0,(private.constants()->>'image_max_bytes')::numeric+1] loop
  update storage.objects set metadata=jsonb_build_object('mimetype','image/jpeg','size',size) where bucket_id='avatars' and name=(select body->>'avatar_upload_path' from responses where label='profile');
  return next throws_ok(format('select pg_temp.api(''profile_avatar_set'',%L)',jsonb_build_object('path',(select body->>'avatar_upload_path' from responses where label='profile'))),'PT422','invalid_input','§9-1 バイト数の外');
 end loop;
 update storage.objects set metadata=jsonb_build_object('mimetype','image/png','size',(private.constants()->>'image_min_bytes')::int) where bucket_id='avatars' and name=(select body->>'avatar_upload_path' from responses where label='profile');
 return next throws_ok(format('select pg_temp.api(''profile_avatar_set'',%L)',jsonb_build_object('path',(select body->>'avatar_upload_path' from responses where label='profile'))),'PT422','invalid_input','§9-1 JPEG 以外');
end $$;
select * from pg_temp.bad_images();
update storage.objects set metadata=jsonb_build_object('mimetype','image/jpeg','size',(private.constants()->>'image_max_bytes')::int) where bucket_id='avatars' and name=(select body->>'avatar_upload_path' from responses where label='profile');
insert into responses values('avatar',pg_temp.api('profile_avatar_set',jsonb_build_object('path',(select body->>'avatar_upload_path' from responses where label='profile'))));
select is((select body->>'avatar_path' from responses where label='avatar'),(select body->>'avatar_upload_path' from responses where label='profile'),'§9-1 上限の JPEG を公開');
select isnt((select body->>'avatar_upload_path' from responses where label='avatar'),(select body->>'avatar_upload_path' from responses where label='profile'),'公開で送り先を変更');
select throws_ok(format('select pg_temp.api(''profile_avatar_set'',%L)',jsonb_build_object('path',(select body->>'avatar_upload_path' from responses where label='profile'))),'PT409','version_conflict','古い送り先');
select is(pg_temp.api('account_access')->'missing','["street_icon"]'::jsonb,'写真の設定後');
insert into responses values('icon',pg_temp.api('street_icon_prepare'));
select throws_ok(format('select pg_temp.api(''street_icon_publish'',%L)',jsonb_build_object('id',(select body->>'id' from responses where label='icon'))),'PT422','invalid_input','§9-9 画像なし');
insert into storage.objects(bucket_id,name,metadata) select 'street-icons',body->>'upload_path',jsonb_build_object('mimetype','image/jpeg','size',(private.constants()->>'image_min_bytes')::int) from responses where label='icon';
insert into responses values('published',pg_temp.api('street_icon_publish',jsonb_build_object('id',(select body->>'id' from responses where label='icon'))));
select is(pg_temp.api('account_access')->>'status','active','§2-5 3つそろうと active');
select ok(private.image_readable('avatars',(select body->>'avatar_path' from responses where label='avatar')),'自分の公開写真の読み取り権限');
select is(pg_temp.api('street_icon_get')->'today_path','null'::jsonb,'自分の画像は割り当てない');
select is(pg_temp.api('street_icon_get')->>'next_shuffle_at',private.utc((((clock_timestamp() at time zone 'Asia/Tokyo')::date+1)::timestamp at time zone 'Asia/Tokyo')),'日本時間 0:00 に切り替わる');
select pg_temp.login(2);
insert into responses values('other_icon',pg_temp.api('street_icon_prepare'));
insert into storage.objects(bucket_id,name,metadata) select 'street-icons',body->>'upload_path',jsonb_build_object('mimetype','image/jpeg','size',(private.constants()->>'image_min_bytes')::int) from responses where label='other_icon';
select pg_temp.api('street_icon_publish',jsonb_build_object('id',(select body->>'id' from responses where label='other_icon')));
select is(pg_temp.api('street_icon_get')->>'today_path',(select body->>'upload_path' from responses where label='icon'),'ほかの人の公開画像を割り当てる');
select pg_temp.login();
select is(pg_temp.api('street_icon_get')->'today_path','null'::jsonb,'画像が増えても割り当てなしはその日維持');
update private.daily_icons set day=day-1 where person_id=auth.uid();
select is(pg_temp.api('street_icon_get')->>'today_path',(select body->>'upload_path' from responses where label='other_icon'),'次の日は新しい候補から割り当て');
update private.street_icons set hidden=true,published=false where id=(select (body->>'id')::uuid from responses where label='other_icon');
select is(pg_temp.api('street_icon_get')->'today_path','null'::jsonb,'公開停止は既定の画像');
select is((select icon_id::text from private.daily_icons where person_id=auth.uid()),(select body->>'id' from responses where label='other_icon'),'公開停止はその日の再抽選をしない');
update private.street_icons set hidden=false,published=true where id=(select (body->>'id')::uuid from responses where label='other_icon');
update private.members set suspended_at=now() where id='06000000-0000-0000-0000-000000000002';
select is(pg_temp.api('street_icon_get')->'today_path','null'::jsonb,'停止した人の画像は選び直す（候補なし）');
update private.members set suspended_at=null where id='06000000-0000-0000-0000-000000000002';
insert into responses values('replacement',pg_temp.api('street_icon_prepare'));
insert into storage.objects(bucket_id,name,metadata) select 'street-icons',body->>'upload_path',jsonb_build_object('mimetype','image/jpeg','size',(private.constants()->>'image_min_bytes')::int) from responses where label='replacement';
select pg_temp.api('street_icon_publish',jsonb_build_object('id',(select body->>'id' from responses where label='replacement')));
select ok((select not published and retired_at is not null from private.street_icons where id=(select (body->>'id')::uuid from responses where label='icon')),'§9-9 差し替えで前の画像を非公開・時刻保存');
insert into responses values('expired',pg_temp.api('street_icon_prepare'));
update private.street_icons set created_at=clock_timestamp()-make_interval(secs=>(private.constants()->>'icon_upload_seconds')::int)-interval '1 second' where id=(select (body->>'id')::uuid from responses where label='expired');
select throws_ok(format('select pg_temp.api(''street_icon_publish'',%L)',jsonb_build_object('id',(select body->>'id' from responses where label='expired'))),'PT404','not_found','§9-9 公開期限切れ');
update private.policy set version='p06-next';
select is(pg_temp.api('account_access')->>'status','consent_required','§2-11 版を上げると同意待ち');
select pg_temp.api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"terms_accepted":true,"policy_version":"p06-next"}');
select is(pg_temp.api('account_access')->>'status','active','§2-11 同意で戻る');
insert into private.restrictions values(auth.uid(),now()+interval '1 day');
update private.policy set version='p06-next2';
select pg_temp.api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"terms_accepted":true,"policy_version":"p06-next2"}');
select ok(pg_temp.api('account_access')->>'restricted_until' is not null,'§2-16 投稿制限が戻る');
select pg_temp.login(3);
select pg_temp.api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"terms_accepted":true,"policy_version":"p06-next2"}');
select is(pg_temp.api('account_access')->>'status','setup_required','§2-16 初期設定が戻る');

-- 入力と門は API の入口を通して確認。
create function pg_temp.extra_inputs() returns setof text language plpgsql as $$
declare op text; value jsonb; state text; begin
 perform pg_temp.login(3);
 foreach op in array array['profile_get','profile_save','profile_avatar_set','street_icon_get','street_icon_prepare','street_icon_publish'] loop
  foreach value in array array['null'::jsonb,'[]','1','true','{"unknown":true}'] loop
   return next throws_ok(format('select public.street_api(%L,%L)',op,value),'PT422','invalid_input',op||' 入力の形');
  end loop;
 end loop;
 foreach op in array array['profile_save','profile_avatar_set','street_icon_publish'] loop
  return next throws_ok(format('select pg_temp.api(%L)',op),'PT422','invalid_input',op||' 必須キー');
 end loop;
 foreach state in array array['consent_required','suspended','withdrawn'] loop
  if state='consent_required' then update private.consents set policy_version='old' where id=auth.uid();
  elsif state='suspended' then update private.members set suspended_at=now() where id=auth.uid();
  else update private.members set withdrawn_at=now() where id=auth.uid(); end if;
  foreach op in array array['profile_get','profile_save','profile_avatar_set','street_icon_get','street_icon_prepare','street_icon_publish'] loop
   return next throws_ok(format('select pg_temp.api(%L)',op),'PT403','membership_required',state||' '||op);
  end loop;
 end loop;
 update private.members set suspended_at=null,withdrawn_at=null where id=auth.uid();
 update private.consents set policy_version=(select version from private.policy) where id=auth.uid();
end $$;
select * from pg_temp.extra_inputs();
select pg_temp.login();
insert into responses values('bad_icon',pg_temp.api('street_icon_prepare'));
insert into storage.objects(bucket_id,name,metadata) select 'street-icons',body->>'upload_path',jsonb_build_object('mimetype','image/png','size',(private.constants()->>'image_min_bytes')::int) from responses where label='bad_icon';
select throws_ok(format('select pg_temp.api(''street_icon_publish'',%L)',jsonb_build_object('id',(select body->>'id' from responses where label='bad_icon'))),'PT422','invalid_input','§9-9 JPEG 以外は公開不可');
create function pg_temp.icon_sizes() returns setof text language plpgsql as $$
declare bytes numeric; begin
 foreach bytes in array array[0,(private.constants()->>'image_max_bytes')::numeric+1] loop
  update storage.objects set metadata=jsonb_build_object('mimetype','image/jpeg','size',bytes) where bucket_id='street-icons' and name=(select body->>'upload_path' from responses where label='bad_icon');
  return next throws_ok(format('select pg_temp.api(''street_icon_publish'',%L)',jsonb_build_object('id',(select body->>'id' from responses where label='bad_icon'))),'PT422','invalid_input','§9-9 バイト数の外は公開不可');
 end loop;
end $$;
select * from pg_temp.icon_sizes();
update storage.objects set metadata=jsonb_build_object('mimetype','image/jpeg','size',(private.constants()->>'image_max_bytes')::int) where bucket_id='street-icons' and name=(select body->>'upload_path' from responses where label='bad_icon');
select lives_ok(format('select pg_temp.api(''street_icon_publish'',%L)',jsonb_build_object('id',(select body->>'id' from responses where label='bad_icon'))),'§9-9 上限ちょうどは公開可能');
select pg_temp.login(2);
select pg_temp.api('consent_accept','{"age_band":"18_plus","guardian_declared":false,"terms_accepted":true,"policy_version":"p06-next2"}');
select is(pg_temp.api('street_icon_get')->>'today_path',(select body->>'upload_path' from responses where label='bad_icon'),'差し替えられた割り当てを選び直す');
select is(pg_temp.api('street_icon_get')->>'today_path',(select body->>'upload_path' from responses where label='bad_icon'),'同日中は割り当てを維持');
select throws_ok(format('select pg_temp.api(''street_icon_publish'',%L)',jsonb_build_object('id',(select body->>'id' from responses where label='bad_icon'))),'PT404','not_found','他人の公開 ID は not_found');
update private.members set withdrawn_at=now() where id='06000000-0000-0000-0000-000000000001';
select is(pg_temp.api('street_icon_get')->'today_path','null'::jsonb,'持ち主の退会でも選び直す');
select ok((select bool_and(not public and file_size_limit=(private.constants()->>'image_max_bytes')::bigint and allowed_mime_types=array['image/jpeg']) from storage.buckets where id in ('avatars','street-icons')),'2つの bucket は非公開・JPEG・同じ上限');
select * from finish();
rollback;
